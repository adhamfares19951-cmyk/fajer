<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Models\City;
use App\Models\PlayerHero;
use App\Models\TimedAction;
use Illuminate\Support\Carbon;

/**
 * Night 3 / stage 5: "what do I do now?".
 *
 * Up to three suggestions, in the task's order. Each one carries its own numbers so the app can
 * write the sentence in the player's language, and a `go` that maps to an existing CityDestination.
 * Never a purchase.
 */
class NextStepsService
{
    private const LIMIT = 3;

    public function __construct(
        private readonly BuildingService $buildings,
        private readonly TutorialService $tutorial,
        private readonly HeroService $heroes,
    ) {}

    /** @return array<int, array{kind: string, params: array<string, mixed>, go: array<string, mixed>}> */
    public function suggestions(City $city, ?Carbon $now = null): array
    {
        $now ??= now();
        $out = [];

        $claim = $this->claimable($city, $now);
        if ($claim !== null) {
            $out[] = $claim;
        }

        $upgrade = $this->upgrade($city);
        if ($upgrade !== null) {
            $out[] = $upgrade;
        }

        $researchBusy = $city->timedActions()
            ->where('type', ResearchService::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->exists();
        if (! $researchBusy) {
            $out[] = ['kind' => 'start_research', 'params' => [], 'go' => ['place' => 'research']];
        }

        $training = $city->timedActions()
            ->where('type', TroopService::TRAIN_ACTION)
            ->where('status', TimedAction::STATUS_PENDING)
            ->exists();
        if (! $training) {
            $out[] = ['kind' => 'train_troops', 'params' => [], 'go' => ['place' => 'train']];
        }

        $wounded = (int) $city->troops()->sum('wounded');
        if ($wounded > 0) {
            $out[] = ['kind' => 'heal_wounded', 'params' => ['count' => $wounded], 'go' => ['place' => 'heal']];
        }

        $hero = $this->heroReady($city);
        if ($hero !== null) {
            $out[] = $hero;
        }

        $missing = $this->missingPalaceRequirement($city);
        if ($missing !== null) {
            $out[] = $missing;
        }

        return array_slice($out, 0, self::LIMIT);
    }

    /** A reward already waiting for the player. */
    private function claimable(City $city, Carbon $now): ?array
    {
        $starter = $this->tutorial->starterClaimableCount($city, $now);
        if ($starter > 0) {
            return [
                'kind' => 'claim_reward',
                'params' => ['count' => $starter, 'source' => 'starter'],
                'go' => ['place' => 'quests'],
            ];
        }

        $guide = $this->tutorial->present($city, $now);
        if ((bool) ($guide['current_step']['ready'] ?? false)) {
            return [
                'kind' => 'claim_reward',
                'params' => ['count' => 1, 'source' => 'tutorial'],
                'go' => ['place' => 'tutorial'],
            ];
        }

        return null;
    }

    /** A free builder and something worth putting in it. */
    private function upgrade(City $city): ?array
    {
        $pending = $this->buildings->pendingActions($city);
        if ($pending->count() >= GameConfig::builderQueues((int) $city->palace_level)) {
            return null;
        }

        $requirement = $this->missingPalaceRequirement($city);
        if ($requirement !== null) {
            return [
                'kind' => 'upgrade_building',
                'params' => $requirement['params'] + ['for_palace' => true],
                'go' => $requirement['go'],
            ];
        }

        // One resolution for the whole list: nextLevel() would otherwise resolve the city's bonuses
        // once per building.
        $bonuses = app(\App\Game\Services\BonusResolver::class)->all($city);

        $candidates = $city->buildings
            ->filter(function ($building) use ($city, $bonuses) {
                $next = $this->buildings->nextLevel($building, $city, $bonuses);
                if ($next === null) {
                    return false;
                }
                if ((int) ($next['requires_palace'] ?? 0) > (int) $city->palace_level) {
                    return false;
                }

                return ($next['requires_buildings'] ?? []) === [];
            })
            ->sortBy(fn ($building) => [(int) $building->level, (string) $building->type]);

        $pick = $candidates->first();
        if ($pick === null) {
            return null;
        }

        return [
            'kind' => 'upgrade_building',
            'params' => [
                'building_type' => (string) $pick->type,
                'from_level' => (int) $pick->level,
                'to_level' => (int) $pick->level + 1,
                'for_palace' => false,
            ],
            'go' => ['place' => 'building', 'key' => (string) $pick->type],
        ];
    }

    /** The next Palace needs a building the city has not reached yet. */
    private function missingPalaceRequirement(City $city): ?array
    {
        $palaceLevel = (int) $city->palace_level;
        $required = GameConfig::palaceRequiredBuildings($palaceLevel + 1);
        if ($required === []) {
            return null;
        }

        $campTypes = GameConfig::campTypes();

        foreach ($required as $type => $level) {
            $level = (int) $level;

            if ($type === 'any_camp') {
                $best = $city->buildings->filter(fn ($b) => in_array($b->type, $campTypes, true));
                if ($best->isEmpty()) {
                    return [
                        'kind' => 'palace_requirement',
                        'params' => ['building_type' => 'camp', 'need_level' => $level],
                        'go' => ['place' => 'builder'],
                    ];
                }
                $lowest = $best->sortBy(fn ($b) => (int) $b->level)->first();
                if ((int) $lowest->level < $level) {
                    return [
                        'kind' => 'palace_requirement',
                        'params' => ['building_type' => (string) $lowest->type, 'need_level' => $level],
                        'go' => ['place' => 'building', 'key' => (string) $lowest->type],
                    ];
                }
                continue;
            }

            $building = $city->buildings->firstWhere('type', $type);
            if ($building === null || (int) $building->level < $level) {
                return [
                    'kind' => 'palace_requirement',
                    'params' => ['building_type' => (string) $type, 'need_level' => $level],
                    'go' => $building === null
                        ? ['place' => 'builder']
                        : ['place' => 'building', 'key' => (string) $type],
                ];
            }
        }

        return null;
    }

    /** A hero whose stored training already covers the next level. */
    private function heroReady(City $city): ?array
    {
        $cap = $this->heroes->levelCap($city);

        $heroes = PlayerHero::query()
            ->where('city_id', $city->id)
            ->where('recruited', true)
            ->where('level', '<', $cap)
            ->get();

        foreach ($heroes as $hero) {
            $needed = $this->heroes->levelUpCost((int) $hero->level);
            if ((int) $hero->xp >= $needed) {
                return [
                    'kind' => 'level_up_hero',
                    'params' => ['hero_key' => (string) $hero->hero_key, 'level' => (int) $hero->level + 1],
                    'go' => ['place' => 'heroes'],
                ];
            }
        }

        return null;
    }
}
