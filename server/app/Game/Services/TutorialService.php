<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\DailyState;
use App\Models\HeroRecruitState;
use App\Models\Mail;
use App\Models\TutorialState;
use App\Models\UserWallet;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Batch 11 — Guided New-Player Onboarding (10 short steps, beginner free speed-ups
 * expiring after 7 days, resumable from Settings, and 3-Day Starter Quests).
 */
class TutorialService
{
    public function __construct(
        private readonly ResourceService $resources,
    ) {}

    public function ensureState(City $city): TutorialState
    {
        $speedCfg = GameConfig::tutorialConfig()['beginner_free_speedups'] ?? [];
        $count = max(0, (int) ($speedCfg['count'] ?? 5));
        $expiresDays = max(1, (int) ($speedCfg['expires_days'] ?? 7));

        return TutorialState::query()->firstOrCreate(
            ['city_id' => $city->id],
            [
                'claimed_steps' => [],
                'starter_claimed' => [],
                'free_speedups_remaining' => $count,
                'free_speedups_expires_at' => ($city->created_at ?? now())->copy()->addDays($expiresDays),
            ],
        );
    }

    /** Check whether a tutorial step's live completion condition is met. */
    public function isStepReady(City $city, string $stepKey): bool
    {
        return match ($stepKey) {
            'upgrade_palace_2' => $city->palace_level >= 2
                || $city->buildings()->where('type', 'palace')->where('level', '>=', 2)->exists(),
            'build_warehouse' => $city->buildings()->where('type', 'warehouse')->where('level', '>=', 1)->exists(),
            'train_first_troops' => (int) $city->troops()->sum('count')
                >= (int) (GameConfig::tutorialConfig()['steps']['train_first_troops']['target'] ?? 100),
            'build_hero_hall' => $city->buildings()->where('type', 'hero_hall')->where('level', '>=', 1)->exists(),
            'recruit_first_hero' => $city->heroes()->where('recruited', true)->exists(),
            'upgrade_palace_3' => $city->palace_level >= 3
                || $city->buildings()->where('type', 'palace')->where('level', '>=', 3)->exists(),
            'first_research' => $city->research()->where('level', '>=', 1)->exists()
                || $city->timedActions()->where('type', ResearchService::ACTION_TYPE)->exists(),
            'first_bandit_battle' => $city->marches()->where('purpose', 'attack_pve')->exists()
                || BattleReport::query()->where('attacker_city_id', $city->id)->where('mode', 'pve')->exists(),
            'open_mail' => Mail::query()->where('city_id', $city->id)->whereNotNull('read_at')->exists(),
            'claim_daily_quest' => DailyState::query()->where('city_id', $city->id)->get()
                ->contains(fn (DailyState $d) => ! empty($d->claimed_chests)),
            default => false,
        };
    }

    /** Claim a completed tutorial step's reward. Grants completion bonus after the final step. */
    public function claimStep(City $city, string $stepKey): array
    {
        $cfg = GameConfig::tutorialConfig();
        $steps = $cfg['steps'] ?? [];
        if (! isset($steps[$stepKey])) {
            throw new GameRuleViolation('unknown_tutorial_step', "Unknown tutorial step [{$stepKey}].");
        }

        return DB::transaction(function () use ($city, $stepKey, $cfg, $steps) {
            $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->first();
            if ($state === null) {
                $state = $this->ensureState($city);
                $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();
            }

            if ($state->skipped_at !== null) {
                throw new GameRuleViolation('tutorial_skipped', 'Tutorial has already been skipped.');
            }

            $claimed = $state->claimed_steps ?? [];
            if (in_array($stepKey, $claimed, true)) {
                throw new GameRuleViolation('already_claimed', 'Tutorial step reward already claimed.');
            }

            if (! $this->isStepReady($city, $stepKey)) {
                throw new GameRuleViolation('tutorial_step_not_ready', 'Complete this tutorial objective first.');
            }

            $claimed[] = $stepKey;
            $state->claimed_steps = array_values(array_unique($claimed));

            $granted = $this->grantReward($city, $steps[$stepKey]['reward'] ?? [], "tutorial:{$stepKey}");

            // Keys of an older guide may still be stored; only today's steps count.
            $allClaimed = array_diff(array_keys($steps), $state->claimed_steps) === [];
            $completionBonus = null;
            if ($allClaimed && $state->completed_at === null) {
                $state->completed_at = now();
                $completionBonus = $this->grantReward($city, $cfg['completion_bonus'] ?? [], 'tutorial:complete');
            }

            $state->save();

            return [
                'step_key' => $stepKey,
                'reward' => $granted,
                'completed' => $state->completed_at !== null,
                'completion_bonus' => $completionBonus,
            ];
        });
    }

