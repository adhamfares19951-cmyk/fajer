<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\ResourceLedger;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Lazy resources (CLAUDE.md §3.2): values are computed from rate and time, and only written by settle().
 */
class ResourceService
{
    public function __construct(private readonly BonusResolver $bonuses) {}

    /**
     * Live amounts without writing anything.
     *
     * @return array<string, array{amount: float, rate_per_hour: float, capacity: int}>
     */
    public function current(City $city, ?Carbon $now = null): array
    {
        $now ??= now();
        $result = [];
        // The army never eats the Warehouse's protected wheat (owner, night 2).
        $wheatFloor = (float) $this->protectedPerResource($city);

        foreach ($city->resources()->get() as $row) {
            $result[$row->resource] = [
                'amount' => Formulas::accrue(
                    $row->amount,
                    $row->rate_per_hour,
                    $row->capacity,
                    $this->elapsed($row, $now),
                    $row->resource === 'wheat' ? $wheatFloor : 0.0,
                ),
                'rate_per_hour' => $row->rate_per_hour,
                'capacity' => $row->capacity,
            ];
        }

        return $result;
    }

    /**
     * Write the live amounts to the database. Call before any spend, rate change or battle.
     */
    public function settle(City $city, ?Carbon $now = null): void
    {
        $now ??= now();

        DB::transaction(function () use ($city, $now) {
            $rows = CityResource::query()->where('city_id', $city->id)->lockForUpdate()->get();
            $wheatFloor = (float) $this->protectedPerResource($city);

            foreach ($rows as $row) {
                if ($row->settled_at !== null && $now->lte($row->settled_at)) {
                    continue;
                }

                $row->amount = Formulas::accrue(
                    $row->amount,
                    $row->rate_per_hour,
                    $row->capacity,
                    $this->elapsed($row, $now),
                    $row->resource === 'wheat' ? $wheatFloor : 0.0,
                );
                $row->settled_at = $now;
                $row->save();
            }
        });
    }

    /**
     * Settle, then recompute rates and capacity from the city's buildings.
     * Call after any building change.
     */
    public function recalculate(City $city, ?Carbon $now = null): void
    {
        $now ??= now();
        $this->settle($city, $now);

        $buildings = $city->buildings()->get();
        $rates = array_fill_keys(GameConfig::resourceTypes(), 0.0);
        $activeBonuses = $this->bonuses->all($city);

        foreach ($buildings as $building) {
            $resource = GameConfig::producers()[$building->type] ?? null;

            if ($resource !== null) {
                $mult = (float) (GameConfig::building($building->type)['production_multiplier'] ?? 1.0);
                $base = Formulas::productionPerHour(
                    $building->level,
                    GameConfig::productionBase(),
                    GameConfig::productionGrowth(),
                ) * $mult;
                $rates[$resource] += $this->bonuses->applyMultiplier(
                    $base,
                    $activeBonuses["{$resource}_production"] ?? 0.0,
                );
            }
        }

        // Subtract wheat upkeep for living troops (CLAUDE.md §6.3).
        if (isset($rates['wheat'])) {
            $rates['wheat'] -= app(TroopService::class)->upkeepPerHour($city);
        }

        $warehouseLevel = (int) $buildings->firstWhere('type', 'warehouse')?->level;
        $capacity = (int) round($this->bonuses->applyMultiplier(
            GameConfig::capacity($warehouseLevel),
            $activeBonuses['warehouse_capacity'] ?? 0.0,
        ));

        foreach ($rates as $resource => $rate) {
            CityResource::query()
                ->where('city_id', $city->id)
                ->where('resource', $resource)
                ->update(['rate_per_hour' => round($rate, 4), 'capacity' => $capacity]);
        }

        $this->syncHungry($city, $now);
    }

    /** Mark the city hungry when live wheat is 0 and troops consume upkeep. */
    public function syncHungry(City $city, ?Carbon $now = null): void
    {
        $live = $this->current($city, $now);
        $wheat = $live['wheat']['amount'] ?? 0.0;
        $upkeep = app(TroopService::class)->upkeepPerHour($city);
        $hungry = $upkeep > 0 && $wheat <= 0.0;

        if ((bool) $city->hungry !== $hungry) {
            $city->hungry = $hungry;
            $city->save();
        }
    }

