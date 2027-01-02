<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Research;
use App\Models\TimedAction;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * House of Wisdom research tree with timed actions and snapshotted bonuses (CLAUDE.md §7).
 */
class ResearchService
{
    public const ACTION_TYPE = 'research';

    public function __construct(
        private readonly ResourceService $resources,
        private readonly BonusResolver $bonuses,
    ) {}

    public function houseLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'house_of_wisdom')->value('level') ?? 0);
    }

    /** @return array<string, int> tech_key => current level */
    public function levelsOf(City $city): array
    {
        return $city->research()->pluck('level', 'tech_key')->map(fn ($v) => (int) $v)->all();
    }

    /** @return array<string, int> resource => amount for $toLevel */
    public function costFor(string $techKey, int $toLevel): array
    {
        $def = GameConfig::researchTech($techKey);
        $growth = GameConfig::researchCostGrowth();

        return array_map(
            fn ($base) => $base > 0 ? Formulas::cost((int) $base, $toLevel, $growth) : 0,
            $def['base_cost'],
        );
    }

    /** Base duration in seconds before research_speed bonus. */
    public function baseSecondsFor(string $techKey, int $toLevel): int
    {
        $def = GameConfig::researchTech($techKey);

        return Formulas::time((int) $def['base_time'], $toLevel, GameConfig::researchTimeGrowth());
    }

    /** Duration in seconds for $toLevel, applying the city's current research_speed bonus when $city is given. */
    public function secondsFor(string $techKey, int $toLevel, ?City $city = null, ?array $bonuses = null): int
    {
        $base = $this->baseSecondsFor($techKey, $toLevel);

        if ($city === null) {
            return $base;
        }

        $speed = $bonuses === null
            ? $this->bonuses->forStat($city, 'research_speed')
            : (float) ($bonuses['research_speed'] ?? 0.0);

        return $this->bonuses->applySpeed($base, $speed);
    }

    /** Minimum House of Wisdom level required for $toLevel of $techKey. */
    public function requiredHouseLevel(string $techKey, int $toLevel): int
    {
        $def = GameConfig::researchTech($techKey);

        return max((int) $def['house_level'], $toLevel);
    }

    /** Total power from all completed research levels in the city. */
    public function researchPower(City $city): int
    {
        $techs = GameConfig::researchTechs();
        $total = 0;

        foreach ($city->research()->get() as $row) {
            if ($row->level <= 0 || ! isset($techs[$row->tech_key])) {
                continue;
            }

            $total += Formulas::power((int) $techs[$row->tech_key]['base_power'], $row->level);
        }

        return $total;
    }

    /**
     * Missing prerequisites for $techKey given the city's current research levels.
     *
     * @param  array<string, int>  $levels
     * @return array<string, int> tech_key => required level
     */
    public function missingPrereqs(string $techKey, array $levels): array
    {
        $def = GameConfig::researchTech($techKey);
        $missing = [];

        foreach ($def['requires'] ?? [] as $reqKey => $reqLvl) {
            if (($levels[$reqKey] ?? 0) < (int) $reqLvl) {
                $missing[$reqKey] = (int) $reqLvl;
            }
        }

        return $missing;
    }

    /**
     * Next level info for the API payload, or null at max level.
     *
     * @param  array<string, int>  $levels
     * @return array<string, mixed>|null
     */
    public function nextLevel(City $city, string $techKey, array $levels, ?array $bonuses = null): ?array
    {
        $def = GameConfig::researchTech($techKey);
        $current = $levels[$techKey] ?? 0;
        $next = $current + 1;

        if ($next > (int) $def['max']) {
            return null;
        }

        $currentPower = $current > 0 ? Formulas::power((int) $def['base_power'], $current) : 0;

        return [
            'level' => $next,
            'cost' => $this->costFor($techKey, $next),
            'base_seconds' => $this->baseSecondsFor($techKey, $next),
            'seconds' => $this->secondsFor($techKey, $next, $city, $bonuses),
            'power_gain' => Formulas::power((int) $def['base_power'], $next) - $currentPower,
            'requires_house' => $this->requiredHouseLevel($techKey, $next),
            'missing_prereqs' => (object) $this->missingPrereqs($techKey, $levels),
        ];
    }

    /** @return Collection<int, TimedAction> */
    public function pendingActions(City $city): Collection
    {
        return $city->timedActions()
            ->where('type', self::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->orderBy('finishes_at')
            ->get();
    }

    /** Start researching the next level of $techKey. */
    public function start(City $city, string $techKey): TimedAction
    {
        if (! isset(GameConfig::researchTechs()[$techKey])) {
            throw new GameRuleViolation('unknown_tech', "Unknown research tech [{$techKey}].");
        }

        $this->finishDue($city);

        return DB::transaction(function () use ($city, $techKey) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $houseLvl = $this->houseLevel($city);
            if ($houseLvl < 1) {
                throw new GameRuleViolation('no_house_of_wisdom', 'Build the House of Wisdom first.');
            }

            if ($this->pendingActions($city)->count() >= GameConfig::researchQueues()) {
                throw new GameRuleViolation('research_busy', 'Another research is already in progress.');
            }

            $def = GameConfig::researchTech($techKey);
            $levels = $this->levelsOf($city);
            $current = $levels[$techKey] ?? 0;
            $toLevel = $current + 1;

            if ($toLevel > (int) $def['max']) {
                throw new GameRuleViolation('research_max_level', 'This research is already at max level.');
            }

            $neededHouse = $this->requiredHouseLevel($techKey, $toLevel);
            if ($houseLvl < $neededHouse) {
                throw new GameRuleViolation('house_too_low', "Upgrade House of Wisdom to level {$neededHouse} first.");
            }

            $missing = $this->missingPrereqs($techKey, $levels);
            if ($missing !== []) {
                throw new GameRuleViolation('research_prereq_missing', 'Complete prerequisite research first.');
            }

            $cost = $this->costFor($techKey, $toLevel);
            $this->pay($city, $cost);

            // Snapshot bonuses at start; never recomputed on finish.
            $snapshot = $this->bonuses->snapshot($city, ['research_speed']);
            $seconds = $this->bonuses->applySpeed(
                $this->baseSecondsFor($techKey, $toLevel),
                $snapshot['research_speed'] ?? 0.0,
            );

            $now = now();

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::ACTION_TYPE,
                'payload' => [
                    'tech_key' => $techKey,
                    'to_level' => $toLevel,
                ],
                'bonus_snapshot' => $snapshot,
                'started_at' => $now,
                'finishes_at' => $now->copy()->addSeconds($seconds),
                'status' => TimedAction::STATUS_PENDING,
            ]);
        });
    }

    /**
     * Night 3 / stage 5: cancel a running research and give back what it cost.
     * Same lock order as BuildingService::cancel (timer first, then the city).
     * A speedup already spent on it is not refunded, and the answer says so.
     */
    public function cancel(City $city, TimedAction $action): array
    {
        abort_if((int) $action->city_id !== (int) $city->id, 404);

        // Settle due timers first so a finished research cannot be cancelled.
        $this->finishDue($city);

        $startedAt = null;

        $refunded = DB::transaction(function () use ($city, $action, &$startedAt) {
            $action = TimedAction::query()->lockForUpdate()->findOrFail($action->id);

            if ($action->type !== self::ACTION_TYPE || $action->status !== TimedAction::STATUS_PENDING) {
                throw new GameRuleViolation('action_done', 'This research has already finished.');
            }

            if ($action->finishes_at->lte(now())) {
                throw new GameRuleViolation('action_done', 'This research has already finished.');
            }

            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $payload = $action->payload ?? [];
            $techKey = (string) ($payload['tech_key'] ?? '');
            $toLevel = (int) ($payload['to_level'] ?? 0);

            $action->status = TimedAction::STATUS_CANCELLED;
            $action->save();

            $startedAt = $action->started_at;

            $refunded = [];
            if ($techKey !== '' && $toLevel > 0) {
                foreach ($this->costFor($techKey, $toLevel) as $resource => $amount) {
                    $amt = (int) $amount;
                    if ($amt > 0) {
                        $this->resources->change($city, (string) $resource, $amt, 'research_cancel', $action);
                        $refunded[(string) $resource] = $amt;
                    }
                }
            }

            return $refunded;
        });

        if ($startedAt !== null) {
            app(EventService::class)->revertProgress($city, 'start_research', 1, 60, $startedAt);
        }

        return $refunded;
    }

    /** Finish every due research timer for this city. */
    public function finishDue(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $due = $city->timedActions()
            ->where('type', self::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '<=', $now)
            ->orderBy('finishes_at')
            ->get();

        foreach ($due as $action) {
            $done += $this->finish($action) ? 1 : 0;
        }

        if ($done > 0) {
            $city->refresh();
            $city->unsetRelation('research');
        }

        return $done;
    }

    /** For the once-a-minute command: every city with a due research timer. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $cityIds = TimedAction::query()
            ->where('type', self::ACTION_TYPE)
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
            $techKey = (string) ($action->payload['tech_key'] ?? '');
            $toLevel = (int) ($action->payload['to_level'] ?? 1);

            $action->status = TimedAction::STATUS_DONE;
            $action->save();

            if ($techKey !== '' && isset(GameConfig::researchTechs()[$techKey])) {
                $row = Research::query()->firstOrCreate(
                    ['city_id' => $city->id, 'tech_key' => $techKey],
                    ['level' => 0],
                );
                $row->level = max($row->level, $toLevel);
                $row->save();
            }

            app(CityPowerService::class)->sync($city);

            $lastSettled = CityResource::query()->where('city_id', $city->id)->max('settled_at');
            $moment = $lastSettled !== null
                ? $action->finishes_at->copy()->max(Carbon::parse($lastSettled))
                : $action->finishes_at->copy();
            $this->resources->recalculate($city, $moment);

            return true;
        });
    }

    /** @param array<string, int> $cost */
    private function pay(City $city, array $cost): void
    {
        $live = $this->resources->current($city);

        foreach ($cost as $resource => $amount) {
            if ($amount > 0 && ($live[$resource]['amount'] ?? 0) < $amount) {
                throw new GameRuleViolation('not_enough_resources', "Not enough {$resource}.");
            }
        }

        foreach ($cost as $resource => $amount) {
            if ($amount > 0) {
                $this->resources->change($city, $resource, -$amount, 'research');
            }
        }
    }
}