    /** Skip the tutorial cleanly at any time. */
    public function skip(City $city): TutorialState
    {
        return DB::transaction(function () use ($city) {
            $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->first();
            if ($state === null) {
                $state = $this->ensureState($city);
                $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();
            }

            if ($state->skipped_at === null && $state->completed_at === null) {
                $state->skipped_at = now();
                $state->save();
            }

            return $state;
        });
    }

    /** Resume a previously skipped tutorial from Settings without resetting claimed steps. */
    public function resume(City $city): TutorialState
    {
        return DB::transaction(function () use ($city) {
            $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->first();
            if ($state === null) {
                $state = $this->ensureState($city);
                $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();
            }

            if ($state->completed_at !== null) {
                throw new GameRuleViolation('tutorial_already_completed', 'Tutorial has already been completed.');
            }

            if ($state->skipped_at !== null) {
                $state->skipped_at = null;
                $state->save();
            }

            return $state;
        });
    }

    /**
     * Consume one beginner free speed-up for an active timer (<= max_seconds and before 7-day expiry).
     * Must be called inside a DB transaction.
     */
    public function consumeBeginnerSpeedup(City $city, int $remainingSeconds, ?Carbon $now = null): void
    {
        $now ??= now();
        $speedCfg = GameConfig::tutorialConfig()['beginner_free_speedups'] ?? [];
        $maxSeconds = max(1, (int) ($speedCfg['max_seconds'] ?? 900));

        $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->first();
        if ($state === null) {
            $state = $this->ensureState($city);
            $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();
        }

        if ($state->free_speedups_expires_at !== null && $state->free_speedups_expires_at->lessThanOrEqualTo($now)) {
            throw new GameRuleViolation('beginner_speedups_expired', 'Beginner free speed-ups have expired.');
        }

        if ((int) $state->free_speedups_remaining <= 0) {
            throw new GameRuleViolation('no_beginner_speedups', 'No beginner free speed-ups remaining.');
        }

        if ($remainingSeconds > $maxSeconds) {
            throw new GameRuleViolation('timer_too_long', 'Beginner free speed-ups only apply to timers up to 15 minutes.');
        }

        $state->free_speedups_remaining = (int) $state->free_speedups_remaining - 1;
        $state->save();
    }

    /** Current unlocked day (1..3) of the 3-day starter quests based on city age. */
    public function starterDay(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $createdAt = $city->created_at ?? $now;
        $hours = max(0, (int) $createdAt->diffInHours($now, false));

        return min(3, intdiv($hours, 24) + 1);
    }

    public function starterExpiresAt(City $city): Carbon
    {
        $windowDays = max(3, (int) (GameConfig::tutorialConfig()['starter_quests']['window_days'] ?? 7));

        return ($city->created_at ?? now())->copy()->addDays($windowDays);
    }

    /** Live progress value for a 3-day starter quest. Strictly read-only. */
    public function starterProgress(City $city, string $questKey): int
    {
        return match ($questKey) {
            'd1_palace_3', 'd2_palace_4', 'd3_palace_5' => (int) $city->palace_level,
            'd1_train_30' => (int) $city->troops()->sum('count'),
            'd1_gather_once' => $city->marches()->where('purpose', 'gather')->count(),
            'd1_heroes_2' => $city->heroes()->where('recruited', true)->count(),
            'd2_build_hospital' => $city->buildings()->where('type', 'hospital')->where('level', '>=', 1)->exists() ? 1 : 0,
            'd2_join_or_create_alliance' => $city->allianceMember()->exists() ? 1 : 0,
            'd2_research_2' => (int) $city->research()->sum('level'),
            'd3_hero_level_5' => (int) ($city->heroes()->where('recruited', true)->max('level') ?? 0),
            'd3_win_pve_3' => BattleReport::query()
                ->where('attacker_city_id', $city->id)
                ->where('mode', 'pve')
                ->where('winner', 'attacker')
                ->count(),
            'd3_power_1500' => (int) $city->power,
            default => 0,
        };
    }

