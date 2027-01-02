<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\ResourceLedger;
use App\Models\TimedAction;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Building and upgrading with timers (CLAUDE.md §5.2, milestone 2).
 *
 * Flow: the player pays up front, a `building_upgrade` timed action starts, and the level
 * goes up when the timer ends. Timers are finished lazily on every city request and by
 * the `game:finish-actions` command once a minute, so nothing depends on a queue worker.
 */
class BuildingService
{
    public const ACTION_TYPE = 'building_upgrade';

    public const DEMOLISH_ACTION = 'building_demolish';

    public function __construct(
        private readonly ResourceService $resources,
        private readonly BonusResolver $bonuses,
    ) {}

    /** @return array<string, int> resource => amount to reach $level */
    public function costFor(string $type, int $level): array
    {
        $growth = GameConfig::costGrowth();
        $after = GameConfig::costGrowthAfterLevel();
        $out = [];

        foreach (GameConfig::building($type)['base_cost'] as $resource => $base) {
            $out[$resource] = $base > 0
                ? Formulas::cost(
                    $base,
                    $level,
                    $growth,
                    $after,
                    GameConfig::costGrowthHigh($type, (string) $resource),
                )
                : 0;
        }

        if ($level >= GameConfig::ironCostFromLevel() && ($out['wood'] ?? 0) > 0) {
            $out['iron'] = (int) round($out['wood'] * GameConfig::ironCostWoodRatio());
        }

        return $out;
    }

    public function secondsFor(string $type, int $level, ?City $city = null, ?array $bonuses = null): int
    {
        $base = Formulas::time(
            GameConfig::building($type)['base_time'],
            $level,
            GameConfig::timeGrowth(),
            GameConfig::timeGrowthAfterLevel(),
            GameConfig::timeGrowthHigh(),
        );

        if ($city === null) {
            return $base;
        }

        // A caller that already resolved the city's bonuses passes them in, so one screen does not
        // resolve them again for every building and every catalog entry.
        $speed = $bonuses === null
            ? $this->bonuses->forStat($city, 'construction_speed')
            : (float) ($bonuses['construction_speed'] ?? 0.0);

        return $this->bonuses->applySpeed($base, $speed);
    }

    /**
     * What the next level costs and gives, or null at max level.
     *
     * @return array{level: int, cost: array<string, int>, seconds: int, power_gain: int, requires_palace: int|null}|null
     */
    public function nextLevel(Building $building, ?City $city = null, ?array $bonuses = null): ?array
    {
        $definition = GameConfig::building($building->type);
        $next = $building->level + 1;

        if ($next > $definition['max']) {
            return null;
        }

        $currentPower = GameConfig::buildingPower($building->type, (int) $building->level);

        return [
            'level' => $next,
            'cost' => $this->costFor($building->type, $next),
            'base_seconds' => $this->secondsFor($building->type, $next),
            'seconds' => $this->secondsFor($building->type, $next, $city, $bonuses),
            'power_gain' => GameConfig::buildingPower($building->type, $next) - $currentPower,
            'requires_palace' => $this->palaceNeededFor($building->type, $next),
            'requires_buildings' => $this->requiredBuildingsFor($building->type, $next),
        ];
    }

    /** @return Collection<int, TimedAction> */
    public function pendingActions(City $city): Collection
    {
        return $city->timedActions()
            ->whereIn('type', [self::ACTION_TYPE, self::DEMOLISH_ACTION])
            ->where('status', TimedAction::STATUS_PENDING)
            ->orderBy('finishes_at')
            ->get();
    }

    /** Base or speed-adjusted duration (in seconds) to demolish one level of $type at $level. */
    public function demolishSecondsFor(string $type, int $level, ?City $city = null, ?array $bonuses = null): int
    {
        $cfg = GameConfig::demolishConfig();
        $factor = (float) ($cfg['time_factor'] ?? 0.50);
        $cap = (int) ($cfg['max_seconds'] ?? 1800);
        $base = min($cap, max(1, (int) ceil($this->secondsFor($type, max(1, $level)) * $factor)));

        if ($city === null) {
            return $base;
        }

        $speed = $bonuses === null
            ? $this->bonuses->forStat($city, 'construction_speed')
            : (float) ($bonuses['construction_speed'] ?? 0.0);

        return min($cap, $this->bonuses->applySpeed($base, $speed));
    }

