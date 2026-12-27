<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\CityResource;
use App\Models\March;
use App\Models\TimedAction;
use App\Models\Troop;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Barracks training, wheat upkeep, hungry state, and hospital healing (CLAUDE.md §6).
 */
class TroopService
{
    public const TRAIN_ACTION = 'troop_train';

    public const HEAL_ACTION = 'troop_heal';

    /** `troop_type` of a healing timer that holds several stacks. */
    public const MIXED_TROOPS = 'mixed';

    public function __construct(
        private readonly ResourceService $resources,
        private readonly BonusResolver $bonuses,
    ) {}

    /**
     * Round a whole-batch total up. Per-soldier values are fractions (Batch 21), so binary float
     * noise (e.g. 88.00000000000001) is removed first or a batch would cost one unit too many.
     */
    public static function ceilTotal(float $total): int
    {
        return (int) ceil(round($total, 6));
    }

    /**
     * Displayed power of an army: summed as fractions, rounded down once at the end (10 T1 = 1 point).
     *
     * @param  iterable<array{tier?: int, count?: int}>  $stacks
     */
    public function stacksPower(iterable $stacks): int
    {
        $total = 0.0;
        foreach ($stacks as $stack) {
            $count = (int) ($stack['count'] ?? 0);
            if ($count > 0) {
                $total += $count * (float) GameConfig::troopTier((int) ($stack['tier'] ?? 1))['power'];
            }
        }

        return (int) floor(round($total, 6));
    }

    /** @return array<string, int> resource => amount for $count troops of ($type, $tier) */
    public function trainingCost(string $type, int $tier, int $count): array
    {
        $base = GameConfig::troop($type)['base_cost'];
        $mult = (float) GameConfig::troopTier($tier)['cost_mult'];

        return array_map(
            fn ($unit) => $unit > 0 ? self::ceilTotal($unit * $mult * $count) : 0,
            $base,
        );
    }

    public function trainingSeconds(int $tier, int $count, ?City $city = null): int
    {
        $base = max(1, self::ceilTotal((float) GameConfig::troopTier($tier)['seconds'] * $count));

        if ($city === null) {
            return $base;
        }

        return $this->bonuses->applySpeed($base, $this->bonuses->forStat($city, 'training_speed'));
    }

    /** @return array<string, int> */
    public function healingCost(string $type, int $tier, int $count): array
    {
        $troopDef = GameConfig::troop($type);
        $base = $troopDef['repair_cost_base'] ?? $troopDef['base_cost'];
        $mult = (float) GameConfig::troopTier($tier)['cost_mult'];
        $factor = GameConfig::healCostFactor();

        return array_map(
            fn ($unit) => $unit > 0 ? self::ceilTotal(self::ceilTotal($unit * $mult * $count) * $factor) : 0,
            $base,
        );
    }

    public function healingSeconds(int $tier, int $count, ?City $city = null): int
    {
        $base = max(1, self::ceilTotal($this->trainingSeconds($tier, $count) * GameConfig::healTimeFactor()));

        if ($city === null) {
            return $base;
        }

        return $this->bonuses->applySpeed($base, $this->bonuses->forStat($city, 'healing_speed'));
    }

    public function hospitalCapacity(City $city): int
    {
        $base = GameConfig::hospitalCapacity($this->hospitalLevel($city));

        return (int) round($this->bonuses->applyMultiplier($base, $this->bonuses->forStat($city, 'hospital_capacity')));
    }

    /** Total wheat/hour upkeep for all living troops in the city and garrisoned at allies (machines like siege have upkeep_mult = 0). */
    public function upkeepPerHour(City $city): float
    {
        $total = 0.0;
        foreach ($city->troops()->get() as $troop) {
            $upkeepMult = (float) (GameConfig::troop($troop->type)['upkeep_mult'] ?? 1.0);
            $total += $troop->count * (float) GameConfig::troopTier($troop->tier)['upkeep'] * $upkeepMult;
        }

        foreach ($this->garrisonedMarches($city) as $march) {
            foreach ($march->troops ?? [] as $stack) {
                $count = (int) ($stack['count'] ?? 0);
                if ($count <= 0) {
                    continue;
                }
                $type = (string) ($stack['type'] ?? '');
                $tier = (int) ($stack['tier'] ?? 1);
                if (! in_array($type, GameConfig::troopTypes(), true)) {
                    continue;
                }
                $upkeepMult = (float) (GameConfig::troop($type)['upkeep_mult'] ?? 1.0);
                $total += $count * (float) GameConfig::troopTier($tier)['upkeep'] * $upkeepMult;
            }
        }

        return round($total, 4);
    }

