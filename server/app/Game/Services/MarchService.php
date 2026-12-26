<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Domain\BattleSummary;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\MapTile;
use App\Models\March;
use App\Models\PlayerHero;
use App\Models\Troop;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Real-time marches: gather, attack_pve (bandits & 7 themed enemies), attack_city (PvP) — CLAUDE.md §11.
 */
class MarchService
{
    public function __construct(
        private readonly BonusResolver $bonuses,
        private readonly ResourceService $resources,
        private readonly TroopService $troops,
        private readonly EmirService $emir,
        private readonly GemService $gems,
        private readonly ShieldService $shields,
    ) {}

    public function maxMarches(City $city): int
    {
        $table = GameConfig::map()['march']['slots_by_palace'];
        $slots = 1;
        foreach ($table as $palaceLvl => $count) {
            if ($city->palace_level >= (int) $palaceLvl) {
                $slots = (int) $count;
            }
        }

        return $slots;
    }

    /**
     * Dispatch a march from $city to ($toX, $toY).
     *
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     */
    public function dispatch(
        City $city,
        int $toX,
        int $toY,
        string $purpose,
        array $troops,
        string $formation = 'balanced',
        ?int $heroId = null,
    ): March {
        if (! in_array($purpose, ['gather', 'attack_pve', 'attack_city'], true)) {
            throw new GameRuleViolation('invalid_purpose', "Unknown march purpose [{$purpose}].");
        }

        $battleCfg = GameConfig::battleConfig();
        if (! isset($battleCfg['formations'][$formation])) {
            throw new GameRuleViolation('unknown_formation', "Unknown formation [{$formation}].");
        }

        $this->finishDue($city);

        $normalized = $this->normalizeTroops($troops);
        if ($normalized === []) {
            throw new GameRuleViolation('empty_army', 'Select at least one troop.');
        }

        return DB::transaction(function () use ($city, $toX, $toY, $purpose, $normalized, $formation, $heroId) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $activeCount = March::query()
                ->where('city_id', $city->id)
                ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_RETURNING])
                ->count();

            if ($activeCount >= $this->maxMarches($city)) {
                throw new GameRuleViolation('march_slots_full', 'All march slots are currently busy.');
            }

            $tile = MapTile::query()
                ->where('kingdom_id', $city->kingdom_id)
                ->where('x', $toX)
                ->where('y', $toY)
                ->first();

            if ($tile === null) {
                throw new GameRuleViolation('invalid_target', 'Nothing found at those coordinates.');
            }

            $targetCityId = null;
            if ($purpose === 'gather') {
                if ($tile->type !== 'resource' || ($tile->remaining ?? 0) <= 0) {
                    throw new GameRuleViolation('invalid_target', 'Target is not an active resource node.');
                }
            } elseif ($purpose === 'attack_pve') {
                if ($tile->type !== 'enemy') {
                    throw new GameRuleViolation('invalid_target', 'Target is not an enemy.');
                }
                $energyCost = (int) GameConfig::map()['energy']['pve_attack_cost'];
                $this->emir->spendEnergy($city, $energyCost);
            } else {
                if ($tile->type !== MapTile::TYPE_CITY || $tile->owner_city_id === null) {
                    throw new GameRuleViolation('invalid_target', 'Target is not a player city.');
                }
                if ((int) $tile->owner_city_id === (int) $city->id) {
                    throw new GameRuleViolation('cannot_attack_self', 'Cannot attack your own city.');
                }
                $defenderCity = City::query()->findOrFail($tile->owner_city_id);
                if ($defenderCity->hasShield()) {
                    throw new GameRuleViolation('target_shielded', 'Target city is shielded.');
                }
                $targetCityId = $defenderCity->id;
            }

            // Attacking a player ends your own shield (including the newbie one) — CLAUDE.md §10.6.
            $this->shields->breakFor($city, $purpose);