    /**
     * Refund for demolishing one level of $type at $level.
     * Resource buildings (plots 1-8) refund 0%; non-resource buildings refund 10% of that level's cost.
     *
     * @return array<string, int>
     */
    public function demolishRefundFor(string $type, int $level): array
    {
        $cfg = GameConfig::demolishConfig();
        $isResource = in_array($type, GameConfig::plotTypes(), true);
        $ratio = (float) ($isResource ? ($cfg['refund_ratio_resource'] ?? 0.0) : ($cfg['refund_ratio_other'] ?? 0.10));
        if ($ratio <= 0.0) {
            return [];
        }

        $out = [];
        foreach ($this->costFor($type, max(1, $level)) as $res => $amt) {
            $refund = (int) floor($amt * $ratio);
            if ($refund > 0) {
                $out[(string) $res] = $refund;
            }
        }

        return $out;
    }

    /** Returns null if $building can be demolished right now, or the violation code explaining why not. */
    public function demolishBlockReason(City $city, Building $building): ?string
    {
        if ((int) $building->level < 1) {
            return 'not_built';
        }

        if (in_array($building->type, GameConfig::demolishProtectedTypes(), true)) {
            return 'protected_building';
        }

        $campTypes = GameConfig::campTypes();
        if (in_array($building->type, $campTypes, true) && (int) $building->level <= 1) {
            $hasAnotherCamp = $city->buildings()
                ->whereIn('type', $campTypes)
                ->where('id', '!=', $building->id)
                ->where('level', '>=', 1)
                ->exists();
            if (! $hasAnotherCamp) {
                return 'protected_building';
            }
        }

        $pending = $this->pendingActions($city);
        if ($pending->contains(fn ($a) => (int) ($a->payload['building_id'] ?? 0) === (int) $building->id)) {
            return 'already_upgrading';
        }

        // Prevent demolishing any building with an active work queue (or wounded soldiers in hospital).
        $troopType = GameConfig::troopTypeForCamp($building->type);
        if ($troopType !== null) {
            $campBusy = $city->timedActions()
                ->whereIn('type', [TroopService::TRAIN_ACTION, TroopService::UPGRADE_ACTION])
                ->where('status', TimedAction::STATUS_PENDING)
                ->get()
                ->contains(fn (TimedAction $a) => ($a->payload['troop_type'] ?? null) === $troopType);
            if ($campBusy) {
                return 'building_busy';
            }
        } elseif ($building->type === 'hospital') {
            $healBusy = $city->timedActions()
                ->where('type', TroopService::HEAL_ACTION)
                ->where('status', TimedAction::STATUS_PENDING)
                ->exists();
            if ($healBusy || (int) $city->troops()->sum('wounded') > 0) {
                return 'building_busy';
            }
        } elseif ($building->type === 'house_of_wisdom') {
            if ($city->timedActions()->where('type', ResearchService::ACTION_TYPE)->where('status', TimedAction::STATUS_PENDING)->exists()) {
                return 'building_busy';
            }
        } elseif ($building->type === 'forge') {
            if ($city->timedActions()->where('type', ForgeService::ACTION_TYPE)->where('status', TimedAction::STATUS_PENDING)->exists()) {
                return 'building_busy';
            }
        }

        // Prevent dropping the last qualifying camp below the current or upgrading palace prerequisite.
        if (in_array($building->type, $campTypes, true)) {
            $pendingPalaceTo = (int) ($pending
                ->where('type', self::ACTION_TYPE)
                ->first(fn (TimedAction $a) => ($a->payload['building_type'] ?? null) === 'palace')
                ?->payload['to_level'] ?? 0);
            $effectivePalace = max((int) $city->palace_level, $pendingPalaceTo);
            $reqs = GameConfig::palaceRequiredBuildings($effectivePalace);
            if (isset($reqs['any_camp'])) {
                $needed = (int) $reqs['any_camp'];
                $otherMax = (int) ($city->buildings()
                    ->whereIn('type', $campTypes)
                    ->where('id', '!=', $building->id)
                    ->max('level') ?? 0);
                if ($otherMax < $needed && ((int) $building->level - 1) < $needed) {
                    return 'required_by_palace';
                }
            }
        }

        return null;
    }