    public function troopPower(City $city): int
    {
        $stacks = [];
        foreach ($city->troops()->get() as $troop) {
            $stacks[] = ['tier' => (int) $troop->tier, 'count' => (int) $troop->count];
        }

        foreach ($this->garrisonedMarches($city) as $march) {
            foreach ($march->troops ?? [] as $stack) {
                $stacks[] = $stack;
            }
        }

        return $this->stacksPower($stacks);
    }

    /** Wounded soldiers currently carried by this city's garrisoned reinforcements at allies. */
    public function garrisonedWoundedCount(City $city): int
    {
        $total = 0;
        foreach ($this->garrisonedMarches($city) as $march) {
            foreach ($march->troops ?? [] as $stack) {
                $total += max(0, (int) ($stack['wounded'] ?? 0));
            }
        }

        return $total;
    }

    /**
     * Actual free hospital beds for $city:
     * hospital capacity - wounded inside the city - wounded carried by its garrisoned reinforcements.
     */
    public function freeHospitalBeds(City $city): int
    {
        $inCityWounded = (int) $city->troops()->sum('wounded');
        $garrisonedWounded = $this->garrisonedWoundedCount($city);

        return max(0, $this->hospitalCapacity($city) - $inCityWounded - $garrisonedWounded);
    }

    /** @return Collection<int, March> */
    private function garrisonedMarches(City $city): Collection
    {
        return March::query()
            ->where('city_id', $city->id)
            ->whereIn('status', [March::STATUS_GARRISONED, March::STATUS_RALLY_WAITING])
            ->get();
    }

