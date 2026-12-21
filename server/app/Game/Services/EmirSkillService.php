<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\Emir;
use App\Models\EmirSkill;
use App\Models\EmirSkillCooldown;
use App\Models\UserWallet;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Emir Skill Tree (مهارات الأمير): passive nodes (15% cap via BonusResolver),
 * active skills with cooldowns, and free weekly reset (CLAUDE.md §9.9).
 */
class EmirSkillService
{
    public function __construct(
        private readonly EmirService $emir,
        private readonly ResourceService $resources,
    ) {}

    /** @return array<string, int> node_key => level */
    public function levelsOf(City $city): array
    {
        return $city->emirSkills()->pluck('level', 'node_key')->map(fn ($v) => (int) $v)->all();
    }

    public function spentPoints(City $city): int
    {
        return (int) $city->emirSkills()->sum('level');
    }

    public function availablePoints(City $city): int
    {
        $emir = $this->emir->ensureEmir($city);

        return max(0, (int) $emir->level - $this->spentPoints($city));
    }

    /** Upgrade a passive node by 1 level using 1 skill point. */
    public function upgradeNode(City $city, string $nodeKey): EmirSkill
    {
        $cfg = GameConfig::emirSkillsConfig();
        if (! isset($cfg['passive_nodes'][$nodeKey])) {
            throw new GameRuleViolation('unknown_skill', "Unknown skill node [{$nodeKey}].");
        }

        $nodeDef = $cfg['passive_nodes'][$nodeKey];

        return DB::transaction(function () use ($city, $nodeKey, $nodeDef, $cfg) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $emir = $this->emir->ensureEmir($city);
            $levels = $this->levelsOf($city);
            $spent = array_sum($levels);

            if ($spent >= $emir->level) {
                throw new GameRuleViolation('no_skill_points', 'No available skill points.');
            }

            $stage = (int) $nodeDef['stage'];
            $neededPrevPoints = (int) ($cfg['stage_requirements'][$stage] ?? 0);
            $pointsInPrevStages = 0;
            foreach ($cfg['passive_nodes'] as $k => $def) {
                if ((int) $def['stage'] < $stage) {
                    $pointsInPrevStages += $levels[$k] ?? 0;
                }
            }

            if ($pointsInPrevStages < $neededPrevPoints) {
                throw new GameRuleViolation('stage_locked', "Spend {$neededPrevPoints} points in earlier stages first.");
            }

            $current = $levels[$nodeKey] ?? 0;
            if ($current >= (int) $nodeDef['max']) {
                throw new GameRuleViolation('skill_max_level', 'Skill node is at max level.');
            }

            $row = EmirSkill::query()->firstOrCreate(
                ['city_id' => $city->id, 'node_key' => $nodeKey],
                ['level' => 0],
            );
            $row->level += 1;
            $row->save();

            $this->resources->recalculate($city);

            return $row;
        });
    }

    /** Trigger an active skill (instant resources or timed buff). */
    public function activateSkill(City $city, string $skillKey): EmirSkillCooldown
    {
        $cfg = GameConfig::emirSkillsConfig();
        if (! isset($cfg['active_skills'][$skillKey])) {
            throw new GameRuleViolation('unknown_skill', "Unknown active skill [{$skillKey}].");
        }

        $def = $cfg['active_skills'][$skillKey];

        return DB::transaction(function () use ($city, $skillKey, $def, $cfg) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $levels = $this->levelsOf($city);

            $stage = (int) $def['stage'];
            $neededPrev = (int) ($cfg['stage_requirements'][$stage] ?? 0);
            $pointsInPrev = 0;
            foreach ($cfg['passive_nodes'] as $k => $nDef) {
                if ((int) $nDef['stage'] < $stage) {
                    $pointsInPrev += $levels[$k] ?? 0;
                }
            }
            if ($pointsInPrev < $neededPrev) {
                throw new GameRuleViolation('stage_locked', "Unlock stage {$stage} first.");
            }

            $now = now();
            $cd = EmirSkillCooldown::query()
                ->where('city_id', $city->id)
                ->where('skill_key', $skillKey)
                ->lockForUpdate()
                ->first();

            if ($cd !== null && $cd->ready_at->isFuture()) {
                throw new GameRuleViolation('skill_on_cooldown', 'Skill is still on cooldown.');
            }

            // Instant resource grant (e.g. Bayt al-Mal).
            if (isset($def['instant_resources'])) {
                foreach ($def['instant_resources'] as $res => $amt) {
                    $this->resources->change($city, $res, (int) $amt, "emir_skill:{$skillKey}");
                }
            }

            $activeUntil = isset($def['duration_seconds'])
                ? $now->copy()->addSeconds((int) $def['duration_seconds'])
                : null;
            $readyAt = $now->copy()->addHours((int) $def['cooldown_hours']);

            return EmirSkillCooldown::query()->updateOrCreate(
                ['city_id' => $city->id, 'skill_key' => $skillKey],
                ['active_until' => $activeUntil, 'ready_at' => $readyAt],
            );
        });
    }

    /** Reset all passive skill points (free once every 7 days, or gold early). */
    public function resetSkills(City $city, bool $useGold = false): void
    {
        $cfg = GameConfig::emirSkillsConfig();

        DB::transaction(function () use ($city, $useGold, $cfg) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $emir = Emir::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => 100, 'stamina' => 100],
            );

            $now = now();
            $freeReady = $emir->skills_reset_at === null || ! $emir->skills_reset_at->isFuture();

            if ($freeReady) {
                $emir->skills_reset_at = $now->copy()->addDays((int) $cfg['free_reset_days']);
                $emir->save();
            } else {
                if (! $useGold) {
                    throw new GameRuleViolation('reset_not_free_yet', 'Free weekly skill reset is not ready yet.');
                }
                $price = (int) $cfg['early_reset_gold'];
                $wallet = UserWallet::query()->where('user_id', $city->user_id)->lockForUpdate()->firstOrFail();
                if ($wallet->gold < $price) {
                    throw new GameRuleViolation('not_enough_gold', 'Not enough gold.');
                }
                $wallet->decrement('gold', $price);
            }

            EmirSkill::query()->where('city_id', $city->id)->delete();
            $this->resources->recalculate($city);
        });
    }

    /** Raw passive skill bonuses for BonusResolver::emirSkillBonuses() (clamped to 15%). */
    /** @return array<string, float> */
    public function passiveBonusesFor(City $city): array
    {
        $nodes = GameConfig::emirSkillsConfig()['passive_nodes'];
        $totals = [];

        foreach ($city->emirSkills()->get() as $row) {
            if ($row->level <= 0 || ! isset($nodes[$row->node_key])) {
                continue;
            }
            $def = $nodes[$row->node_key];
            $stat = $def['stat'];
            $totals[$stat] = ($totals[$stat] ?? 0.0) + ($row->level * (float) $def['per_level']);
        }

        return $totals;
    }

    /** Raw active skill buffs for BonusResolver::buffBonuses() (clamped to 20%). */
    /** @return array<string, float> */
    public function activeBuffBonusesFor(City $city, ?Carbon $now = null): array
    {
        $now ??= now();
        $activeDefs = GameConfig::emirSkillsConfig()['active_skills'];
        $totals = [];

        $rows = $city->emirSkillCooldowns()
            ->whereNotNull('active_until')
            ->where('active_until', '>', $now)
            ->get();

        foreach ($rows as $row) {
            $buffs = $activeDefs[$row->skill_key]['buff'] ?? [];
            foreach ($buffs as $stat => $val) {
                $totals[$stat] = ($totals[$stat] ?? 0.0) + (float) $val;
            }
        }

        return $totals;
    }
}