    /**
     * Add (positive) or remove (negative) an amount, with a ledger entry.
     * Settles first so the change applies to the live value.
     */
    public function change(City $city, string $resource, float $delta, string $reason, ?object $ref = null): void
    {
        $this->settle($city);

        DB::transaction(function () use ($city, $resource, $delta, $reason, $ref) {
            $row = CityResource::query()
                ->where('city_id', $city->id)
                ->where('resource', $resource)
                ->lockForUpdate()
                ->firstOrFail();

            if ($row->amount + $delta < 0) {
                throw new \DomainException("Not enough {$resource}.");
            }

            $row->amount += $delta;
            $row->save();

            ResourceLedger::create([
                'city_id' => $city->id,
                'resource' => $resource,
                'delta' => $delta,
                'reason' => $reason,
                'ref_type' => $ref ? $ref::class : null,
                'ref_id' => $ref->id ?? null,
            ]);
        });
    }

    /** Effective storage capacity for a city at a given warehouse level (including bonuses). */
    public function capacityForLevel(City $city, int $warehouseLevel): int
    {
        return (int) round($this->bonuses->applyMultiplier(
            GameConfig::capacity($warehouseLevel),
            $this->bonuses->forStat($city, 'warehouse_capacity'),
        ));
    }

    /** Amount of EACH resource protected from PvP looting at a given warehouse level. */
    public function protectedForLevel(City $city, int $warehouseLevel): int
    {
        $baseProtected = GameConfig::warehouseBaseProtected($warehouseLevel);
        $scaled = (int) round($this->bonuses->applyMultiplier(
            $baseProtected,
            $this->bonuses->forStat($city, 'warehouse_capacity'),
        ));

        return max(GameConfig::warehouseMinProtected($warehouseLevel), $scaled);
    }

    /** Amount of EACH resource protected from PvP looting by the Warehouse. */
    public function protectedPerResource(City $city): int
    {
        $warehouseLvl = (int) ($city->buildings()->where('type', 'warehouse')->value('level') ?? 0);

        return $this->protectedForLevel($city, $warehouseLvl);
    }

    /**
     * Current and next-level Warehouse capacity & loot protection summary for the city payload.
     *
     * @return array<string, mixed>
     */
    public function warehouseSummary(City $city): array
    {
        $lvl = (int) ($city->buildings()->where('type', 'warehouse')->value('level') ?? 0);
        $max = (int) (GameConfig::building('warehouse')['max'] ?? 25);
        $nextLvl = $lvl < $max ? $lvl + 1 : null;

        return [
            'level' => $lvl,
            'capacity' => $this->capacityForLevel($city, $lvl),
            'protected_per_resource' => $this->protectedForLevel($city, $lvl),
            'protected_ratio' => round(GameConfig::warehouseProtectionRatio($lvl), 4),
            'next_level' => $nextLvl,
            'next_capacity' => $nextLvl !== null ? $this->capacityForLevel($city, $nextLvl) : null,
            'next_protected_per_resource' => $nextLvl !== null ? $this->protectedForLevel($city, $nextLvl) : null,
            'next_protected_ratio' => $nextLvl !== null ? round(GameConfig::warehouseProtectionRatio($nextLvl), 4) : null,
        ];
    }

    /** Buildings that produce, with their hourly output (including bonuses), for the city screen. */
    public function productionOf(Building $building, ?City $city = null, ?array $bonuses = null): float
    {
        $resource = GameConfig::producers()[$building->type] ?? null;
        if ($resource === null) {
            return 0.0;
        }

        $mult = (float) (GameConfig::building($building->type)['production_multiplier'] ?? 1.0);
        $base = Formulas::productionPerHour($building->level, GameConfig::productionBase(), GameConfig::productionGrowth()) * $mult;

        if ($city === null) {
            return $base;
        }

        $stat = "{$resource}_production";
        $bonus = $bonuses === null
            ? $this->bonuses->forStat($city, $stat)
            : (float) ($bonuses[$stat] ?? 0.0);

        return $this->bonuses->applyMultiplier($base, $bonus);
    }

    private function elapsed(CityResource $row, Carbon $now): float
    {
        return max(0, $row->settled_at->diffInSeconds($now, false));
    }
}