    public function barracksLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'barracks')->value('level') ?? 0);
    }

    public function hospitalLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'hospital')->value('level') ?? 0);
    }

    /** @return Collection<int, TimedAction> */
    public function pendingActions(City $city, string $actionType): Collection
    {
        return $city->timedActions()
            ->where('type', $actionType)
            ->where('status', TimedAction::STATUS_PENDING)
            ->orderBy('finishes_at')
            ->get();
    }

    /** Start training $count troops of ($type, $tier) at the barracks. */
    public function train(City $city, string $type, int $tier, int $count): TimedAction
    {
        if (! in_array($type, GameConfig::troopTypes(), true)) {
            throw new GameRuleViolation('unknown_troop', "Unknown troop type [{$type}].");
        }

        if (! isset(GameConfig::troopTiers()[$tier])) {
            throw new GameRuleViolation('unknown_tier', "Unknown troop tier [{$tier}].");
        }

        if ($count < 1) {
            throw new GameRuleViolation('invalid_count', 'Count must be at least 1.');
        }

        $this->finishDue($city);

        return DB::transaction(function () use ($city, $type, $tier, $count) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $this->resources->syncHungry($city);

            if ($city->hungry) {
                throw new GameRuleViolation('city_hungry', 'Wheat is empty. Troops cannot be trained while hungry.');
            }

            $barracksLvl = $this->barracksLevel($city);
            if ($barracksLvl < 1) {
                throw new GameRuleViolation('no_barracks', 'Build the barracks first.');
            }

            $neededLvl = (int) GameConfig::troopTier($tier)['barracks'];
            if ($barracksLvl < $neededLvl) {
                throw new GameRuleViolation('barracks_too_low', "Upgrade barracks to level {$neededLvl} first.");
            }

            // Enforce optional research unlock (e.g. siege_engineering Lv1 for siege engines).
            $requiredResearch = GameConfig::troop($type)['requires_research'] ?? [];
            if (! empty($requiredResearch)) {
                $techLevels = $city->research()->pluck('level', 'tech_key');
                foreach ($requiredResearch as $techKey => $reqLvl) {
                    if ((int) ($techLevels[$techKey] ?? 0) < (int) $reqLvl) {
                        throw new GameRuleViolation(
                            'research_required',
                            "Research [{$techKey}] level {$reqLvl} is required before training {$type}.",
                        );
                    }
                }
            }

            $batchCap = GameConfig::trainingBatchCap($barracksLvl);
            if ($count > $batchCap) {
                throw new GameRuleViolation('batch_too_large', "Max batch size is {$batchCap}.");
            }

            if ($this->pendingActions($city, self::TRAIN_ACTION)->count() >= GameConfig::trainingQueues()) {
                throw new GameRuleViolation('training_busy', 'The barracks is already training troops.');
            }

            $cost = $this->trainingCost($type, $tier, $count);
            $this->pay($city, $cost, 'troop_train');

            $now = now();
            $snapshot = $this->bonuses->snapshot($city, ['training_speed']);
            $seconds = $this->bonuses->applySpeed(
                $this->trainingSeconds($tier, $count),
                $snapshot['training_speed'] ?? 0.0,
            );

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::TRAIN_ACTION,
                'payload' => [
                    'troop_type' => $type,
                    'tier' => $tier,
                    'count' => $count,
                ],
                'bonus_snapshot' => $snapshot,
                'started_at' => $now,
                'finishes_at' => $now->copy()->addSeconds($seconds),
                'status' => TimedAction::STATUS_PENDING,
            ]);
        });
    }

    /** Start healing wounded troops of ($type, $tier) at the hospital. */
    public function heal(City $city, string $type, int $tier, int $count): TimedAction
    {
        if (! in_array($type, GameConfig::troopTypes(), true)) {
            throw new GameRuleViolation('unknown_troop', "Unknown troop type [{$type}].");
        }

        if (! isset(GameConfig::troopTiers()[$tier])) {
            throw new GameRuleViolation('unknown_tier', "Unknown troop tier [{$tier}].");
        }

        if ($count < 1) {
            throw new GameRuleViolation('invalid_count', 'Count must be at least 1.');
        }

        $this->finishDue($city);

        return DB::transaction(function () use ($city, $type, $tier, $count) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            if ($this->hospitalLevel($city) < 1) {
                throw new GameRuleViolation('no_hospital', 'Build the hospital first.');
            }

            if ($this->pendingActions($city, self::HEAL_ACTION)->count() >= GameConfig::healingQueues()) {
                throw new GameRuleViolation('healing_busy', 'The hospital is already healing troops.');
            }

            $row = Troop::query()
                ->where('city_id', $city->id)
                ->where('type', $type)
                ->where('tier', $tier)
                ->lockForUpdate()
                ->first();

            if ($row === null || $row->wounded < $count) {
                throw new GameRuleViolation('not_enough_wounded', 'Not enough wounded troops.');
            }

            $cost = $this->healingCost($type, $tier, $count);
            $this->pay($city, $cost, 'troop_heal');

            // Reserve wounded troops while healing.
            $row->wounded -= $count;
            $row->save();

            $now = now();
            $snapshot = $this->bonuses->snapshot($city, ['healing_speed']);
            $seconds = $this->bonuses->applySpeed(
                $this->healingSeconds($tier, $count),
                $snapshot['healing_speed'] ?? 0.0,
            );

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::HEAL_ACTION,
                'payload' => [
                    'troop_type' => $type,
                    'tier' => $tier,
                    'count' => $count,
                ],
                'bonus_snapshot' => $snapshot,
                'started_at' => $now,
                'finishes_at' => $now->copy()->addSeconds($seconds),
                'status' => TimedAction::STATUS_PENDING,
            ]);
        });
    }

    /**
     * Send every wounded soldier to the hospital in one timer. Same prices and times as healing
     * each stack on its own, added up; siege engines are repaired in the same go.
     */
    public function healAll(City $city): TimedAction
    {
        $this->finishDue($city);

        return DB::transaction(function () use ($city) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            if ($this->hospitalLevel($city) < 1) {
                throw new GameRuleViolation('no_hospital', 'Build the hospital first.');
            }

            if ($this->pendingActions($city, self::HEAL_ACTION)->count() >= GameConfig::healingQueues()) {
                throw new GameRuleViolation('healing_busy', 'The hospital is already healing troops.');
            }

            $rows = Troop::query()
                ->where('city_id', $city->id)
                ->where('wounded', '>', 0)
                ->orderBy('type')
                ->orderBy('tier')
                ->lockForUpdate()
                ->get();

            if ($rows->isEmpty()) {
                throw new GameRuleViolation('not_enough_wounded', 'No wounded troops.');
            }

            $cost = [];
            $baseSeconds = 0;
            $stacks = [];
            foreach ($rows as $row) {
                $count = (int) $row->wounded;
                foreach ($this->healingCost($row->type, (int) $row->tier, $count) as $resource => $amount) {
                    $cost[$resource] = ($cost[$resource] ?? 0) + $amount;
                }
                $baseSeconds += $this->healingSeconds((int) $row->tier, $count);
                $stacks[] = ['troop_type' => $row->type, 'tier' => (int) $row->tier, 'count' => $count];
            }

            $this->pay($city, $cost, 'troop_heal');

            // Reserve wounded troops while healing.
            foreach ($rows as $row) {
                $row->wounded = 0;
                $row->save();
            }

            $now = now();
            $snapshot = $this->bonuses->snapshot($city, ['healing_speed']);
            $seconds = $this->bonuses->applySpeed($baseSeconds, $snapshot['healing_speed'] ?? 0.0);

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::HEAL_ACTION,
                'payload' => count($stacks) === 1 ? $stacks[0] : [
                    'troop_type' => self::MIXED_TROOPS,
                    'tier' => 1,
                    'count' => array_sum(array_column($stacks, 'count')),
                    'stacks' => $stacks,
                ],
                'bonus_snapshot' => $snapshot,
                'started_at' => $now,
                'finishes_at' => $now->copy()->addSeconds($seconds),
                'status' => TimedAction::STATUS_PENDING,
            ]);
        });
    }

    /** Finish every due train/heal action for this city. */
    public function finishDue(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $due = $city->timedActions()
            ->whereIn('type', [self::TRAIN_ACTION, self::HEAL_ACTION])
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '<=', $now)
            ->orderBy('finishes_at')
            ->get();

        foreach ($due as $action) {
            $done += $this->finish($action) ? 1 : 0;
        }

        if ($done > 0) {
            $city->refresh();
            $city->unsetRelation('troops');
        }

        return $done;
    }

    /** For the once-a-minute command: every city with a due train/heal timer. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $cityIds = TimedAction::query()
            ->whereIn('type', [self::TRAIN_ACTION, self::HEAL_ACTION])
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '<=', $now)
            ->distinct()
            ->pluck('city_id');

        $done = 0;
        foreach (City::query()->whereIn('id', $cityIds)->get() as $city) {
            $done += $this->finishDue($city, $now);
        }

        return $done;
    }

    private function finish(TimedAction $action): bool
    {
        return DB::transaction(function () use ($action) {
            $action = TimedAction::query()->lockForUpdate()->find($action->id);

            if ($action === null || $action->status !== TimedAction::STATUS_PENDING) {
                return false;
            }

            $city = City::query()->lockForUpdate()->findOrFail($action->city_id);
            $action->status = TimedAction::STATUS_DONE;
            $action->save();

            // "Heal all" carries a list of stacks; every other timer is a single stack.
            foreach ($action->payload['stacks'] ?? [$action->payload] as $stack) {
                $type = (string) ($stack['troop_type'] ?? '');
                $count = (int) ($stack['count'] ?? 0);
                if ($count <= 0 || $type === '') {
                    continue;
                }

                $troop = Troop::query()->firstOrCreate(
                    ['city_id' => $city->id, 'type' => $type, 'tier' => (int) ($stack['tier'] ?? 1)],
                    ['count' => 0, 'wounded' => 0],
                );
                $troop->count += $count;
                $troop->save();
            }

            // Recompute city power (buildings + troops + research + heroes) and wheat upkeep.
            $city->power = app(BuildingService::class)->powerOf($city)
                + $this->troopPower($city)
                + app(ResearchService::class)->researchPower($city)
                + app(HeroService::class)->heroPower($city);
            $city->save();

            $lastSettled = CityResource::query()->where('city_id', $city->id)->max('settled_at');
            $moment = $lastSettled !== null ? $action->finishes_at->copy()->max(Carbon::parse($lastSettled)) : $action->finishes_at->copy();
            $this->resources->recalculate($city, $moment);

            return true;
        });
    }

    /** @param array<string, int> $cost */
    private function pay(City $city, array $cost, string $reason): void
    {
        $live = $this->resources->current($city);

        foreach ($cost as $resource => $amount) {
            if ($amount > 0 && ($live[$resource]['amount'] ?? 0) < $amount) {
                throw new GameRuleViolation('not_enough_resources', "Not enough {$resource}.");
            }
        }

        foreach ($cost as $resource => $amount) {
            if ($amount > 0) {
                $this->resources->change($city, $resource, -$amount, $reason);
            }
        }
    }
}
