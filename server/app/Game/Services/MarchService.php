<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Domain\BattleSummary;
use App\Game\Domain\CityAssaultLosses;
use App\Game\Domain\DefenseLineSelector;
use App\Game\Domain\ReinforcementSplitter;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\AllianceMember;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\InventoryItem;
use App\Models\MapTile;
use App\Models\March;
use App\Models\PlayerHero;
use App\Models\Rally;
use App\Models\Troop;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Real-time marches: gather, attack_pve (bandits & 7 themed enemies), attack_city (PvP), reinforce (allies) — CLAUDE.md §11.
 */
class MarchService
{
    private ?int $battleSeed = null;

    public function __construct(
        private readonly BonusResolver $bonuses,
        private readonly ResourceService $resources,
        private readonly TroopService $troops,
        private readonly EmirService $emir,
        private readonly GemService $gems,
        private readonly ShieldService $shields,
    ) {}

    /** Optional deterministic seed hook for tests (never alters BattleSimulator). */
    public function setBattleSeed(?int $seed): void
    {
        $this->battleSeed = $seed;
    }

    public function embassyLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'embassy')->value('level') ?? 0);
    }

    public function embassyCapacity(City $city): int
    {
        return GameConfig::reinforcementCapacityForLevel($this->embassyLevel($city));
    }

    public function drillGroundLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'drill_ground')->value('level') ?? 0);
    }

    /** Max troops per single march: 5,000 + 3,000 * drill_ground_level (level 0 => 5,000). */
    public function marchCap(City $city): int
    {
        return GameConfig::marchCapForLevel($this->drillGroundLevel($city));
    }

    /** Max defending city troops per battle: 150,000 + 20,000 * wall_level (650,000 at wall 25). */
    public function defenseLineCap(City $city): int
    {
        $wallLevel = (int) ($city->buildings()->where('type', 'wall')->value('level') ?? 0);

        return GameConfig::defenseLineCapForLevel($wallLevel);
    }

    /** Reject PvP attacks or rallies against cities whose Palace is 5+ levels lower. */
    public function assertPalaceGapAllowed(City $attacker, City $defender): void
    {
        $maxGap = (int) (GameConfig::map()['march']['pvp_max_palace_gap'] ?? 5);
        if ((int) $attacker->palace_level - (int) $defender->palace_level >= $maxGap) {
            throw new GameRuleViolation(
                'target_palace_too_low',
                "Cannot attack a city whose Palace is {$maxGap} or more levels lower than yours.",
            );
        }
    }

    /**
     * Compute used reinforcement capacity directly from active marches (no cached counter).
     */
    public function reinforcementUsedCapacity(City $targetCity, ?int $excludeMarchId = null, bool $includeIncoming = true): int
    {
        $statuses = $includeIncoming
            ? [March::STATUS_MARCHING, March::STATUS_GARRISONED]
            : [March::STATUS_GARRISONED];

        $query = March::query()
            ->where('target_city_id', $targetCity->id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->whereIn('status', $statuses);

        if ($excludeMarchId !== null) {
            $query->where('id', '!=', $excludeMarchId);
        }

        $used = 0;
        foreach ($query->get(['troops']) as $march) {
            $used += $this->totalTroopCount($march->troops ?? []);
        }

        return $used;
    }

    public function sameAlliance(int $cityIdA, int $cityIdB): bool
    {
        $memberships = AllianceMember::query()
            ->whereIn('city_id', [$cityIdA, $cityIdB])
            ->pluck('alliance_id', 'city_id');

        return isset($memberships[$cityIdA], $memberships[$cityIdB])
            && (int) $memberships[$cityIdA] === (int) $memberships[$cityIdB];
    }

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
        ?string $requestId = null,
    ): March {
        // A retry of a send whose answer was lost: hand back the army that already left.
        $sent = $this->findByRequestId($city, $requestId);
        if ($sent !== null) {
            return $sent;
        }

        if (! in_array($purpose, ['gather', 'attack_pve', 'attack_city', March::PURPOSE_REINFORCE], true)) {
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

        if ($purpose === March::PURPOSE_REINFORCE) {
            if ($heroId !== null) {
                throw new GameRuleViolation('reinforce_no_hero', 'Reinforcements cannot include a hero.');
            }
            foreach ($normalized as $stack) {
                if ($stack['type'] === 'siege') {
                    throw new GameRuleViolation('reinforce_no_siege', 'Siege engines cannot be sent as reinforcements.');
                }
            }
        }

        // Pre-resolve target city ID for reinforce so we can lock both cities in ascending ID order.
        $preTargetCityId = null;
        if ($purpose === March::PURPOSE_REINFORCE) {
            $preTile = MapTile::query()
                ->where('kingdom_id', $city->kingdom_id)
                ->where('x', $toX)
                ->where('y', $toY)
                ->first();
            if ($preTile === null || $preTile->type !== MapTile::TYPE_CITY || $preTile->owner_city_id === null) {
                throw new GameRuleViolation('invalid_target', 'Target is not an ally city.');
            }
            if ((int) $preTile->owner_city_id === (int) $city->id) {
                throw new GameRuleViolation('cannot_reinforce_self', 'Cannot reinforce your own city.');
            }
            $preTargetCityId = (int) $preTile->owner_city_id;
        }

        return DB::transaction(function () use ($city, $toX, $toY, $purpose, $normalized, $formation, $heroId, $preTargetCityId, $requestId) {
            $lockedTargetCity = null;
            if ($preTargetCityId !== null) {
                $ids = array_values(array_unique([$city->id, $preTargetCityId]));
                sort($ids);
                $lockedCities = City::query()->whereIn('id', $ids)->orderBy('id')->lockForUpdate()->get()->keyBy('id');
                $city = $lockedCities->get($city->id) ?? throw (new ModelNotFoundException)->setModel(City::class, [$city->id]);
                $lockedTargetCity = $lockedCities->get($preTargetCityId);
                if ($lockedTargetCity === null) {
                    throw new GameRuleViolation('invalid_target', 'Target city no longer exists.');
                }
            } else {
                $city = City::query()->lockForUpdate()->findOrFail($city->id);
            }

            // Again under the city lock: two copies of the same request may arrive together.
            $sent = $this->findByRequestId($city, $requestId);
            if ($sent !== null) {
                return $sent;
            }

            $activeCount = March::query()
                ->where('city_id', $city->id)
                ->whereIn('status', March::ACTIVE_STATUSES)
                ->count();

            if ($activeCount >= $this->maxMarches($city)) {
                throw new GameRuleViolation('march_slots_full', 'All march slots are currently busy.');
            }

            $sendingTotal = $this->totalTroopCount($normalized);
            $marchCap = $this->marchCap($city);
            if ($sendingTotal > $marchCap) {
                throw new GameRuleViolation('march_cap_exceeded', "Cannot send more than {$marchCap} troops in a single march.");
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
                if ($tile->type === MapTile::TYPE_BIG_RAIDER_CAMP) {
                    throw new GameRuleViolation('rally_only_target', 'Big Raider Camps can only be attacked via an alliance rally.');
                }
                if ($tile->type !== 'enemy') {
                    throw new GameRuleViolation('invalid_target', 'Target is not an enemy.');
                }
                $energyCost = (int) GameConfig::map()['energy']['pve_attack_cost'];
                $this->emir->spendEnergy($city, $energyCost);
            } elseif ($purpose === March::PURPOSE_REINFORCE) {
                if ($tile->type !== MapTile::TYPE_CITY || (int) $tile->owner_city_id !== (int) $lockedTargetCity?->id) {
                    throw new GameRuleViolation('invalid_target', 'Target is not an ally city.');
                }
                if (! $this->sameAlliance($city->id, $lockedTargetCity->id)) {
                    throw new GameRuleViolation('not_same_alliance', 'You can only reinforce cities in your alliance.');
                }
                $capacity = $this->embassyCapacity($lockedTargetCity);
                if ($capacity <= 0) {
                    throw new GameRuleViolation('no_embassy', 'Target city has no Embassy to receive reinforcements.');
                }
                $used = $this->reinforcementUsedCapacity($lockedTargetCity, includeIncoming: true);
                $sending = $this->totalTroopCount($normalized);
                if ($used + $sending > $capacity) {
                    throw new GameRuleViolation('reinforce_capacity_exceeded', 'Target city Embassy cannot hold that many reinforcing troops.');
                }
                $targetCityId = $lockedTargetCity->id;
            } else {
                if ($tile->type !== MapTile::TYPE_CITY || $tile->owner_city_id === null) {
                    throw new GameRuleViolation('invalid_target', 'Target is not a player city.');
                }
                if ((int) $tile->owner_city_id === (int) $city->id) {
                    throw new GameRuleViolation('cannot_attack_self', 'Cannot attack your own city.');
                }
                $defenderCity = City::query()->findOrFail($tile->owner_city_id);
                if ($this->sameAlliance($city->id, $defenderCity->id)) {
                    throw new GameRuleViolation('cannot_attack_ally', 'Cannot attack a member of your own alliance.');
                }
                $this->assertPalaceGapAllowed($city, $defenderCity);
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
                    ->whereIn('status', March::ACTIVE_STATUSES)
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
                'request_id' => $requestId,
            ]);

            return $march;
        });
    }

    /** The march this city already sent with the same client request number, if any. */
    private function findByRequestId(City $city, ?string $requestId): ?March
    {
        if ($requestId === null || $requestId === '') {
            return null;
        }

        return March::query()
            ->where('city_id', $city->id)
            ->where('request_id', $requestId)
            ->first();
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
        if (! in_array($purpose, ['gather', 'attack_pve', 'attack_city', March::PURPOSE_REINFORCE], true)) {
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

        if ($purpose === March::PURPOSE_REINFORCE) {
            if ($heroId !== null) {
                throw new GameRuleViolation('reinforce_no_hero', 'Reinforcements cannot include a hero.');
            }
            foreach ($normalized as $stack) {
                if ($stack['type'] === 'siege') {
                    throw new GameRuleViolation('reinforce_no_siege', 'Siege engines cannot be sent as reinforcements.');
                }
            }
        }

        $used = March::query()
            ->where('city_id', $city->id)
            ->whereIn('status', March::ACTIVE_STATUSES)
            ->count();

        $result = [
            'travel_seconds' => $this->travelSeconds($city->x, $city->y, $toX, $toY, $normalized),
            'load' => $this->armyLoad($normalized),
            'march_cap' => $this->marchCap($city),
            'slots' => [
                'used' => $used,
                'max' => $this->maxMarches($city),
            ],
        ];

        // Read-only power & difficulty estimate for attack_pve ONLY (never expose PvP target power without scout).
        if ($purpose === 'attack_pve') {
            $yourPower = $this->troops->stacksPower($normalized);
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
            $recommendedPower = max(1, $this->troops->stacksPower([['tier' => $enemyTier, 'count' => $enemyCount]]));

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
            if ($march->purpose === March::PURPOSE_RALLY) {
                throw new GameRuleViolation('rally_march_cannot_recall', 'Rally marches must be withdrawn or cancelled via the rally.');
            }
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

    /** Process every arrived or returned march for $city in unified chronological order (including incoming reinforcements, attacks, and rallies). */
    public function finishDue(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        // Point 2 safety net: return any orphaned active rally march whose rally_id became null.
        $done += $this->recoverOrphanedRallyMarches($city->id, isolateErrors: false);

        // Point 4: Launch due gathering rallies first so their arrives_at enters the unified timeline.
        $rallyService = app(RallyService::class);
        $done += $rallyService->launchDueRalliesForCity($city, $now);

        // Before settling any attack on a city (from attacker or defender), settle ALL due events
        // targeting those cities from ANY player in strict unified chronological order.
        $dueOutgoingAttackTargetIds = March::query()
            ->where('city_id', $city->id)
            ->where('purpose', 'attack_city')
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '<=', $now)
            ->whereNotNull('target_city_id')
            ->pluck('target_city_id')
            ->map(fn ($id) => (int) $id)
            ->all();

        $dueRallyTargetIds = $rallyService->dueMarchingRalliesForCity($city, $now)
            ->where('target_type', Rally::TARGET_CITY)
            ->pluck('target_city_id')
            ->filter()
            ->map(fn ($id) => (int) $id)
            ->all();

        $targetCityIds = array_values(array_unique(array_merge(
            [$city->id],
            $dueOutgoingAttackTargetIds,
            $dueRallyTargetIds,
        )));

        $done += $this->resolveDueAttacksOnCities($targetCityIds, $now);

        $arrivedMarches = March::query()
            ->where(function ($q) use ($city) {
                $q->where('city_id', $city->id)
                    ->orWhere(function ($q2) use ($city) {
                        $q2->where('target_city_id', $city->id)
                            ->whereIn('purpose', [March::PURPOSE_REINFORCE, 'attack_city']);
                    });
            })
            ->where('purpose', '!=', March::PURPOSE_RALLY)
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();

        $arrivedRallies = $rallyService->dueMarchingRalliesForCity($city, $now);

        $done += $this->resolveUnifiedArrivals($arrivedMarches, $arrivedRallies, $now, isolateErrors: false);

        $returned = March::query()
            ->where('city_id', $city->id)
            ->where('status', March::STATUS_RETURNING)
            ->where('returns_at', '<=', $now)
            ->orderBy('returns_at')
            ->orderBy('id')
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

    /** For game:finish-actions safety net: resolves marches and rallies globally in unified chronological order with per-item error isolation. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $done += $this->recoverOrphanedRallyMarches(null, isolateErrors: true);

        $rallyService = app(RallyService::class);
        $done += $rallyService->launchAllDueRallies($now, isolateErrors: true);

        $arrivedMarches = March::query()
            ->where('purpose', '!=', March::PURPOSE_RALLY)
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();

        $arrivedRallies = Rally::query()
            ->where('status', Rally::STATUS_MARCHING)
            ->whereNotNull('arrives_at')
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();

        $done += $this->resolveUnifiedArrivals($arrivedMarches, $arrivedRallies, $now, isolateErrors: true);

        $returned = March::query()
            ->where('status', March::STATUS_RETURNING)
            ->where('returns_at', '<=', $now)
            ->orderBy('returns_at')
            ->orderBy('id')
            ->get();

        foreach ($returned as $march) {
            try {
                $done += $this->resolveReturn($march) ? 1 : 0;
            } catch (\Throwable $e) {
                report($e);
            }
        }

        return $done;
    }

    /**
     * Point 2 safety net: any active rally march with rally_id = null returns its troops to the owner city
     * so no army, march slot, or hero can ever remain stuck.
     */
    public function recoverOrphanedRallyMarches(?int $cityId = null, bool $isolateErrors = false): int
    {
        $query = March::query()
            ->where('purpose', March::PURPOSE_RALLY)
            ->whereNull('rally_id')
            ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_RALLY_WAITING])
            ->orderBy('id');

        if ($cityId !== null) {
            $query->where('city_id', $cityId);
        }

        $orphans = $query->get();
        $recovered = 0;

        foreach ($orphans as $orphan) {
            try {
                $ok = DB::transaction(function () use ($orphan): bool {
                    $march = March::query()->lockForUpdate()->find($orphan->id);
                    if ($march === null || $march->rally_id !== null || ! in_array($march->status, [March::STATUS_MARCHING, March::STATUS_RALLY_WAITING], true)) {
                        return false;
                    }

                    $city = City::query()->lockForUpdate()->find($march->city_id);
                    if ($city === null) {
                        $march->status = March::STATUS_DONE;
                        $march->save();

                        return true;
                    }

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

                    $march->status = March::STATUS_DONE;
                    $march->returns_at = now();
                    $march->save();

                    $this->emir->syncCityPower($city);
                    $this->resources->recalculate($city);

                    return true;
                });
                $recovered += $ok ? 1 : 0;
            } catch (\Throwable $e) {
                if (! $isolateErrors) {
                    throw $e;
                }
                report($e);
            }
        }

        return $recovered;
    }

    /**
     * Resolve marches and rallies in a single unified chronological timeline by arrives_at.
     * Tie-breaker at equal timestamps: reinforcements (0) -> solo marches (1) -> rallies (2) -> id ASC.
     *
     * @param  Collection<int, March>  $marches
     * @param  Collection<int, Rally>  $rallies
     */
    private function resolveUnifiedArrivals(Collection $marches, Collection $rallies, Carbon $now, bool $isolateErrors): int
    {
        /** @var list<array{kind: string, time: int, priority: int, id: int, march?: March, rally_id?: int}> $events */
        $events = [];

        foreach ($marches as $m) {
            $events[] = [
                'kind' => 'march',
                'time' => $m->arrives_at->getTimestamp(),
                'priority' => $m->purpose === March::PURPOSE_REINFORCE ? 0 : 1,
                'id' => (int) $m->id,
                'march' => $m,
            ];
        }

        foreach ($rallies as $r) {
            if ($r->arrives_at === null) {
                continue;
            }
            $events[] = [
                'kind' => 'rally',
                'time' => $r->arrives_at->getTimestamp(),
                'priority' => 2,
                'id' => (int) $r->id,
                'rally_id' => (int) $r->id,
            ];
        }

        usort($events, static function (array $a, array $b): int {
            if ($a['time'] !== $b['time']) {
                return $a['time'] <=> $b['time'];
            }
            if ($a['priority'] !== $b['priority']) {
                return $a['priority'] <=> $b['priority'];
            }

            return $a['id'] <=> $b['id'];
        });

        $rallyService = app(RallyService::class);
        $done = 0;

        foreach ($events as $event) {
            try {
                if ($event['kind'] === 'march') {
                    $done += $this->resolveArrival($event['march'], $now) ? 1 : 0;
                } else {
                    $done += $rallyService->resolveRallyArrivalById($event['rally_id'], $now) ? 1 : 0;
                }
            } catch (\Throwable $e) {
                if (! $isolateErrors) {
                    throw $e;
                }
                report($e);
            }
        }

        return $done;
    }

    /**
     * Settle all incoming reinforcements targeting $targetCityId whose arrives_at <= $cutoff.
     */
    public function resolveDueReinforcementsBefore(int $targetCityId, Carbon $cutoff): int
    {
        $dueReinforcements = March::query()
            ->where('target_city_id', $targetCityId)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '<=', $cutoff)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();

        $done = 0;
        foreach ($dueReinforcements as $reinf) {
            $done += $this->resolveArrival($reinf, $cutoff) ? 1 : 0;
        }

        return $done;
    }

    /**
     * Resolve all due incoming PvP attacks (`arrives_at <= $now`) on $targetCityId
     * before a state change (withdraw/sendBack/leave/kick/delete).
     */
    public function resolveDueAttacksOnCity(int $targetCityId, ?Carbon $now = null): int
    {
        return $this->resolveDueAttacksOnCities([$targetCityId], $now);
    }

    /**
     * Resolve all due incoming PvP attacks (`arrives_at <= $now`) targeting any of $targetCityIds
     * in strict chronological order before a state change.
     *
     * @param  list<int>  $targetCityIds
     */
    public function resolveDueAttacksOnCities(array $targetCityIds, ?Carbon $now = null): int
    {
        $ids = array_values(array_unique(array_filter(array_map('intval', $targetCityIds))));
        if ($ids === []) {
            return 0;
        }

        $now ??= now();
        $rallyService = app(RallyService::class);
        $done = $rallyService->launchDueRalliesOnCities($ids, $now);

        $dueAttacks = March::query()
            ->whereIn('target_city_id', $ids)
            ->whereIn('purpose', ['attack_city', March::PURPOSE_REINFORCE])
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();

        $dueRallies = Rally::query()
            ->whereIn('target_city_id', $ids)
            ->where('status', Rally::STATUS_MARCHING)
            ->whereNotNull('arrives_at')
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();

        $done += $this->resolveUnifiedArrivals($dueAttacks, $dueRallies, $now, isolateErrors: false);

        return $done;
    }

    /**
     * Withdraw a reinforcement march belonging to $senderCity (full march duration, idempotent).
     */
    public function withdrawReinforcement(City $senderCity, int $marchId): March
    {
        $preMarch = March::query()
            ->where('id', $marchId)
            ->where('city_id', $senderCity->id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->first(['target_city_id']);
        if ($preMarch !== null && $preMarch->target_city_id !== null) {
            $this->resolveDueAttacksOnCity((int) $preMarch->target_city_id);
        }

        return DB::transaction(function () use ($senderCity, $marchId) {
            $march = March::query()->lockForUpdate()->find($marchId);
            if ($march === null || $march->purpose !== March::PURPOSE_REINFORCE || (int) $march->city_id !== (int) $senderCity->id) {
                throw (new ModelNotFoundException)->setModel(March::class, [$marchId]);
            }

            $cityIds = array_values(array_unique(array_filter([$march->city_id, $march->target_city_id])));
            sort($cityIds);
            City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get();

            if ($march->status === March::STATUS_RETURNING) {
                return $march;
            }
            if ($march->status === March::STATUS_DONE) {
                throw new GameRuleViolation('already_returned', 'This reinforcement has already returned.');
            }

            $fullTravel = max(1, (int) $march->departs_at->diffInSeconds($march->arrives_at));
            $march->status = March::STATUS_RETURNING;
            $march->returns_at = now()->addSeconds($fullTravel);
            $march->save();

            return $march;
        });
    }

    /**
     * Host city sends back a garrisoned ally reinforcement (full march duration, idempotent).
     */
    public function sendBackReinforcement(City $hostCity, int $marchId): March
    {
        $this->resolveDueAttacksOnCity($hostCity->id);

        return DB::transaction(function () use ($hostCity, $marchId) {
            $march = March::query()->lockForUpdate()->find($marchId);
            if ($march === null || $march->purpose !== March::PURPOSE_REINFORCE || (int) $march->target_city_id !== (int) $hostCity->id) {
                throw (new ModelNotFoundException)->setModel(March::class, [$marchId]);
            }

            $cityIds = array_values(array_unique(array_filter([$march->city_id, $march->target_city_id])));
            sort($cityIds);
            City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get();

            if ($march->status === March::STATUS_RETURNING) {
                return $march;
            }
            if ($march->status !== March::STATUS_GARRISONED) {
                throw new GameRuleViolation('not_garrisoned', 'This reinforcement is not currently garrisoned in your city.');
            }

            $fullTravel = max(1, (int) $march->departs_at->diffInSeconds($march->arrives_at));
            $march->status = March::STATUS_RETURNING;
            $march->returns_at = now()->addSeconds($fullTravel);
            $march->save();

            return $march;
        });
    }

    /**
     * Return all reinforcements sent BY or TO $cityId in a separate lock-ordered transaction
     * (called after alliance leave/kick/dissolve so lock ordering stays marches-by-id -> cities-by-id).
     */
    public function returnReinforcementsForCity(int $cityId): int
    {
        $ids = March::query()
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_GARRISONED])
            ->where(function ($q) use ($cityId) {
                $q->where('city_id', $cityId)
                    ->orWhere('target_city_id', $cityId);
            })
            ->orderBy('id')
            ->pluck('id')
            ->all();

        return $this->flipReinforcementsToReturning($ids);
    }

    /**
     * Return all incoming reinforcements targeting $hostCityId before host city deletion.
     */
    public function returnIncomingReinforcementsForHost(int $hostCityId): int
    {
        $ids = March::query()
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->where('target_city_id', $hostCityId)
            ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_GARRISONED])
            ->orderBy('id')
            ->pluck('id')
            ->all();

        return $this->flipReinforcementsToReturning($ids);
    }

    /**
     * Full Embassy reinforcement overview for $city (incoming, garrisoned, outgoing).
     *
     * @return array<string, mixed>
     */
    public function presentReinforcements(City $city): array
    {
        $this->finishDue($city);

        $embassyLevel = $this->embassyLevel($city);
        $capacity = $this->embassyCapacity($city);

        $incoming = March::query()
            ->where('target_city_id', $city->id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->where('status', March::STATUS_MARCHING)
            ->with('city')
            ->orderBy('arrives_at')
            ->get();

        $garrisoned = March::query()
            ->where('target_city_id', $city->id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->where('status', March::STATUS_GARRISONED)
            ->with('city')
            ->orderBy('id')
            ->get();

        $outgoing = March::query()
            ->where('city_id', $city->id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->whereIn('status', March::ACTIVE_STATUSES)
            ->with('targetCity')
            ->orderBy('id')
            ->get();

        $incomingCount = $incoming->sum(fn (March $m) => $this->totalTroopCount($m->troops ?? []));
        $garrisonedCount = $garrisoned->sum(fn (March $m) => $this->totalTroopCount($m->troops ?? []));

        return [
            'embassy_level' => $embassyLevel,
            'capacity' => $capacity,
            'incoming_count' => $incomingCount,
            'garrisoned_count' => $garrisonedCount,
            'used_capacity' => $incomingCount + $garrisonedCount,
            'incoming' => $incoming->map(fn (March $m) => $this->presentReinforcementRow($m, 'incoming'))->values()->all(),
            'garrisoned' => $garrisoned->map(fn (March $m) => $this->presentReinforcementRow($m, 'garrisoned'))->values()->all(),
            'outgoing' => $outgoing->map(fn (March $m) => $this->presentReinforcementRow($m, 'outgoing'))->values()->all(),
        ];
    }

    /**
     * Target ally Embassy capacity details before sending a reinforcement.
     *
     * @return array<string, mixed>
     */
    public function targetReinforcementCapacity(City $viewer, int $targetCityId): array
    {
        if ((int) $viewer->id === $targetCityId) {
            throw new GameRuleViolation('cannot_reinforce_self', 'Cannot reinforce your own city.');
        }

        $target = City::query()
            ->where('kingdom_id', $viewer->kingdom_id)
            ->find($targetCityId);

        if ($target === null) {
            throw (new ModelNotFoundException)->setModel(City::class, [$targetCityId]);
        }

        if (! $this->sameAlliance($viewer->id, $target->id)) {
            throw new GameRuleViolation('not_same_alliance', 'You can only reinforce cities in your alliance.');
        }

        $this->finishDue($target);

        $embassyLevel = $this->embassyLevel($target);
        $capacity = $this->embassyCapacity($target);
        $used = $this->reinforcementUsedCapacity($target, includeIncoming: true);

        return [
            'city_id' => $target->id,
            'city_name' => $target->name,
            'x' => $target->x,
            'y' => $target->y,
            'embassy_level' => $embassyLevel,
            'capacity' => $capacity,
            'used' => $used,
            'remaining' => max(0, $capacity - $used),
        ];
    }

    /** @param list<int> $marchIds */
    private function flipReinforcementsToReturning(array $marchIds): int
    {
        if ($marchIds === []) {
            return 0;
        }

        sort($marchIds);

        return DB::transaction(function () use ($marchIds) {
            $lockedMarches = March::query()
                ->whereIn('id', $marchIds)
                ->orderBy('id')
                ->lockForUpdate()
                ->get();

            $cityIds = [];
            foreach ($lockedMarches as $m) {
                $cityIds[] = (int) $m->city_id;
                if ($m->target_city_id !== null) {
                    $cityIds[] = (int) $m->target_city_id;
                }
            }
            $cityIds = array_values(array_unique($cityIds));
            sort($cityIds);
            if ($cityIds !== []) {
                City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get();
            }

            $now = now();
            $changed = 0;
            foreach ($lockedMarches as $m) {
                if (! in_array($m->status, [March::STATUS_MARCHING, March::STATUS_GARRISONED], true)) {
                    continue;
                }
                $fullTravel = max(1, (int) $m->departs_at->diffInSeconds($m->arrives_at));
                $m->status = March::STATUS_RETURNING;
                $m->returns_at = $now->copy()->addSeconds($fullTravel);
                $m->save();
                $changed++;
            }

            return $changed;
        });
    }

    /** @return array<string, mixed> */
    private function presentReinforcementRow(March $m, string $direction): array
    {
        $troopsCount = $this->totalTroopCount($m->troops ?? []);
        $woundedCount = $this->totalWoundedCount($m->troops ?? []);

        return [
            'id' => $m->id,
            'direction' => $direction,
            'status' => $m->status,
            'from_city_id' => $m->city_id,
            'from_city_name' => $direction === 'outgoing' ? null : ($m->city?->name ?? ''),
            'target_city_id' => $m->target_city_id,
            'target_city_name' => $direction === 'outgoing' ? ($m->targetCity?->name ?? '') : null,
            'from_x' => $m->from_x,
            'from_y' => $m->from_y,
            'to_x' => $m->to_x,
            'to_y' => $m->to_y,
            'troops_count' => $troopsCount,
            'wounded_count' => $woundedCount,
            'troops' => $m->troops ?? [],
            'departs_at' => $m->departs_at->toIso8601String(),
            'arrives_at' => $m->arrives_at->toIso8601String(),
            'returns_at' => $m->returns_at?->toIso8601String(),
        ];
    }

    private function resolveArrival(March $march, Carbon $now): bool
    {
        // Item 7: Before resolving a PvP attack on a city, settle every incoming reinforcement
        // that arrived on or before the attack's arrives_at, regardless of whose finishDue ran.
        if ($march->purpose === 'attack_city' && $march->target_city_id !== null) {
            $dueReinforcements = March::query()
                ->where('target_city_id', $march->target_city_id)
                ->where('purpose', March::PURPOSE_REINFORCE)
                ->where('status', March::STATUS_MARCHING)
                ->where('arrives_at', '<=', $march->arrives_at)
                ->orderBy('arrives_at')
                ->orderBy('id')
                ->get();

            foreach ($dueReinforcements as $reinf) {
                $this->resolveArrival($reinf, $march->arrives_at);
            }
        }

        return DB::transaction(function () use ($march) {
            // Item 17: Always lock marches in ascending ID order FIRST, then cities in ascending ID order.
            if ($march->purpose === 'attack_city' && $march->target_city_id !== null) {
                $garrisonIds = March::query()
                    ->where('target_city_id', $march->target_city_id)
                    ->where('purpose', March::PURPOSE_REINFORCE)
                    ->where('status', March::STATUS_GARRISONED)
                    ->pluck('id')
                    ->all();

                $marchIds = array_values(array_unique(array_merge([$march->id], $garrisonIds)));
                sort($marchIds);

                $lockedMarches = March::query()
                    ->whereIn('id', $marchIds)
                    ->orderBy('id')
                    ->lockForUpdate()
                    ->get()
                    ->keyBy('id');

                $march = $lockedMarches->get($march->id);
                if ($march === null || $march->status !== March::STATUS_MARCHING) {
                    return false;
                }

                $garrisoned = $lockedMarches
                    ->filter(fn (March $m) => (int) $m->id !== (int) $march->id
                        && $m->purpose === March::PURPOSE_REINFORCE
                        && $m->status === March::STATUS_GARRISONED
                        && (int) $m->target_city_id === (int) $march->target_city_id)
                    ->sortBy('id')
                    ->values();

                $cityIds = array_values(array_unique(array_merge(
                    [$march->city_id, $march->target_city_id],
                    $garrisoned->pluck('city_id')->all(),
                )));
                sort($cityIds);

                $lockedCities = City::query()
                    ->whereIn('id', $cityIds)
                    ->orderBy('id')
                    ->lockForUpdate()
                    ->get()
                    ->keyBy('id');

                $city = $lockedCities->get($march->city_id);
                $lockedDefender = $lockedCities->get($march->target_city_id);
                if ($city === null) {
                    return false;
                }

                $travel = max(1, (int) $march->departs_at->diffInSeconds($march->arrives_at));
                $returnsAt = $march->arrives_at->copy()->addSeconds($travel);

                $this->handlePvpArrival($city, $march, $lockedDefender, $garrisoned, $lockedCities);

                $march->status = March::STATUS_RETURNING;
                $march->returns_at = $returnsAt;
                $march->save();

                app(EventService::class)->recordProgress($city, 'map_march', 1, 60);

                return true;
            }

            $march = March::query()->lockForUpdate()->find($march->id);
            if ($march === null || $march->status !== March::STATUS_MARCHING) {
                return false;
            }

            if ($march->purpose === March::PURPOSE_REINFORCE) {
                $cityIds = array_values(array_unique(array_filter([$march->city_id, $march->target_city_id])));
                sort($cityIds);
                $lockedCities = City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id');
                $city = $lockedCities->get($march->city_id);
                $targetCity = $march->target_city_id !== null ? $lockedCities->get($march->target_city_id) : null;
                if ($city === null) {
                    return false;
                }

                $travel = max(1, (int) $march->departs_at->diffInSeconds($march->arrives_at));
                $returnsAt = $march->arrives_at->copy()->addSeconds($travel);

                $canGarrison = false;
                if ($targetCity !== null && $this->sameAlliance($city->id, $targetCity->id)) {
                    $capacity = $this->embassyCapacity($targetCity);
                    $garrisonedUsed = $this->reinforcementUsedCapacity($targetCity, excludeMarchId: $march->id, includeIncoming: false);
                    $incomingCount = $this->totalTroopCount($march->troops ?? []);
                    $canGarrison = $capacity > 0 && ($garrisonedUsed + $incomingCount <= $capacity);
                }

                if ($canGarrison) {
                    $march->status = March::STATUS_GARRISONED;
                    $march->returns_at = null;
                    $march->save();
                    // Item 5: Sender pays wheat upkeep & retains troop power for garrisoned troops.
                    $this->emir->syncCityPower($city);
                    $this->resources->recalculate($city);
                } else {
                    $march->status = March::STATUS_RETURNING;
                    $march->returns_at = $returnsAt;
                    $march->save();
                }

                // Item 6: Reinforce never records map_march or awards race points.
                return true;
            }

            $city = City::query()->lockForUpdate()->findOrFail($march->city_id);

            $travel = max(1, (int) $march->departs_at->diffInSeconds($march->arrives_at));
            $returnsAt = $march->arrives_at->copy()->addSeconds($travel);

            if ($march->purpose === 'gather') {
                $this->handleGatherArrival($march);
            } elseif ($march->purpose === 'attack_pve') {
                $this->handlePveArrival($city, $march);
            } elseif ($march->purpose === 'attack_city') {
                $this->handlePvpArrival($city, $march, null);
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

        app(BattleRecordService::class)->record($report);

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

    /**
     * @param  Collection<int, March>|null  $garrisonedReinforcements
     * @param  Collection<int, City>|null  $lockedCities
     */
    private function handlePvpArrival(
        City $attackerCity,
        March $march,
        ?City $lockedDefender = null,
        ?Collection $garrisonedReinforcements = null,
        ?Collection $lockedCities = null,
    ): void {
        $defenderCity = $lockedDefender ?? ($march->target_city_id
            ? City::query()->lockForUpdate()->find($march->target_city_id)
            : null);

        if ($defenderCity === null || $defenderCity->hasShield() || $this->sameAlliance($attackerCity->id, $defenderCity->id)) {
            return; // Shielded or became allies in the meantime -> march returns safely with no battle or loot.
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

        // Only include garrisoned reinforcements that:
        // - arrived on or before this attack's arrives_at (even if host opened app later),
        // - do NOT belong to the attacker city itself,
        // - still share the defender's alliance at battle time.
        /** @var list<March> $participating */
        $participating = [];
        foreach ($garrisonedReinforcements ?? [] as $reinf) {
            if ($reinf->arrives_at->gt($march->arrives_at)) {
                continue;
            }
            if ((int) $reinf->city_id === (int) $attackerCity->id) {
                continue;
            }
            if (! $this->sameAlliance($defenderCity->id, (int) $reinf->city_id)) {
                continue;
            }
            if ($this->totalTroopCount($reinf->troops ?? []) <= 0) {
                continue;
            }
            if ($lockedCities !== null && ! $lockedCities->has($reinf->city_id)) {
                continue;
            }
            $participating[] = $reinf;
        }

        $wallLevel = (int) ($defenderCity->buildings()->where('type', 'wall')->value('level') ?? 0);
        $atkHospFree = $this->troops->freeHospitalBeds($attackerCity);
        $defCityFreeBeds = $this->troops->freeHospitalBeds($defenderCity);

        $battleCfg = GameConfig::battleConfig();
        $excludeDefSiege = (bool) ($battleCfg['siege']['defender_excludes_siege'] ?? true);

        // Rules 4 & 5: Defense line caps fighting city troops at 15,000 + 2,000 * wall_level.
        // Defender siege neither fights nor takes defense-line slots; reserve stays untouched for next attack.
        $defenseCap = $this->defenseLineCap($defenderCity);
        $defenseLine = DefenseLineSelector::select($defTroops, $defenseCap, $excludeDefSiege);
        $fightingCityTroops = $defenseLine['fighting'];
        // When no reserve was split off (total non-siege <= cap), pass original $defTroops for 100% parity
        // with pre-20b battles (BattleSimulator handles parked siege identically).
        $soloDefTroops = $defenseLine['reserve_total'] > 0 ? $fightingCityTroops : $defTroops;

        if ($participating === []) {
            // Unreinforced city: identical inputs & seed path when under defense line cap.
            $res = BattleSimulator::run(
                [
                    'troops' => $march->troops,
                    'formation' => $march->formation,
                    'bonuses' => $this->bonuses->all($attackerCity, $march->hero_id ? ['hero_id' => $march->hero_id] : []),
                    'hungry' => (bool) $attackerCity->hungry,
                    'hospital_free' => $atkHospFree,
                ],
                [
                    'troops' => $soloDefTroops,
                    'formation' => 'shield_wall',
                    'bonuses' => $this->bonuses->all($defenderCity),
                    'hungry' => (bool) $defenderCity->hungry,
                    'hospital_free' => $defCityFreeBeds,
                    'wall_bonus' => $wallLevel * 0.02,
                ],
                $battleCfg,
                mode: 'pvp',
                seed: $this->battleSeed,
            );

            // Apply defender losses (only fighting troops can be lost; reserve stays untouched).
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

            $allySummaries = [];
        } else {
            // Combined defense: city defense line + participating allied reinforcements ON TOP of the line.
            // Item 9: Defender city's buffs and formation apply; BattleSimulator is untouched.
            $freeBedsByCityId = [$defenderCity->id => $defCityFreeBeds];
            $ownerContributions = [
                'city' => [
                    'city_id' => $defenderCity->id,
                    'stacks' => $this->stackCountMap($soloDefTroops),
                ],
            ];
            $combinedDefTroops = $soloDefTroops;

            foreach ($participating as $reinf) {
                $allyCityId = (int) $reinf->city_id;
                if (! isset($freeBedsByCityId[$allyCityId])) {
                    $allyCity = $lockedCities?->get($allyCityId) ?? City::query()->findOrFail($allyCityId);
                    $freeBedsByCityId[$allyCityId] = $this->troops->freeHospitalBeds($allyCity);
                }

                $reinfHealthy = [];
                foreach ($reinf->troops ?? [] as $stack) {
                    $cnt = (int) ($stack['count'] ?? 0);
                    if ($cnt > 0) {
                        $reinfHealthy[] = [
                            'type' => (string) $stack['type'],
                            'tier' => (int) $stack['tier'],
                            'count' => $cnt,
                        ];
                        $combinedDefTroops[] = [
                            'type' => (string) $stack['type'],
                            'tier' => (int) $stack['tier'],
                            'count' => $cnt,
                        ];
                    }
                }

                $ownerContributions["march:{$reinf->id}"] = [
                    'city_id' => $allyCityId,
                    'stacks' => $this->stackCountMap($reinfHealthy),
                ];
            }

            // Reinforced defense: pass PHP_INT_MAX so BattleSimulator outputs all losses as wounded,
            // then ReinforcementSplitter splits proportionally and caps each owner by their own free beds
            // using config defender_excess_dead (no owner with free beds suffers dead troops).
            $res = BattleSimulator::run(
                [
                    'troops' => $march->troops,
                    'formation' => $march->formation,
                    'bonuses' => $this->bonuses->all($attackerCity, $march->hero_id ? ['hero_id' => $march->hero_id] : []),
                    'hungry' => (bool) $attackerCity->hungry,
                    'hospital_free' => $atkHospFree,
                ],
                [
                    'troops' => $combinedDefTroops,
                    'formation' => 'shield_wall',
                    'bonuses' => $this->bonuses->all($defenderCity),
                    'hungry' => (bool) $defenderCity->hungry,
                    'hospital_free' => PHP_INT_MAX,
                    'wall_bonus' => $wallLevel * 0.02,
                ],
                $battleCfg,
                mode: 'pvp',
                seed: $this->battleSeed,
            );

            // Proportional split + per-owner hospital cap using config defender_excess_dead.
            $excessDeadRatio = (float) ($battleCfg['loss_rules']['pvp']['defender_excess_dead'] ?? 0.50);
            $allocated = ReinforcementSplitter::split(
                $res['defender']['stacks'],
                $ownerContributions,
                $freeBedsByCityId,
                $excessDeadRatio,
            );

            // Rebuild defender totals & stacks from post-split results for BattleReport and auto-shield.
            $aggByKey = [];
            foreach ($res['defender']['stacks'] as $simStack) {
                $k = "{$simStack['type']}:{$simStack['tier']}";
                $aggByKey[$k] = [
                    'type' => (string) $simStack['type'],
                    'tier' => (int) $simStack['tier'],
                    'initial' => 0,
                    'remaining' => 0,
                    'wounded' => 0,
                    'dead' => 0,
                ];
            }
            foreach ($allocated as $ownerStacks) {
                foreach ($ownerStacks as $st) {
                    $k = "{$st['type']}:{$st['tier']}";
                    if (! isset($aggByKey[$k])) {
                        $aggByKey[$k] = [
                            'type' => (string) $st['type'],
                            'tier' => (int) $st['tier'],
                            'initial' => 0,
                            'remaining' => 0,
                            'wounded' => 0,
                            'dead' => 0,
                        ];
                    }
                    $aggByKey[$k]['initial'] += (int) $st['initial'];
                    $aggByKey[$k]['remaining'] += (int) $st['remaining'];
                    $aggByKey[$k]['wounded'] += (int) $st['wounded'];
                    $aggByKey[$k]['dead'] += (int) $st['dead'];
                }
            }
            $excludeDefSiege = (bool) ($battleCfg['siege']['defender_excludes_siege'] ?? true);
            $postDefStacks = array_values($aggByKey);
            $postDefWounded = 0;
            $postDefDead = 0;
            $postDefRemaining = 0;
            $postDefRemainingPower = 0.0;
            foreach ($postDefStacks as $st) {
                $postDefWounded += $st['wounded'];
                $postDefDead += $st['dead'];
                if (! ($excludeDefSiege && $st['type'] === 'siege')) {
                    $postDefRemaining += $st['remaining'];
                    $postDefRemainingPower += $st['remaining'] * (float) (2 ** ($st['tier'] - 1));
                }
            }
            $res['defender']['stacks'] = $postDefStacks;
            $res['defender']['wounded_total'] = $postDefWounded;
            $res['defender']['dead_total'] = $postDefDead;
            $res['defender']['remaining_total'] = $postDefRemaining;
            $res['defender']['remaining_power'] = (int) round($postDefRemainingPower);

            // Apply defender city's own losses.
            foreach ($allocated['city'] ?? [] as $stack) {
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

            // Apply each participating reinforcement's losses, preserving prior wounded, and auto-return/close if 0 healthy.
            $allySummaries = [];
            $allyCitiesToSync = [];

            foreach ($participating as $reinf) {
                $ownerKey = "march:{$reinf->id}";
                $reinfStacks = $allocated[$ownerKey] ?? [];
                $allyCityId = (int) $reinf->city_id;
                $allyCity = $lockedCities?->get($allyCityId) ?? City::query()->findOrFail($allyCityId);
                $allyCitiesToSync[$allyCityId] = $allyCity;

                $priorWounded = [];
                foreach ($reinf->troops ?? [] as $st) {
                    $k = "{$st['type']}:{$st['tier']}";
                    $priorWounded[$k] = ($priorWounded[$k] ?? 0) + max(0, (int) ($st['wounded'] ?? 0));
                }

                $allocByKey = [];
                foreach ($reinfStacks as $st) {
                    $allocByKey["{$st['type']}:{$st['tier']}"] = $st;
                }

                $allKeys = array_values(array_unique(array_merge(array_keys($priorWounded), array_keys($allocByKey))));
                $updatedTroops = [];
                $healthyLeft = 0;
                $woundedTotalOnMarch = 0;

                foreach ($allKeys as $k) {
                    [$tType, $tTierStr] = explode(':', $k);
                    $tTier = (int) $tTierStr;
                    $newCount = isset($allocByKey[$k]) ? (int) $allocByKey[$k]['remaining'] : 0;
                    $newWounded = ($priorWounded[$k] ?? 0) + (isset($allocByKey[$k]) ? (int) $allocByKey[$k]['wounded'] : 0);

                    if ($newCount > 0 || $newWounded > 0) {
                        $updatedTroops[] = [
                            'type' => $tType,
                            'tier' => $tTier,
                            'count' => $newCount,
                            'wounded' => $newWounded,
                        ];
                        $healthyLeft += $newCount;
                        $woundedTotalOnMarch += $newWounded;
                    }
                }

                $reinf->troops = $updatedTroops;

                // Item 12 + Review Fix 5: If no healthy troops remain, return automatically from attack arrival time.
                if ($healthyLeft <= 0) {
                    if ($woundedTotalOnMarch > 0) {
                        $reinfTravel = max(1, (int) $reinf->departs_at->diffInSeconds($reinf->arrives_at));
                        $reinf->status = March::STATUS_RETURNING;
                        $reinf->returns_at = $march->arrives_at->copy()->addSeconds($reinfTravel);
                    } else {
                        $reinf->status = March::STATUS_DONE;
                        $reinf->returns_at = $march->arrives_at->copy();
                    }
                }
                $reinf->save();

                // Aggregate ally battle losses for their battle report mail (Item 13).
                if (! isset($allySummaries[$allyCityId])) {
                    $allySummaries[$allyCityId] = [
                        'city' => $allyCity,
                        'initial_total' => 0,
                        'remaining_total' => 0,
                        'wounded_total' => 0,
                        'dead_total' => 0,
                        'stacks' => [],
                    ];
                }
                foreach ($reinfStacks as $st) {
                    $allySummaries[$allyCityId]['initial_total'] += (int) $st['initial'];
                    $allySummaries[$allyCityId]['remaining_total'] += (int) $st['remaining'];
                    $allySummaries[$allyCityId]['wounded_total'] += (int) $st['wounded'];
                    $allySummaries[$allyCityId]['dead_total'] += (int) $st['dead'];
                    $allySummaries[$allyCityId]['stacks'][] = $st;
                }
            }

            // Item 5: Recompute ally city power & wheat upkeep after garrisoned losses/return.
            foreach ($allyCitiesToSync as $allyCity) {
                $this->emir->syncCityPower($allyCity);
                $this->resources->recalculate($allyCity);
            }
        }

        // What the city costs the attacker; the winner and the defender's losses stay as they are.
        $res = CityAssaultLosses::apply(
            $res,
            $this->bonuses->all($attackerCity, $march->hero_id ? ['hero_id' => $march->hero_id] : []),
            $this->bonuses->all($defenderCity),
            $wallLevel * 0.02,
            $battleCfg,
            $atkHospFree,
        );

        // Auto 8h shield if defender lost > 40% of total combat troop power (fighting + reserve, excluding defender siege).
        $reservePower = 0.0;
        foreach ($defenseLine['reserve'] as $st) {
            $reservePower += (int) $st['count'] * (float) (2 ** ((int) $st['tier'] - 1));
        }
        $reservePowerInt = (int) round($reservePower);
        $defInitPwr = (int) $res['defender']['initial_power'] + $reservePowerInt;
        if ($defInitPwr > 0) {
            $defRemPwr = (int) $res['defender']['remaining_power'] + $reservePowerInt;
            $defLostRatio = 1.0 - ($defRemPwr / $defInitPwr);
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
            $battleCfg,
            GameConfig::mailConfig()['reason_thresholds'] ?? [],
        );
        $reasons = CityAssaultLosses::explain($reasons, $res['attacker'], (int) (GameConfig::mailConfig()['reason_thresholds']['max_reasons'] ?? 3));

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

        app(BattleRecordService::class)->record($report);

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
            'defense_line' => [
                'cap' => $defenseLine['cap'],
                'fighting_total' => $defenseLine['fighting_total'],
                'reserve_total' => $defenseLine['reserve_total'],
            ],
        ]));

        // Item 13: Send battle report mail to each participating ally with battle outcome and their own losses.
        foreach ($allySummaries as $allyData) {
            /** @var City $allyCity */
            $allyCity = $allyData['city'];
            $mailService->sendBattleMail($allyCity, $report, 'defender', array_merge($mailMeta, [
                'opponent' => $attackerCity->name,
                'ally_reinforcement' => [
                    'reinforced_city_id' => $defenderCity->id,
                    'reinforced_city_name' => $defenderCity->name,
                    'initial_total' => $allyData['initial_total'],
                    'remaining_total' => $allyData['remaining_total'],
                    'wounded_total' => $allyData['wounded_total'],
                    'dead_total' => $allyData['dead_total'],
                    'stacks' => $allyData['stacks'],
                ],
            ]));
        }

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
            foreach ($loot['items'] ?? [] as $item) {
                $itemKey = (string) ($item['item_key'] ?? '');
                $quantity = (int) ($item['quantity'] ?? 0);
                if ($itemKey !== '' && $quantity > 0) {
                    $row = InventoryItem::query()->firstOrCreate(
                        ['city_id' => $city->id, 'item_key' => $itemKey],
                        ['quantity' => 0],
                    );
                    $row->quantity += $quantity;
                    $row->save();
                }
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
        $basePerTroop = (float) GameConfig::map()['march']['load_per_troop'];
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

        // Rounded down once on the whole army, so splitting it into small marches never carries more.
        return (int) floor(round($total, 6));
    }

    /**
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     * @return list<array{type: string, tier: int, count: int}>
     */
    public function normalizeTroops(array $troops): array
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

    /** @param list<array<string, mixed>> $troops */
    public function totalTroopCount(array $troops): int
    {
        $sum = 0;
        foreach ($troops as $stack) {
            $sum += max(0, (int) ($stack['count'] ?? 0));
        }

        return $sum;
    }

    /** @param list<array<string, mixed>> $troops */
    public function totalWoundedCount(array $troops): int
    {
        $sum = 0;
        foreach ($troops as $stack) {
            $sum += max(0, (int) ($stack['wounded'] ?? 0));
        }

        return $sum;
    }

    /**
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     * @return array<string, int>
     */
    public function stackCountMap(array $troops): array
    {
        $map = [];
        foreach ($troops as $stack) {
            $cnt = max(0, (int) ($stack['count'] ?? 0));
            if ($cnt <= 0) {
                continue;
            }
            $k = "{$stack['type']}:{$stack['tier']}";
            $map[$k] = ($map[$k] ?? 0) + $cnt;
        }

        return $map;
    }
}
