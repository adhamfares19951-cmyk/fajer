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

    public const UPGRADE_ACTION = 'troop_upgrade';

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

    public function trainingSeconds(int $tier, int $count, ?City $city = null, ?string $type = null): int
    {
        $base = max(1, self::ceilTotal((float) GameConfig::troopTier($tier)['seconds'] * $count));

        if ($city === null) {
            return $base;
        }

        $context = $type !== null ? ['troop_type' => $type] : [];

        return $this->bonuses->applySpeed($base, $this->bonuses->forStat($city, 'training_speed', $context));
    }

    /**
     * Upgrade cost for promoting $count existing soldiers from $fromTier to $toTier:
     * strictly the resource difference between the higher tier and lower tier.
     *
     * @return array<string, int>
     */
    public function upgradeCost(string $type, int $fromTier, int $toTier, int $count): array
    {
        $toCost = $this->trainingCost($type, $toTier, $count);
        $fromCost = $this->trainingCost($type, $fromTier, $count);
        $diff = [];

        foreach ($toCost as $resource => $amount) {
            $diff[(string) $resource] = max(0, (int) $amount - (int) ($fromCost[$resource] ?? 0));
        }

        return $diff;
    }

    /**
     * Duration (in seconds) for upgrading $count soldiers from $fromTier to $toTier:
     * (seconds(to) - seconds(from)) * upgrade_time_factor, reduced by training_speed (including camp bonus).
     */
    public function upgradeSeconds(int $fromTier, int $toTier, int $count, ?City $city = null, ?string $type = null): int
    {
        $fromPerUnit = (float) GameConfig::troopTier($fromTier)['seconds'];
        $toPerUnit = (float) GameConfig::troopTier($toTier)['seconds'];
        $rawDiff = max(0.0, ($toPerUnit - $fromPerUnit) * $count);
        $base = max(1, self::ceilTotal($rawDiff * GameConfig::troopUpgradeTimeFactor()));

        if ($city === null) {
            return $base;
        }

        $context = $type !== null ? ['troop_type' => $type] : [];

        return $this->bonuses->applySpeed($base, $this->bonuses->forStat($city, 'training_speed', $context));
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

    /**
     * Displayed power of every healthy soldier the city owns, wherever they are: at home, on the road,
     * garrisoned, waiting in a rally, or being promoted in a camp (at their old tier until it ends).
     * So sending an army never lowers the number, and nobody can read from it that a city is empty.
     */
    public function troopPower(City $city): int
    {
        return $this->stacksPower($this->stacks($city));
    }

    /**
     * Displayed troop power (night 2, stage 5): the tier ladder in config/game/power.php,
     * floored once after the whole army is summed. troopPower() above stays the difficulty
     * estimate and is never changed.
     */
    public function displayedTroopPower(City $city): int
    {
        $tiers = (array) (GameConfig::powerConfig()['troop_tier_power'] ?? []);
        $total = 0.0;
        foreach ($this->stacks($city) as $stack) {
            $tier = (int) ($stack['tier'] ?? 1);
            $per = (float) ($tiers[$tier] ?? $tiers[1] ?? 0.0);
            $total += $per * (int) ($stack['count'] ?? 0);
        }

        return (int) floor($total);
    }

    /**
     * Every stack that counts: at home, on a march, or mid-upgrade.
     *
     * @return list<array{tier: int, count: int}>
     */
    private function stacks(City $city): array
    {
        $stacks = [];
        foreach ($city->troops()->get() as $troop) {
            $stacks[] = ['tier' => (int) $troop->tier, 'count' => (int) $troop->count];
        }

        $marches = March::query()
            ->where('city_id', $city->id)
            ->whereIn('status', March::ACTIVE_STATUSES)
            ->get();
        foreach ($marches as $march) {
            foreach ($march->troops ?? [] as $stack) {
                $stacks[] = $stack;
            }
        }

        foreach ($this->pendingActions($city, self::UPGRADE_ACTION) as $action) {
            $stacks[] = [
                'tier' => (int) ($action->payload['from_tier'] ?? 1),
                'count' => (int) ($action->payload['count'] ?? 0),
            ];
        }

        return $stacks;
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

    /** Level of the dedicated training camp for $type (infantry_camp, archery_camp, cavalry_camp, siege_workshop). */
    public function campLevel(City $city, string $type): int
    {
        $campType = GameConfig::campTypeForTroop($type);

        return (int) ($city->buildings()->where('type', $campType)->value('level') ?? 0);
    }

    /** @return array<string, int> troop_type => camp_level */
    public function campLevels(City $city): array
    {
        $byBuilding = $city->buildings()
            ->whereIn('type', GameConfig::campTypes())
            ->pluck('level', 'type');

        $out = [];
        foreach (GameConfig::troopTypes() as $type) {
            $campType = GameConfig::campTypeForTroop($type);
            $out[$type] = (int) ($byBuilding[$campType] ?? 0);
        }

        return $out;
    }

    /** Backwards-compatible highest camp level across all 4 camps. */
    public function barracksLevel(City $city): int
    {
        return (int) ($city->buildings()->whereIn('type', GameConfig::campTypes())->max('level') ?? 0);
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

    /** Pending training OR promotion actions across all 4 camps. */
    private function isCampBusy(City $city, string $type): bool
    {
        return $city->timedActions()
            ->whereIn('type', [self::TRAIN_ACTION, self::UPGRADE_ACTION])
            ->where('status', TimedAction::STATUS_PENDING)
            ->get()
            ->contains(fn (TimedAction $a) => ($a->payload['troop_type'] ?? null) === $type);
    }

    /** Start training $count troops of ($type, $tier) at that troop type's dedicated camp. */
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

            $campLvl = $this->campLevel($city, $type);
            if ($campLvl < 1) {
                throw new GameRuleViolation('no_barracks', 'Build the training camp first.');
            }

            $neededLvl = GameConfig::troopTierCampLevel($tier);
            if ($campLvl < $neededLvl) {
                throw new GameRuleViolation('barracks_too_low', "Upgrade camp to level {$neededLvl} first.");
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

            $batchCap = GameConfig::trainingBatchCap($campLvl);
            if ($count > $batchCap) {
                throw new GameRuleViolation('batch_too_large', "Max batch size is {$batchCap}.");
            }

            if ($this->isCampBusy($city, $type)) {
                throw new GameRuleViolation('training_busy', 'This camp is already busy.');
            }

            $cost = $this->trainingCost($type, $tier, $count);
            $this->pay($city, $cost, 'troop_train');

            $now = now();
            $snapshot = $this->bonuses->snapshot($city, ['training_speed'], ['troop_type' => $type]);
            $seconds = $this->bonuses->applySpeed(
                $this->trainingSeconds($tier, $count),
                $snapshot['training_speed'] ?? 0.0,
            );

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::TRAIN_ACTION,
                'payload' => [
                    'troop_type' => $type,
                    'camp_type' => GameConfig::campTypeForTroop($type),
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
     * Promote $count existing living troops inside $city from $fromTier to a higher unlocked $toTier.
     * Costs only the price difference and takes less time than training fresh troops.
     */
    public function upgrade(City $city, string $type, int $fromTier, int $toTier, int $count): TimedAction
    {
        if (! in_array($type, GameConfig::troopTypes(), true)) {
            throw new GameRuleViolation('unknown_troop', "Unknown troop type [{$type}].");
        }

        if (! isset(GameConfig::troopTiers()[$fromTier]) || ! isset(GameConfig::troopTiers()[$toTier])) {
            throw new GameRuleViolation('unknown_tier', 'Unknown troop tier.');
        }

        if ($toTier <= $fromTier) {
            throw new GameRuleViolation('invalid_upgrade_tier', 'Target tier must be higher than current tier.');
        }

        if ($count < 1) {
            throw new GameRuleViolation('invalid_count', 'Count must be at least 1.');
        }

        $this->finishDue($city);

        return DB::transaction(function () use ($city, $type, $fromTier, $toTier, $count) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $this->resources->syncHungry($city);

            if ($city->hungry) {
                throw new GameRuleViolation('city_hungry', 'Wheat is empty. Troops cannot be upgraded while hungry.');
            }

            $campLvl = $this->campLevel($city, $type);
            if ($campLvl < 1) {
                throw new GameRuleViolation('no_barracks', 'Build the training camp first.');
            }

            $neededLvl = GameConfig::troopTierCampLevel($toTier);
            if ($campLvl < $neededLvl) {
                throw new GameRuleViolation('barracks_too_low', "Upgrade camp to level {$neededLvl} first.");
            }

            $requiredResearch = GameConfig::troop($type)['requires_research'] ?? [];
            if (! empty($requiredResearch)) {
                $techLevels = $city->research()->pluck('level', 'tech_key');
                foreach ($requiredResearch as $techKey => $reqLvl) {
                    if ((int) ($techLevels[$techKey] ?? 0) < (int) $reqLvl) {
                        throw new GameRuleViolation(
                            'research_required',
                            "Research [{$techKey}] level {$reqLvl} is required before upgrading {$type}.",
                        );
                    }
                }
            }

            $batchCap = GameConfig::trainingBatchCap($campLvl);
            if ($count > $batchCap) {
                throw new GameRuleViolation('batch_too_large', "Max batch size is {$batchCap}.");
            }

            if ($this->isCampBusy($city, $type)) {
                throw new GameRuleViolation('training_busy', 'This camp is already busy.');
            }

            $row = Troop::query()
                ->where('city_id', $city->id)
                ->where('type', $type)
                ->where('tier', $fromTier)
                ->lockForUpdate()
                ->first();

            if ($row === null || (int) $row->count < $count) {
                throw new GameRuleViolation('not_enough_troops', 'Not enough troops of that tier in the city.');
            }

            $cost = $this->upgradeCost($type, $fromTier, $toTier, $count);
            $this->pay($city, $cost, 'troop_upgrade');

            // Reserve soldiers immediately so they cannot be dispatched on a march while upgrading.
            $row->count -= $count;
            $row->save();

            $now = now();
            $snapshot = $this->bonuses->snapshot($city, ['training_speed'], ['troop_type' => $type]);
            $seconds = $this->bonuses->applySpeed(
                $this->upgradeSeconds($fromTier, $toTier, $count),
                $snapshot['training_speed'] ?? 0.0,
            );

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::UPGRADE_ACTION,
                'payload' => [
                    'troop_type' => $type,
                    'camp_type' => GameConfig::campTypeForTroop($type),
                    'from_tier' => $fromTier,
                    'to_tier' => $toTier,
                    'tier' => $toTier,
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
     * Night 3 / stage 5: cancel a running troop upgrade. The cost comes back in full and the
     * soldiers return at the tier they were upgrading from. A speedup already spent is not refunded.
     */
    public function cancelUpgrade(City $city, TimedAction $action): array
    {
        abort_if((int) $action->city_id !== (int) $city->id, 404);

        $this->finishDue($city);

        $result = DB::transaction(function () use ($city, $action) {
            $action = TimedAction::query()->lockForUpdate()->findOrFail($action->id);

            if ($action->type !== self::UPGRADE_ACTION || $action->status !== TimedAction::STATUS_PENDING) {
                throw new GameRuleViolation('action_done', 'This upgrade has already finished.');
            }

            if ($action->finishes_at->lte(now())) {
                throw new GameRuleViolation('action_done', 'This upgrade has already finished.');
            }

            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $payload = $action->payload ?? [];
            $type = (string) ($payload['troop_type'] ?? '');
            $fromTier = (int) ($payload['from_tier'] ?? 1);
            $toTier = (int) ($payload['to_tier'] ?? 2);
            $count = (int) ($payload['count'] ?? 0);

            $action->status = TimedAction::STATUS_CANCELLED;
            $action->save();

            $refunded = [];
            if ($type !== '' && $count > 0) {
                foreach ($this->upgradeCost($type, $fromTier, $toTier, $count) as $resource => $amount) {
                    $amt = (int) $amount;
                    if ($amt > 0) {
                        $this->resources->change($city, (string) $resource, $amt, 'troop_upgrade_cancel', $action);
                        $refunded[(string) $resource] = $amt;
                    }
                }

                $row = Troop::query()
                    ->where('city_id', $city->id)
                    ->where('type', $type)
                    ->where('tier', $fromTier)
                    ->lockForUpdate()
                    ->first();

                if ($row === null) {
                    $row = Troop::create(['city_id' => $city->id, 'type' => $type, 'tier' => $fromTier, 'count' => 0, 'wounded' => 0]);
                }

                // The soldiers never left the city: they come back at their old tier.
                $row->count = (int) $row->count + $count;
                $row->save();
            }

            return [
                'refunded' => $refunded,
                'troops_back' => ['type' => $type, 'tier' => $fromTier, 'count' => $count],
            ];
        });

        // Starting the upgrade paid quest and race points (TroopController::upgrade), so cancelling
        // takes the same back from the day it started, or start/cancel would farm points for free.
        app(EventService::class)->revertProgress($city, 'train_troops', 1, 60, $action->started_at);

        return $result;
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

    /** Finish every due train/upgrade/heal action for this city. */
    public function finishDue(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $due = $city->timedActions()
            ->whereIn('type', [self::TRAIN_ACTION, self::UPGRADE_ACTION, self::HEAL_ACTION])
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

    /** For the once-a-minute command: every city with a due train/upgrade/heal timer. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $cityIds = TimedAction::query()
            ->whereIn('type', [self::TRAIN_ACTION, self::UPGRADE_ACTION, self::HEAL_ACTION])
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

            // Recompute city power (buildings + troops + research + heroes + emir) and wheat upkeep.
            app(CityPowerService::class)->sync($city);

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