    /** Claim a completed 3-day starter quest reward. */
    public function claimStarterQuest(City $city, string $questKey, ?Carbon $now = null): array
    {
        $now ??= now();
        $cfg = GameConfig::tutorialConfig()['starter_quests'] ?? [];
        $items = $cfg['items'] ?? [];
        if (! isset($items[$questKey])) {
            throw new GameRuleViolation('unknown_starter_quest', "Unknown starter quest [{$questKey}].");
        }

        $expiresAt = $this->starterExpiresAt($city);
        if ($now->greaterThanOrEqualTo($expiresAt)) {
            throw new GameRuleViolation('starter_expired', 'The 3-day starter quest window has expired.');
        }

        $def = $items[$questKey];
        $unlockedDay = $this->starterDay($city, $now);
        if ((int) $def['day'] > $unlockedDay) {
            throw new GameRuleViolation('starter_day_locked', "Unlocks on day {$def['day']}.");
        }

        return DB::transaction(function () use ($city, $questKey, $def) {
            $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->first();
            if ($state === null) {
                $state = $this->ensureState($city);
                $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();
            }

            $claimed = $state->starter_claimed ?? [];
            if (in_array($questKey, $claimed, true)) {
                throw new GameRuleViolation('already_claimed', 'Starter quest reward already claimed.');
            }

            $progress = $this->starterProgress($city, $questKey);
            $target = (int) $def['target'];
            if ($progress < $target) {
                throw new GameRuleViolation('starter_quest_not_ready', 'Complete this starter quest first.');
            }

            $claimed[] = $questKey;
            $state->starter_claimed = array_values(array_unique($claimed));
            $state->save();

            $granted = $this->grantReward($city, $def['reward'] ?? [], "starter:{$questKey}");

            return [
                'quest_key' => $questKey,
                'reward' => $granted,
            ];
        });
    }

    /**
     * Read-only count of claimable 3-day starter quests for CityResource badges.
     * MUST NOT write to the database (QuickWinsTest invariant).
     */
    public function starterClaimableCount(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        if ($now->greaterThanOrEqualTo($this->starterExpiresAt($city))) {
            return 0;
        }

        $state = $city->relationLoaded('tutorialState')
            ? $city->tutorialState
            : TutorialState::query()->where('city_id', $city->id)->first();
        $claimed = $state?->starter_claimed ?? [];
        $unlockedDay = $this->starterDay($city, $now);
        $items = GameConfig::tutorialConfig()['starter_quests']['items'] ?? [];

        $count = 0;
        foreach ($items as $key => $def) {
            if (in_array($key, $claimed, true)) {
                continue;
            }
            if ((int) $def['day'] > $unlockedDay) {
                continue;
            }
            if ($this->starterProgress($city, $key) >= (int) $def['target']) {
                $count++;
            }
        }

        return $count;
    }