            // Validate hero if provided.
            $validHeroId = null;
            if ($heroId !== null) {
                $hero = PlayerHero::query()
                    ->where('city_id', $city->id)
                    ->where('id', $heroId)
                    ->where('recruited', true)
                    ->first();
                if ($hero === null) {
                    throw new GameRuleViolation('hero_not_recruited', 'Selected hero is not recruited.');
                }
                $heroBusy = March::query()
                    ->where('city_id', $city->id)
                    ->where('hero_id', $hero->id)
                    ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_RETURNING])
                    ->exists();
                if ($heroBusy) {
                    throw new GameRuleViolation('hero_busy', 'This hero is already leading another march.');
                }
                $validHeroId = $hero->id;
            }

            // Deduct dispatched troops from the city.
            foreach ($normalized as $stack) {
                $row = Troop::query()
                    ->where('city_id', $city->id)
                    ->where('type', $stack['type'])
                    ->where('tier', $stack['tier'])
                    ->lockForUpdate()
                    ->first();
                if ($row === null || $row->count < $stack['count']) {
                    throw new GameRuleViolation('not_enough_troops', "Not enough {$stack['type']} T{$stack['tier']}.");
                }
                $row->count -= $stack['count'];
                $row->save();
            }

            $travelSeconds = $this->travelSeconds($city->x, $city->y, $toX, $toY, $normalized);
            $now = now();

            $march = March::create([
                'city_id' => $city->id,
                'hero_id' => $validHeroId,
                'target_tile_id' => $tile->id,
                'target_city_id' => $targetCityId,
                'purpose' => $purpose,
                'formation' => $formation,
                'from_x' => $city->x,
                'from_y' => $city->y,
                'to_x' => $toX,
                'to_y' => $toY,
                'troops' => $normalized,
                'loot' => null,
                'departs_at' => $now,
                'arrives_at' => $now->copy()->addSeconds($travelSeconds),
                'returns_at' => null,
                'status' => March::STATUS_MARCHING,
            ]);

            return $march;
        });
    }

    /**
     * Pure read-only preview of travel time, carry load, and march slots before dispatch.
     * Causes zero side effects: never deducts troops/energy, breaks shields, records progress, or creates a march.
     *
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     * @return array{travel_seconds: int, load: int, slots: array{used: int, max: int}}
     */
    public function preview(
        City $city,
        int $toX,
        int $toY,
        string $purpose,
        array $troops,
        string $formation = 'balanced',
        ?int $heroId = null,
    ): array {
        if (! in_array($purpose, ['gather', 'attack_pve', 'attack_city'], true)) {
            throw new GameRuleViolation('invalid_purpose', "Unknown march purpose [{$purpose}].");
        }

        $battleCfg = GameConfig::battleConfig();
        if (! isset($battleCfg['formations'][$formation])) {
            throw new GameRuleViolation('unknown_formation', "Unknown formation [{$formation}].");
        }

        $normalized = $this->normalizeTroops($troops);
        if ($normalized === []) {
            throw new GameRuleViolation('empty_army', 'Select at least one troop.');
        }

        $used = March::query()
            ->where('city_id', $city->id)
            ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_RETURNING])
            ->count();

        $result = [
            'travel_seconds' => $this->travelSeconds($city->x, $city->y, $toX, $toY, $normalized),
            'load' => $this->armyLoad($normalized),
            'slots' => [
                'used' => $used,
                'max' => $this->maxMarches($city),
            ],
        ];

        // Read-only power & difficulty estimate for attack_pve ONLY (never expose PvP target power without scout).
        if ($purpose === 'attack_pve') {
            $yourPower = 0;
            foreach ($normalized as $stack) {
                $yourPower += $stack['count'] * (int) GameConfig::troopTier($stack['tier'])['power'];
            }
            if ($heroId !== null) {
                $hero = PlayerHero::query()
                    ->where('city_id', $city->id)
                    ->where('id', $heroId)
                    ->where('recruited', true)
                    ->first();
                if ($hero !== null) {
                    $yourPower += (int) app(HeroService::class)->statsFor(
                        $hero->hero_key,
                        (int) $hero->level,
                        (int) $hero->stars,
                    )['power'];
                }
            }

            $tile = MapTile::query()
                ->where('kingdom_id', $city->kingdom_id)
                ->where('x', $toX)
                ->where('y', $toY)
                ->where('type', 'enemy')
                ->first();

            $enemyKey = (string) ($tile?->data['enemy_key'] ?? 'bandits');
            $enemiesCfg = GameConfig::map()['enemies'];
            $enemyDef = $enemiesCfg[$enemyKey] ?? $enemiesCfg['bandits'];
            $lvl = max(1, (int) ($tile?->level ?? 1));
            $enemyCount = (int) $enemyDef['troops_per_level'] * $lvl;
            $enemyTier = min(5, max(1, intdiv($lvl + 1, 2)));
            $recommendedPower = max(1, $enemyCount * (int) GameConfig::troopTier($enemyTier)['power']);

            $diffCfg = GameConfig::map()['preview_difficulty'] ?? ['easy_min_ratio' => 1.3, 'even_min_ratio' => 0.8];
            $ratio = $yourPower / $recommendedPower;
            $difficulty = $ratio >= (float) $diffCfg['easy_min_ratio']
                ? 'easy'
                : ($ratio >= (float) $diffCfg['even_min_ratio'] ? 'even' : 'hard');

            $result['your_power'] = $yourPower;
            $result['recommended_power'] = $recommendedPower;
            $result['difficulty'] = $difficulty;
        }

        return $result;
    }

    /**
     * Recall an in-flight march belonging to $city.
     *
     * Locks the march row FIRST, then the city (identical to resolveArrival) so
     * arrival and recall cannot both execute at the boundary.
     */
    public function recall(City $city, int $marchId): March
    {
        return DB::transaction(function () use ($city, $marchId) {
            $march = March::query()->lockForUpdate()->find($marchId);
            if ($march === null || (int) $march->city_id !== (int) $city->id) {
                throw (new ModelNotFoundException)->setModel(March::class, [$marchId]);
            }

            City::query()->lockForUpdate()->findOrFail($city->id);

            $now = now();
            if ($march->status !== March::STATUS_MARCHING || ! $now->lt($march->arrives_at)) {
                throw new GameRuleViolation('already_arrived', 'This march has already arrived or is already returning.');
            }

            $elapsed = max(1, (int) $march->departs_at->diffInSeconds($now, false));
            $march->returns_at = $now->copy()->addSeconds($elapsed);
            $march->status = March::STATUS_RETURNING;
            $march->save();

            return $march;
        });
    }

    /** Process every arrived or returned march for $city. */
    public function finishDue(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $arrived = March::query()
            ->where('city_id', $city->id)
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->get();

        foreach ($arrived as $march) {
            $done += $this->resolveArrival($march, $now) ? 1 : 0;
        }

        $returned = March::query()
            ->where('city_id', $city->id)
            ->where('status', March::STATUS_RETURNING)
            ->where('returns_at', '<=', $now)
            ->orderBy('returns_at')
            ->get();

        foreach ($returned as $march) {
            $done += $this->resolveReturn($march) ? 1 : 0;
        }

        if ($done > 0) {
            $city->refresh();
            $city->unsetRelation('troops');
            $city->unsetRelation('marches');
        }

        return $done;
    }

    /** For game:finish-actions safety net: resolves marches globally in strict chronological order. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $arrived = March::query()
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();

        foreach ($arrived as $march) {
            $done += $this->resolveArrival($march, $now) ? 1 : 0;
        }

        $returned = March::query()
            ->where('status', March::STATUS_RETURNING)
            ->where('returns_at', '<=', $now)
            ->orderBy('returns_at')
            ->orderBy('id')
            ->get();

        foreach ($returned as $march) {
            $done += $this->resolveReturn($march) ? 1 : 0;
        }

        return $done;
    }

    private function resolveArrival(March $march, Carbon $now): bool
    {
        return DB::transaction(function () use ($march) {
            $march = March::query()->lockForUpdate()->find($march->id);
            if ($march === null || $march->status !== March::STATUS_MARCHING) {
                return false;
            }

            // Lock cities in deterministic ID order to prevent deadlocks and double-looting on simultaneous PvP arrivals.
            $lockedDefender = null;
            if ($march->purpose === 'attack_city' && $march->target_city_id !== null) {
                $ids = array_values(array_unique([$march->city_id, $march->target_city_id]));
                sort($ids);
                $lockedCities = City::query()->whereIn('id', $ids)->orderBy('id')->lockForUpdate()->get()->keyBy('id');
                $city = $lockedCities->get($march->city_id);
                $lockedDefender = $lockedCities->get($march->target_city_id);
                if ($city === null) {
                    return false;
                }
            } else {
                $city = City::query()->lockForUpdate()->findOrFail($march->city_id);
            }

            $travel = max(1, (int) $march->departs_at->diffInSeconds($march->arrives_at));
            $returnsAt = $march->arrives_at->copy()->addSeconds($travel);

            if ($march->purpose === 'gather') {
                $this->handleGatherArrival($march);
            } elseif ($march->purpose === 'attack_pve') {
                $this->handlePveArrival($city, $march);
            } elseif ($march->purpose === 'attack_city') {
                $this->handlePvpArrival($city, $march, $lockedDefender);
            }

            $march->status = March::STATUS_RETURNING;
            $march->returns_at = $returnsAt;
            $march->save();

            app(EventService::class)->recordProgress($city, 'map_march', 1, 60);

            return true;
        });
    }

    private function handleGatherArrival(March $march): void
    {
        $tile = $march->target_tile_id ? MapTile::query()->lockForUpdate()->find($march->target_tile_id) : null;
        if ($tile === null || $tile->type !== 'resource' || ($tile->remaining ?? 0) <= 0) {
            return;
        }

        $resType = (string) ($tile->data['resource'] ?? 'wheat');
        $totalTroops = array_sum(array_column($march->troops, 'count'));
        $load = $this->armyLoad($march->troops ?? []);
        $taken = min((int) $tile->remaining, $load);

        $tile->remaining -= $taken;
        if ($tile->remaining <= 0) {
            $tile->delete();
        } else {
            $tile->save();
        }

        $march->loot = ['resources' => [$resType => $taken]];
    }

    private function handlePveArrival(City $city, March $march): void
    {
        $tile = $march->target_tile_id ? MapTile::query()->lockForUpdate()->find($march->target_tile_id) : null;
        if ($tile === null || $tile->type !== 'enemy') {
            return;
        }

        $enemyKey = (string) ($tile->data['enemy_key'] ?? 'bandits');
        $enemyDef = GameConfig::map()['enemies'][$enemyKey] ?? GameConfig::map()['enemies']['bandits'];
        $lvl = max(1, (int) $tile->level);
        $enemyCount = (int) $enemyDef['troops_per_level'] * $lvl;
        $enemyTier = min(5, max(1, intdiv($lvl + 1, 2)));

        $enemyTroops = [
            ['type' => 'infantry', 'tier' => $enemyTier, 'count' => (int) round($enemyCount * 0.4)],
            ['type' => 'archer', 'tier' => $enemyTier, 'count' => (int) round($enemyCount * 0.3)],
            ['type' => 'cavalry', 'tier' => $enemyTier, 'count' => max(1, $enemyCount - (int) round($enemyCount * 0.7))],
        ];

        $this->resources->syncHungry($city);
        $context = $march->hero_id ? ['hero_id' => $march->hero_id] : [];
        $hospitalFree = max(0, $this->troops->hospitalCapacity($city) - (int) $city->troops()->sum('wounded'));

        $res = BattleSimulator::run(
            [
                'troops' => $march->troops,
                'formation' => $march->formation,
                'bonuses' => $this->bonuses->all($city, $context),
                'hungry' => (bool) $city->hungry,
                'hospital_free' => $hospitalFree,
            ],
            ['troops' => $enemyTroops, 'formation' => 'balanced'],
            GameConfig::battleConfig(),
            mode: 'pve',
        );

        $loot = ['resources' => [], 'materials' => [], 'gems' => [], 'xp' => 0];

        if ($res['winner'] === 'attacker') {
            $loot['resources']['dinar'] = (int) $enemyDef['dinar_per_level'] * $lvl;
            $loot['xp'] = (int) $enemyDef['xp_per_level'] * $lvl;

            // Drop materials from the enemy's matching set (or random family for generic bandits).
            $setKey = $enemyDef['set'];
            if ($setKey !== null && isset(GameConfig::forgeSets()[$setKey])) {
                $pool = array_keys(GameConfig::forgeSet($setKey)['recipe_materials']);
                $matKey = $pool[random_int(0, count($pool) - 1)];
                $matQuality = $lvl >= 4 ? 'green' : 'grey';
                $loot['materials'][] = ['material_key' => $matKey, 'quality' => $matQuality, 'quantity' => 1];
            }

            if (random_int(1, 100) <= (int) $enemyDef['gem_chance']) {
                $gemTypes = array_keys(GameConfig::gemsConfig()['types']);
                $gemKey = $gemTypes[random_int(0, count($gemTypes) - 1)];
                $loot['gems'][] = ['gem_key' => $gemKey, 'grade' => 1, 'quantity' => 1];
            }

            $tile->delete();
        }

        $heroKey = $march->hero_id
            ? PlayerHero::query()->where('id', $march->hero_id)->value('hero_key')
            : null;
        $reasons = BattleSummary::reasons(
            $res['attacker'],
            $res['defender'],
            [
                'winner' => $res['winner'],
                'attacker_hero_key' => $heroKey,
                'attacker_hungry' => (bool) $city->hungry,
            ],
            GameConfig::battleConfig(),
            GameConfig::mailConfig()['reason_thresholds'] ?? [],
        );

        $report = BattleReport::create([
            'attacker_city_id' => $city->id,
            'defender_city_id' => null,
            'mode' => 'pve',
            'target_label' => $enemyKey,
            'seed' => $res['seed'],
            'winner' => $res['winner'],
            'input' => ['formation' => $march->formation, 'hero_id' => $march->hero_id, 'troops' => $march->troops],
            'result' => [
                'attacker' => $res['attacker'],
                'defender' => $res['defender'],
                'loot' => $loot['resources'],
                'materials_loot' => $loot['materials'],
                'gems_loot' => $loot['gems'],
                'xp_gained' => $loot['xp'],
                'attacker_hero_key' => $heroKey,
                'reasons' => $reasons,
            ],
            'round_log' => $res['round_log'],
        ]);

        app(MailService::class)->sendBattleMail($city, $report, 'attacker', [
            'opponent' => $enemyKey,
            'attacker_name' => $city->name,
            'defender_name' => $enemyKey,
            'attacker_coords' => ['x' => $city->x, 'y' => $city->y],
            'defender_coords' => ['x' => $march->to_x, 'y' => $march->to_y],
            'attacker_hero_key' => $heroKey,
        ]);

        // Update march troops to carry remaining + wounded home.
        $march->troops = array_map(fn ($s) => [
            'type' => $s['type'],
            'tier' => $s['tier'],
            'count' => (int) $s['remaining'],
            'wounded' => (int) $s['wounded'],
        ], $res['attacker']['stacks']);
        $march->loot = $loot;
        $march->battle_report_id = $report->id;
    }

    private function handlePvpArrival(City $attackerCity, March $march, ?City $lockedDefender = null): void
    {
        $defenderCity = $lockedDefender ?? ($march->target_city_id
            ? City::query()->lockForUpdate()->find($march->target_city_id)
            : null);

        if ($defenderCity === null || $defenderCity->hasShield()) {
            return; // Shielded in the meantime -> march returns safely with no battle.
        }

        // Settle both sides before every battle (CLAUDE.md §3.2).
        $this->resources->settle($attackerCity);
        $this->resources->settle($defenderCity);
        $this->resources->syncHungry($attackerCity);
        $this->resources->syncHungry($defenderCity);

        $defTroops = $defenderCity->troops()->where('count', '>', 0)->get()
            ->map(fn ($t) => ['type' => $t->type, 'tier' => $t->tier, 'count' => $t->count])
            ->values()
            ->all();

        $wallLevel = (int) ($defenderCity->buildings()->where('type', 'wall')->value('level') ?? 0);
        $atkHospFree = max(0, $this->troops->hospitalCapacity($attackerCity) - (int) $attackerCity->troops()->sum('wounded'));
        $defHospFree = max(0, $this->troops->hospitalCapacity($defenderCity) - (int) $defenderCity->troops()->sum('wounded'));

        $res = BattleSimulator::run(
            [
                'troops' => $march->troops,
                'formation' => $march->formation,
                'bonuses' => $this->bonuses->all($attackerCity, $march->hero_id ? ['hero_id' => $march->hero_id] : []),
                'hungry' => (bool) $attackerCity->hungry,
                'hospital_free' => $atkHospFree,
            ],
            [
                'troops' => $defTroops,
                'formation' => 'shield_wall',
                'bonuses' => $this->bonuses->all($defenderCity),
                'hungry' => (bool) $defenderCity->hungry,
                'hospital_free' => $defHospFree,
                'wall_bonus' => $wallLevel * 0.02,
            ],
            GameConfig::battleConfig(),
            mode: 'pvp',
        );

        // Apply defender losses.
        foreach ($res['defender']['stacks'] as $stack) {
            $lost = (int) $stack['wounded'] + (int) $stack['dead'];
            if ($lost <= 0) {
                continue;
            }
            $row = Troop::query()
                ->where('city_id', $defenderCity->id)
                ->where('type', $stack['type'])
                ->where('tier', $stack['tier'])
                ->lockForUpdate()
                ->first();
            if ($row !== null) {
                $row->count = max(0, $row->count - $lost);
                $row->wounded += (int) $stack['wounded'];
                $row->save();
            }
        }

        // Auto 8h shield if defender had troops and lost > 40% of troop power (CLAUDE.md §10.6).
        $defInitPwr = (int) $res['defender']['initial_power'];
        if ($defInitPwr > 0) {
            $defLostRatio = 1.0 - ((int) $res['defender']['remaining_power'] / $defInitPwr);
            if ($defLostRatio > (float) GameConfig::map()['auto_shield_loss_ratio']) {
                $defenderCity->shield_until = now()->addHours((int) GameConfig::map()['auto_shield_hours']);
                $defenderCity->newbie_shield = false;
                $defenderCity->save();
            }
        }

        // Loot up to 25% of UNPROTECTED defender resources, capped by surviving load AND per-attack cap.
        $lootRes = [];
        if ($res['winner'] === 'attacker') {
            $marchCfg = GameConfig::map()['march'];
            $surviving = (int) $res['attacker']['remaining_total'];
            $survivingStacks = array_map(fn ($s) => [
                'type' => $s['type'],
                'tier' => (int) $s['tier'],
                'count' => (int) $s['remaining'],
            ], $res['attacker']['stacks']);
            $loadLeft = min(
                $this->armyLoad($survivingStacks),
                (int) ($marchCfg['pvp_max_loot_per_attack'] ?? 25000),
            );
            $ratio = (float) $marchCfg['pvp_loot_ratio'];
            $protected = $this->resources->protectedPerResource($defenderCity);
            $defLive = $this->resources->current($defenderCity);

            foreach ($defLive as $rKey => $rRow) {
                if ($loadLeft <= 0) {
                    break;
                }
                $lootable = max(0.0, (float) $rRow['amount'] - $protected);
                $steal = min($loadLeft, (int) floor($lootable * $ratio));
                if ($steal > 0) {
                    $this->resources->change($defenderCity, $rKey, -$steal, 'pvp_looted');
                    $lootRes[$rKey] = $steal;
                    $loadLeft -= $steal;
                }
            }
        }

        $this->emir->syncCityPower($defenderCity);
        $this->resources->recalculate($defenderCity);

        $heroKey = $march->hero_id
            ? PlayerHero::query()->where('id', $march->hero_id)->value('hero_key')
            : null;
        $reasons = BattleSummary::reasons(
            $res['attacker'],
            $res['defender'],
            [
                'winner' => $res['winner'],
                'attacker_hero_key' => $heroKey,
                'wall_bonus' => $wallLevel * 0.02,
                'attacker_hungry' => (bool) $attackerCity->hungry,
                'defender_hungry' => (bool) $defenderCity->hungry,
            ],
            GameConfig::battleConfig(),
            GameConfig::mailConfig()['reason_thresholds'] ?? [],
        );

        $report = BattleReport::create([
            'attacker_city_id' => $attackerCity->id,
            'defender_city_id' => $defenderCity->id,
            'mode' => 'pvp',
            'target_label' => $defenderCity->name,
            'seed' => $res['seed'],
            'winner' => $res['winner'],
            'input' => ['formation' => $march->formation, 'hero_id' => $march->hero_id, 'troops' => $march->troops],
            'result' => [
                'attacker' => $res['attacker'],
                'defender' => $res['defender'],
                'loot' => $lootRes,
                'attacker_hero_key' => $heroKey,
                'reasons' => $reasons,
            ],
            'round_log' => $res['round_log'],
        ]);

        $mailMeta = [
            'attacker_name' => $attackerCity->name,
            'defender_name' => $defenderCity->name,
            'attacker_coords' => ['x' => $attackerCity->x, 'y' => $attackerCity->y],
            'defender_coords' => ['x' => $defenderCity->x, 'y' => $defenderCity->y],
            'attacker_hero_key' => $heroKey,
        ];
        $mailService = app(MailService::class);
        $mailService->sendBattleMail($attackerCity, $report, 'attacker', array_merge($mailMeta, [
            'opponent' => $defenderCity->name,
        ]));
        $mailService->sendBattleMail($defenderCity, $report, 'defender', array_merge($mailMeta, [
            'opponent' => $attackerCity->name,
        ]));

        $march->troops = array_map(fn ($s) => [
            'type' => $s['type'],
            'tier' => $s['tier'],
            'count' => (int) $s['remaining'],
            'wounded' => (int) $s['wounded'],
        ], $res['attacker']['stacks']);
        $march->loot = ['resources' => $lootRes];
        $march->battle_report_id = $report->id;
    }

    private function resolveReturn(March $march): bool
    {
        return DB::transaction(function () use ($march) {
            $march = March::query()->lockForUpdate()->find($march->id);
            if ($march === null || $march->status !== March::STATUS_RETURNING) {
                return false;
            }

            $city = City::query()->lockForUpdate()->findOrFail($march->city_id);

            // Return surviving & wounded troops to the city.
            foreach ($march->troops ?? [] as $stack) {
                $count = (int) ($stack['count'] ?? 0);
                $wounded = (int) ($stack['wounded'] ?? 0);
                if ($count <= 0 && $wounded <= 0) {
                    continue;
                }
                $row = Troop::query()->firstOrCreate(
                    ['city_id' => $city->id, 'type' => $stack['type'], 'tier' => (int) $stack['tier']],
                    ['count' => 0, 'wounded' => 0],
                );
                $row->count += $count;
                $row->wounded += $wounded;
                $row->save();
            }

            // Deliver looted resources, materials, gems, and Emir XP.
            $loot = $march->loot ?? [];
            foreach ($loot['resources'] ?? [] as $resKey => $amount) {
                if ((int) $amount > 0) {
                    $this->resources->change($city, $resKey, (int) $amount, "march:{$march->purpose}");
                }
            }
            foreach ($loot['materials'] ?? [] as $mat) {
                $this->emir->grantMaterial($city, $mat['material_key'], $mat['quality'], (int) $mat['quantity']);
            }
            foreach ($loot['gems'] ?? [] as $gem) {
                $this->gems->grantGem($city, $gem['gem_key'], (int) $gem['grade'], (int) $gem['quantity']);
            }
            if ((int) ($loot['xp'] ?? 0) > 0) {
                $this->emir->addXp($city, (int) $loot['xp']);
            }

            $march->status = March::STATUS_DONE;
            $march->save();

            $this->emir->syncCityPower($city);
            $this->resources->recalculate($city);

            return true;
        });
    }

    /** @param list<array{type: string, tier: int, count: int}> $troops */
    public function travelSeconds(int $x1, int $y1, int $x2, int $y2, array $troops = []): int
    {
        $cfg = GameConfig::map()['march'];
        $dist = hypot($x2 - $x1, $y2 - $y1);
        $base = $dist * (float) $cfg['base_seconds_per_tile'];

        // Siege engines slow march speed by 25-30% proportional to siege share (CLAUDE.md §19c).
        $total = 0;
        $siege = 0;
        foreach ($troops as $stack) {
            $c = (int) ($stack['count'] ?? 0);
            $total += $c;
            if (($stack['type'] ?? '') === 'siege') {
                $siege += $c;
            }
        }
        if ($total > 0 && $siege > 0) {
            $siegeShare = $siege / $total;
            $slowMax = (float) (GameConfig::troop('siege')['march_slow_max'] ?? 0.28);
            $base *= (1.0 + $siegeShare * $slowMax);
        }

        return max((int) $cfg['min_seconds'], (int) ceil($base));
    }

    /** @param list<array{type: string, tier?: int, count: int}> $troops */
    public function armyLoad(array $troops): int
    {
        $basePerTroop = (int) GameConfig::map()['march']['load_per_troop'];
        $total = 0.0;
        foreach ($troops as $stack) {
            $count = max(0, (int) ($stack['count'] ?? 0));
            $type = (string) ($stack['type'] ?? '');
            if ($count <= 0 || ! in_array($type, GameConfig::troopTypes(), true)) {
                continue;
            }
            $mult = (float) (GameConfig::troop($type)['load_mult'] ?? 1.0);
            $total += $count * $basePerTroop * $mult;
        }

        return (int) round($total);
    }

    /**
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     * @return list<array{type: string, tier: int, count: int}>
     */
    private function normalizeTroops(array $troops): array
    {
        $merged = [];
        foreach ($troops as $row) {
            $type = (string) ($row['type'] ?? '');
            $tier = (int) ($row['tier'] ?? 1);
            $count = (int) ($row['count'] ?? 0);
            if ($count <= 0 || ! in_array($type, GameConfig::troopTypes(), true)) {
                continue;
            }
            $k = "{$type}:{$tier}";
            if (! isset($merged[$k])) {
                $merged[$k] = ['type' => $type, 'tier' => $tier, 'count' => 0];
            }
            $merged[$k]['count'] += $count;
        }

        return array_values($merged);
    }
}