    /**
     * Server-authoritative demolish summary for CityResource.
     *
     * @return array{can_demolish: bool, reason: string|null, to_level: int, seconds: int, refund: array<string, int>}
     */
    public function demolishInfo(Building $building, City $city, ?array $bonuses = null): array
    {
        $reason = $this->demolishBlockReason($city, $building);
        $level = max(1, (int) $building->level);

        return [
            'can_demolish' => $reason === null,
            'reason' => $reason,
            'to_level' => max(0, (int) $building->level - 1),
            'seconds' => $this->demolishSecondsFor($building->type, $level, $city, $bonuses),
            'refund' => $this->demolishRefundFor($building->type, $level),
        ];
    }

    /** Start demolishing one level of $building (removes building if level reaches 0). */
    public function demolish(City $city, Building $building): TimedAction
    {
        abort_if((int) $building->city_id !== (int) $city->id, 404);
        $this->finishDue($city);
        app(TroopService::class)->finishDue($city);
        app(ResearchService::class)->finishDue($city);
        app(ForgeService::class)->finishDue($city);

        return DB::transaction(function () use ($city, $building) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $building = Building::query()->lockForUpdate()->findOrFail($building->id);

            $reason = $this->demolishBlockReason($city, $building);
            if ($reason !== null) {
                throw new GameRuleViolation($reason, "Cannot demolish [{$building->type}]: {$reason}.");
            }

            $this->assertBuilderFree($city, $building);

            $fromLevel = (int) $building->level;
            $toLevel = max(0, $fromLevel - 1);
            $refund = $this->demolishRefundFor($building->type, $fromLevel);

            $now = now();
            $snapshot = $this->bonuses->snapshot($city, ['construction_speed']);
            $baseSeconds = $this->demolishSecondsFor($building->type, $fromLevel);
            $cap = (int) (GameConfig::demolishConfig()['max_seconds'] ?? 1800);
            $seconds = min($cap, $this->bonuses->applySpeed($baseSeconds, $snapshot['construction_speed'] ?? 0.0));

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::DEMOLISH_ACTION,
                'payload' => [
                    'building_id' => $building->id,
                    'building_type' => $building->type,
                    'from_level' => $fromLevel,
                    'to_level' => $toLevel,
                    'refund' => $refund,
                ],
                'bonus_snapshot' => $snapshot,
                'started_at' => $now,
                'finishes_at' => $now->copy()->addSeconds($seconds),
                'status' => TimedAction::STATUS_PENDING,
            ]);
        });
    }

    /** Start upgrading an existing building to the next level. */
    public function upgrade(City $city, Building $building): TimedAction
    {
        abort_if((int) $building->city_id !== (int) $city->id, 404);
        $this->finishDue($city);

        return DB::transaction(function () use ($city, $building) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $building->refresh();

            $next = $this->nextLevel($building)
                ?? throw new GameRuleViolation('max_level', 'This building is at its highest level.');

            $this->assertBuilderFree($city, $building);

            if ($next['requires_palace'] !== null && $city->palace_level < $next['requires_palace']) {
                throw new GameRuleViolation('palace_too_low', "Upgrade the palace to level {$next['requires_palace']} first.");
            }

            foreach ($next['requires_buildings'] as $reqType => $reqLevel) {
                $haveLevel = $reqType === 'any_camp'
                    ? (int) ($city->buildings()->whereIn('type', GameConfig::campTypes())->max('level') ?? 0)
                    : (int) ($city->buildings()->where('type', $reqType)->max('level') ?? 0);
                if ($haveLevel < $reqLevel) {
                    throw new GameRuleViolation(
                        'missing_prerequisite_building',
                        "Upgrade {$reqType} to level {$reqLevel} first.",
                    );
                }
            }

            $this->pay($city, $next['cost'], $building);

            $action = $this->startTimer($city, $building, $next['level'], $this->secondsFor($building->type, $next['level']), $next['cost']);
            app(EventService::class)->recordProgress($city, 'upgrade_building', 1, 60);

            return $action;
        });
    }

    /** Start a new building: inside the wall ($plot null) or on a resource plot. */
    public function build(City $city, string $type, ?int $plot): TimedAction
    {
        if (! in_array($type, GameConfig::buildingTypes(), true)) {
            throw new GameRuleViolation('unknown_type', "Unknown building [{$type}].");
        }

        $this->finishDue($city);

        return DB::transaction(function () use ($city, $type, $plot) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $definition = GameConfig::building($type);

            if ($city->palace_level < $definition['unlock']) {
                throw new GameRuleViolation('locked', "Needs palace level {$definition['unlock']}.");
            }

            $plotValue = $this->checkPlace($city, $type, $plot);
            $this->assertBuilderFree($city);

            $cost = $this->costFor($type, 1);
            $building = Building::create(['city_id' => $city->id, 'type' => $type, 'plot' => $plotValue, 'level' => 0]);
            $this->pay($city, $cost, $building);

            $action = $this->startTimer($city, $building, 1, $this->secondsFor($type, 1), $cost);
            app(EventService::class)->recordProgress($city, 'upgrade_building', 1, 60);

            return $action;
        });
    }

    /**
     * Finish a timer early: `free` when little time is left, or `gold`.
     * Gold only buys time: the level reached is exactly the one paid for.
     */
    public function speedup(City $city, TimedAction $action, string $mode): void
    {
        abort_if((int) $action->city_id !== (int) $city->id, 404);

        DB::transaction(function () use ($city, $action, $mode) {
            $action = TimedAction::query()->lockForUpdate()->findOrFail($action->id);

            if ($action->status !== TimedAction::STATUS_PENDING) {
                throw new GameRuleViolation('action_done', 'This timer has already finished.');
            }

            $now = now();
            $left = max(0, $now->diffInSeconds($action->finishes_at, false));

            if ($mode === 'free') {
                if ($left > GameConfig::freeFinishSeconds()) {
                    throw new GameRuleViolation('not_free_yet', 'Free finish opens in the last minutes.');
                }
            } elseif ($mode === 'beginner_free') {
                app(TutorialService::class)->consumeBeginnerSpeedup($city, (int) ceil($left), $now);
            } else {
                $price = $this->speedupPrice((int) ceil($left));
                if ($price > 0) {
                    app(GoldService::class)->debit(
                        $city->user_id,
                        $price,
                        'speedup_building',
                        "speedup_action:{$action->id}",
                        $action,
                    );
                }
            }

            $action->finishes_at = $now;
            $action->save();
        });

        $this->finishDue($city);
        app(TroopService::class)->finishDue($city);
        app(ResearchService::class)->finishDue($city);
        app(ForgeService::class)->finishDue($city);
    }

    /** Gold to finish a timer that has $seconds left. */
    public function speedupPrice(int $seconds): int
    {
        if ($seconds <= GameConfig::freeFinishSeconds()) {
            return 0;
        }

        return (int) ceil($seconds / 60) * GameConfig::speedupGoldPerMinute();
    }

    /** Finish every timer of this city whose time has come. Returns how many finished. */
    public function finishDue(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $due = $city->timedActions()
            ->whereIn('type', [self::ACTION_TYPE, self::DEMOLISH_ACTION])
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '<=', $now)
            ->orderBy('finishes_at')
            ->get();

        foreach ($due as $action) {
            $done += $this->finish($action) ? 1 : 0;
        }

        if ($done > 0) {
            $city->refresh();
            $city->unsetRelation('buildings');
        }

        return $done;
    }

    /** For the once-a-minute command: every city with a due timer. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $cityIds = TimedAction::query()
            ->whereIn('type', [self::ACTION_TYPE, self::DEMOLISH_ACTION])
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
                return false; // another request finished it first
            }

            $city = City::query()->lockForUpdate()->findOrFail($action->city_id);
            $building = Building::query()->find($action->payload['building_id'] ?? 0);

            $action->status = TimedAction::STATUS_DONE;
            $action->save();

            if ($building === null) {
                return true;
            }

            if ($action->type === self::DEMOLISH_ACTION) {
                $toLevel = max(0, (int) ($action->payload['to_level'] ?? ((int) $building->level - 1)));
                if ($toLevel <= 0) {
                    $building->delete();
                } else {
                    $building->level = $toLevel;
                    $building->save();
                }

                foreach ($action->payload['refund'] ?? [] as $resource => $amount) {
                    $amt = (int) $amount;
                    if ($amt > 0) {
                        $this->resources->change($city, (string) $resource, $amt, 'building_demolish', $action);
                    }
                }

                app(CityPowerService::class)->sync($city);
                $this->resources->recalculate($city, $this->settleMoment($city, $action->finishes_at));

                return true;
            }

            $building->level = max($building->level, (int) $action->payload['to_level']);
            $building->save();

            if ($building->type === 'palace') {
                $city->palace_level = $building->level;
                $dropAt = (int) (GameConfig::map()['newbie_shield']['drop_palace_level'] ?? 6);
                if ($city->newbie_shield && $city->palace_level >= $dropAt) {
                    $city->shield_until = null;
                    $city->newbie_shield = false;
                }
            }

            app(CityPowerService::class)->sync($city);

            // New production starts when the timer ended, not when someone looked.
            $this->resources->recalculate($city, $this->settleMoment($city, $action->finishes_at));

            return true;
        });
    }

    public function powerOf(City $city): int
    {
        return (int) $city->buildings()->where('level', '>', 0)->get()->sum(
            fn (Building $b) => GameConfig::buildingPower($b->type, (int) $b->level),
        );
    }

    /**
     * Cancel a pending building upgrade and refund the exact cost that was actually paid
     * (never the current config cost if prices changed mid-upgrade).
     *
     * Settles due timers first, uses the exact same lock order as finish() (TimedAction -> City)
     * to prevent deadlocks, falls back to resource_ledger / legacy ×1.35 cost for pre-22a timers
     * without paid_cost, and reverts the event points awarded on start.
     *
     * @return array<string, int> refunded resources
     */
    public function cancel(City $city, TimedAction $action): array
    {
        abort_if((int) $action->city_id !== (int) $city->id, 404);

        // Settle any due building timers first so an already-finished upgrade cannot be cancelled.
        $this->finishDue($city);

        $startedAt = null;

        $refunded = DB::transaction(function () use ($city, $action, &$startedAt) {
            // Lock order MUST match finish(): TimedAction first, then City.
            $action = TimedAction::query()->lockForUpdate()->findOrFail($action->id);

            if (! in_array($action->type, [self::ACTION_TYPE, self::DEMOLISH_ACTION], true) || $action->status !== TimedAction::STATUS_PENDING) {
                throw new GameRuleViolation('action_done', 'This timer has already finished.');
            }

            if ($action->finishes_at->lte(now())) {
                throw new GameRuleViolation('action_done', 'This timer has already finished.');
            }

            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $action->status = TimedAction::STATUS_CANCELLED;
            $action->save();

            if ($action->type === self::DEMOLISH_ACTION) {
                return [];
            }

            $startedAt = $action->started_at;
            $buildingId = (int) ($action->payload['building_id'] ?? 0);
            $buildingType = (string) ($action->payload['building_type'] ?? '');
            $toLevel = (int) ($action->payload['to_level'] ?? 1);

            $paid = $this->resolvePaidCostForCancel($city, $action, $buildingId, $buildingType, $toLevel);

            $building = $buildingId > 0 ? Building::query()->find($buildingId) : null;
            if ($building !== null && (int) $building->level === 0) {
                $building->delete();
            }

            $refunded = [];
            foreach ($paid as $resource => $amount) {
                $amt = (int) $amount;
                if ($amt > 0) {
                    $this->resources->change($city, (string) $resource, $amt, 'building_upgrade_cancel', $action);
                    $refunded[(string) $resource] = $amt;
                }
            }

            return $refunded;
        });

        // Revert event progress awarded when this upgrade started (prevents start/cancel point farming).
        if ($startedAt !== null) {
            app(EventService::class)->revertProgress($city, 'upgrade_building', 1, 60, $startedAt);
        }

        return $refunded;
    }

    /**
     * Resolve the resources actually paid for a pending upgrade:
     * 1) payload.paid_cost (new Batch 22a timers),
     * 2) resource_ledger rows written for this building at started_at (pre-22a timers),
     * 3) legacy ×1.35 formula with zero iron (fallback when ledger was pruned or absent).
     *
     * @return array<string, int>
     */
    private function resolvePaidCostForCancel(
        City $city,
        TimedAction $action,
        int $buildingId,
        string $buildingType,
        int $toLevel,
    ): array {
        if (array_key_exists('paid_cost', $action->payload ?? []) && is_array($action->payload['paid_cost'])) {
            return $action->payload['paid_cost'];
        }

        if ($buildingId > 0 && $action->started_at !== null) {
            $ledgerRows = ResourceLedger::query()
                ->where('city_id', $city->id)
                ->where('reason', 'building_upgrade')
                ->where('ref_type', Building::class)
                ->where('ref_id', $buildingId)
                ->where('delta', '<', 0)
                ->whereBetween('created_at', [
                    $action->started_at->copy()->subSeconds(5),
                    $action->started_at->copy()->addSeconds(5),
                ])
                ->orderBy('id')
                ->get();

            if ($ledgerRows->isNotEmpty()) {
                // Group consecutive ledger rows into single upgrade transactions:
                // each pay() call writes at most one row per resource at the same second.
                // Split into a new batch whenever timestamp changes OR a resource key repeats.
                $batches = [];
                $currentBatch = [];
                $currentTs = null;

                foreach ($ledgerRows as $row) {
                    $ts = $row->created_at?->getTimestamp() ?? 0;
                    $res = (string) $row->resource;
                    if ($currentBatch !== [] && ($ts !== $currentTs || array_key_exists($res, $currentBatch))) {
                        $batches[] = ['ts' => $currentTs, 'max_id' => $lastId ?? 0, 'cost' => $currentBatch];
                        $currentBatch = [];
                    }
                    $currentTs = $ts;
                    $lastId = (int) $row->id;
                    $currentBatch[$res] = (int) round(abs((float) $row->delta));
                }
                if ($currentBatch !== []) {
                    $batches[] = ['ts' => $currentTs, 'max_id' => $lastId ?? 0, 'cost' => $currentBatch];
                }

                // Pick the single batch closest to action->started_at (latest id wins ties).
                $targetTs = $action->started_at->getTimestamp();
                usort($batches, static function (array $a, array $b) use ($targetTs): int {
                    $diffA = abs($a['ts'] - $targetTs);
                    $diffB = abs($b['ts'] - $targetTs);
                    if ($diffA !== $diffB) {
                        return $diffA <=> $diffB;
                    }

                    return $b['max_id'] <=> $a['max_id'];
                });

                return $batches[0]['cost'];
            }
        }

        if ($buildingType !== '' && in_array($buildingType, GameConfig::buildingTypes(), true)) {
            $legacyGrowth = GameConfig::costGrowth(); // 1.35 for all levels, no iron
            $legacy = [];
            foreach (GameConfig::building($buildingType)['base_cost'] as $res => $base) {
                $amt = $base > 0 ? Formulas::cost((float) $base, max(1, $toLevel), $legacyGrowth) : 0;
                if ($amt > 0) {
                    $legacy[(string) $res] = $amt;
                }
            }

            return $legacy;
        }

        return [];
    }

    /** A building other than the palace can't go above the palace level. */
    /** Palace level this upgrade needs, or null when it needs none. */
    public function palaceNeededFor(string $type, int $level): ?int
    {
        return $type === 'palace' || $level <= 1 ? null : $level;
    }

    /** @return array<string, int> */
    private function requiredBuildingsFor(string $type, int $level): array
    {
        if ($type !== 'palace') {
            return [];
        }

        return GameConfig::palaceRequiredBuildings($level);
    }

    private function assertBuilderFree(City $city, ?Building $building = null): void
    {
        $pending = $this->pendingActions($city);

        if ($building !== null && $pending->contains(fn ($a) => (int) ($a->payload['building_id'] ?? 0) === (int) $building->id)) {
            throw new GameRuleViolation('already_upgrading', 'This building is already being upgraded.');
        }

        if ($pending->count() >= GameConfig::builderQueues((int) $city->palace_level)) {
            throw new GameRuleViolation('builder_busy', 'The builders are busy. Wait or speed up.');
        }
    }

    /** Validates where a new building goes and returns the plot column value. */
    private function checkPlace(City $city, string $type, ?int $plot): int
    {
        $onPlot = in_array($type, GameConfig::plotTypes(), true);

        if (! $onPlot) {
            if ($city->buildings()->where('type', $type)->exists()) {
                throw new GameRuleViolation('already_built', 'This building already stands in the city.');
            }

            return Building::INSIDE_WALL;
        }

        $plots = GameConfig::plots();

        if ($plot === null || ! isset($plots[$plot])) {
            throw new GameRuleViolation('plot_required', 'Choose a free plot outside the wall.');
        }

        $onlyPlot = GameConfig::building($type)['only_plot'] ?? null;
        if ($onlyPlot !== null && $plot !== (int) $onlyPlot) {
            throw new GameRuleViolation('wrong_plot', "This building can only be built on plot {$onlyPlot}.");
        }

        $reservedFor = GameConfig::plotReservedFor($plot);
        if ($reservedFor !== null && $reservedFor !== $type) {
            throw new GameRuleViolation('plot_reserved', "Plot {$plot} is reserved for {$reservedFor}.");
        }

        if ($city->palace_level < $plots[$plot]) {
            throw new GameRuleViolation('plot_locked', "This plot opens at palace level {$plots[$plot]}.");
        }

        if ($city->buildings()->where('plot', $plot)->exists()) {
            throw new GameRuleViolation('plot_taken', 'This plot is already used.');
        }

        return $plot;
    }

    /** @param array<string, int> $cost */
    private function pay(City $city, array $cost, Building $building): void
    {
        $live = $this->resources->current($city);

        foreach ($cost as $resource => $amount) {
            if ($amount > 0 && ($live[$resource]['amount'] ?? 0) < $amount) {
                throw new GameRuleViolation('not_enough_resources', "Not enough {$resource}.");
            }
        }

        foreach ($cost as $resource => $amount) {
            if ($amount > 0) {
                $this->resources->change($city, $resource, -$amount, 'building_upgrade', $building);
            }
        }
    }

    /** @param array<string, int> $paidCost */
    private function startTimer(City $city, Building $building, int $toLevel, int $baseSeconds, array $paidCost = []): TimedAction
    {
        $now = now();
        $snapshot = $this->bonuses->snapshot($city, ['construction_speed']);
        $seconds = $this->bonuses->applySpeed($baseSeconds, $snapshot['construction_speed'] ?? 0.0);

        return TimedAction::create([
            'city_id' => $city->id,
            'type' => self::ACTION_TYPE,
            'payload' => [
                'building_id' => $building->id,
                'building_type' => $building->type,
                'to_level' => $toLevel,
                'paid_cost' => array_filter($paidCost, fn ($v) => (int) $v > 0),
            ],
            'bonus_snapshot' => $snapshot,
            'started_at' => $now,
            'finishes_at' => $now->copy()->addSeconds($seconds),
            'status' => TimedAction::STATUS_PENDING,
        ]);
    }

    /** Settle at the end of the timer, but never before the last settle (no double counting). */
    private function settleMoment(City $city, Carbon $finishedAt): Carbon
    {
        $lastSettled = CityResource::query()->where('city_id', $city->id)->max('settled_at');

        return $lastSettled !== null ? $finishedAt->copy()->max(Carbon::parse($lastSettled)) : $finishedAt->copy();
    }
}