    /** Full tutorial + beginner speed-ups + 3-day starter quests payload for GET /tutorial and CityResource. */
    public function present(City $city, ?Carbon $now = null): array
    {
        $now ??= now();
        $cfg = GameConfig::tutorialConfig();
        $speedCfg = $cfg['beginner_free_speedups'] ?? [];
        $state = $city->relationLoaded('tutorialState')
            ? $city->tutorialState
            : TutorialState::query()->where('city_id', $city->id)->first();

        $claimed = $state?->claimed_steps ?? [];
        $starterClaimed = $state?->starter_claimed ?? [];
        $skipped = $state?->skipped_at !== null;
        $completed = $state?->completed_at !== null;

        $speedExpiresAt = $state !== null
            ? $state->free_speedups_expires_at
            : ($city->created_at ?? $now)->copy()->addDays(max(1, (int) ($speedCfg['expires_days'] ?? 7)));
        $rawRemaining = $state !== null
            ? (int) $state->free_speedups_remaining
            : max(0, (int) ($speedCfg['count'] ?? 5));
        $speedExpired = $speedExpiresAt !== null && $speedExpiresAt->lessThanOrEqualTo($now);
        $speedRemaining = $speedExpired ? 0 : $rawRemaining;

        $steps = [];
        $currentStep = null;

        foreach ($cfg['steps'] ?? [] as $key => $def) {
            $isClaimed = in_array($key, $claimed, true);
            $isReady = ! $isClaimed && ! $skipped && $this->isStepReady($city, $key);

            $row = [
                'key' => $key,
                'order' => (int) $def['order'],
                'target_hint' => (string) $def['target_hint'],
                'reward' => $def['reward'] ?? [],
                'claimed' => $isClaimed,
                'ready' => $isReady,
            ];
            $steps[] = $row;

            if ($currentStep === null && ! $isClaimed) {
                $currentStep = $row;
            }
        }

        $unlockedDay = $this->starterDay($city, $now);
        $starterExpiresAt = $this->starterExpiresAt($city);
        $starterActive = $now->lessThan($starterExpiresAt);
        $starterQuests = [];

        foreach ($cfg['starter_quests']['items'] ?? [] as $key => $def) {
            $day = (int) $def['day'];
            $target = (int) $def['target'];
            $unlocked = $day <= $unlockedDay;
            $isClaimed = in_array($key, $starterClaimed, true);
            $progress = min($target, $this->starterProgress($city, $key));
            $ready = $starterActive && $unlocked && ! $isClaimed && $progress >= $target;

            $starterQuests[] = [
                'key' => $key,
                'day' => $day,
                'unlocked' => $unlocked,
                'progress' => $progress,
                'target' => $target,
                'target_hint' => (string) $def['target_hint'],
                'reward' => $def['reward'] ?? [],
                'claimed' => $isClaimed,
                'ready' => $ready,
            ];
        }

        return [
            'active' => ! $skipped && ! $completed && $currentStep !== null,
            'skippable' => (bool) ($cfg['skippable'] ?? true),
            'skipped' => $skipped,
            'completed' => $completed,
            'claimed_count' => count(array_intersect($claimed, array_keys($cfg['steps'] ?? []))),
            'total_steps' => count($steps),
            'current_step' => $currentStep,
            'steps' => $steps,
            'completion_bonus' => $cfg['completion_bonus'] ?? [],
            'guaranteed_hero' => $cfg['guaranteed_hero']['hero_key'] ?? null,
            'free_speedups_remaining' => $speedRemaining,
            'free_speedups_max_seconds' => (int) ($speedCfg['max_seconds'] ?? 900),
            'free_speedups_expires_at' => $speedExpiresAt?->toIso8601String(),
            'starter_day' => $unlockedDay,
            'starter_active' => $starterActive,
            'starter_expires_at' => $starterExpiresAt->toIso8601String(),
            'starter_quests' => $starterQuests,
        ];
    }

    /** @param array<string, int> $bundle */
    private function grantReward(City $city, array $bundle, string $reason): array
    {
        $granted = [];
        foreach (['wheat', 'wood', 'stone', 'dinar'] as $res) {
            if (! empty($bundle[$res])) {
                $qty = (int) $bundle[$res];
                $this->resources->change($city, $res, $qty, $reason);
                $granted[$res] = $qty;
            }
        }

        if (! empty($bundle['gold'])) {
            $gold = (int) $bundle['gold'];
            $wallet = UserWallet::query()->where('user_id', $city->user_id)->lockForUpdate()->firstOrCreate(
                ['user_id' => $city->user_id],
                ['gold' => 0],
            );
            $wallet->gold += $gold;
            $wallet->save();
            $granted['gold'] = $gold;
        }

        if (! empty($bundle['summon_seals'])) {
            $seals = (int) $bundle['summon_seals'];
            app(HeroService::class)->grantSummonSeals($city, $seals);
            $granted['summon_seals'] = $seals;
        }

        if (! empty($bundle['universal_shards'])) {
            $shards = (int) $bundle['universal_shards'];
            $recruitState = HeroRecruitState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                [
                    'advanced_pity' => 0,
                    'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                    'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                ],
            );
            $recruitState->universal_shards += $shards;
            $recruitState->save();
            $granted['universal_shards'] = $shards;
        }

        return $granted;
    }
}
