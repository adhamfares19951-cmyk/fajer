<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\TutorialState;
use App\Models\UserWallet;
use Illuminate\Support\Facades\DB;

/**
 * Milestone 13 — Guided New-Player Tutorial (CLAUDE.md §19c).
 *
 * Server-authoritative 6-step onboarding (~first 15 minutes):
 * - Evaluates step readiness directly from live city state.
 * - Grants starter resources/gold through core services.
 * - Skippable at any time via `skip()`.
 */
class TutorialService
{
    public function __construct(
        private readonly ResourceService $resources,
    ) {}

    public function ensureState(City $city): TutorialState
    {
        return TutorialState::query()->firstOrCreate(
            ['city_id' => $city->id],
            ['claimed_steps' => []],
        );
    }

    /** Check whether a tutorial step's live completion condition is met. */
    public function isStepReady(City $city, string $stepKey): bool
    {
        return match ($stepKey) {
            'welcome_palace' => $city->buildings()->where('level', '>=', 2)->exists(),
            'train_first_troops' => (int) $city->troops()->sum('count') >= 10,
            'build_warehouse' => $city->buildings()->where('type', 'warehouse')->where('level', '>=', 1)->exists(),
            'upgrade_palace_3' => $city->buildings()->where('type', 'palace')->where('level', '>=', 3)->exists(),
            'start_first_research' => $city->buildings()->where('type', 'house_of_wisdom')->where('level', '>=', 1)->exists()
                || $city->research()->where('level', '>=', 1)->exists(),
            'recruit_first_hero' => $city->heroes()->where('recruited', true)->exists(),
            'first_world_march' => $city->marches()->exists(),
            'day1_check' => $city->buildings()->where('type', 'palace')->where('level', '>=', 2)->exists(),
            'day2_alliance' => \App\Models\AllianceMember::query()->where('user_id', $city->user_id)->exists(),
            'day3_growth' => $city->buildings()->where('type', 'palace')->where('level', '>=', 4)->exists()
                || (int) $city->troops()->sum('count') >= 50,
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

            $allClaimed = count($state->claimed_steps) >= count($steps);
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

    /** Re-enable a skipped tutorial from Settings. */
    public function resume(City $city): TutorialState
    {
        return DB::transaction(function () use ($city) {
            $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->first();
            if ($state === null) {
                $state = $this->ensureState($city);
                $state = TutorialState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();
            }

            if ($state->skipped_at !== null && $state->completed_at === null) {
                $state->skipped_at = null;
                $state->save();
            }

            return $state;
        });
    }

    /** Full tutorial payload for both `GET /api/v1/tutorial` and `CityResource`. */
    public function present(City $city): array
    {
        $cfg = GameConfig::tutorialConfig();
        $state = $this->ensureState($city);
        $claimed = $state->claimed_steps ?? [];
        $skipped = $state->skipped_at !== null;
        $completed = $state->completed_at !== null;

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

        return [
            'active' => ! $skipped && ! $completed && $currentStep !== null,
            'skippable' => (bool) ($cfg['skippable'] ?? true),
            'skipped' => $skipped,
            'completed' => $completed,
            'claimed_count' => count($claimed),
            'total_steps' => count($steps),
            'current_step' => $currentStep,
            'steps' => $steps,
            'days' => $cfg['days'] ?? [],
            'guaranteed_hero' => $cfg['guaranteed_hero'] ?? null,
            'first_battle_camp' => $cfg['first_battle_camp'] ?? null,
            'starter_speedups' => $cfg['starter_speedups'] ?? null,
            'completion_bonus' => $cfg['completion_bonus'] ?? [],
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

        return $granted;
    }
}
