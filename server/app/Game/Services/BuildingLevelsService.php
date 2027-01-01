<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;

/**
 * The whole level ladder of one building type, for the "all levels" table
 * (night 1, stage 1). Every number here comes from the same helpers the game
 * itself uses, so the table can never drift from the real rules.
 */
class BuildingLevelsService
{
    public function __construct(private readonly BuildingService $buildings) {}

    /**
     * @return list<array{
     *     level: int,
     *     power: int,
     *     cost: array<string, int>,
     *     base_seconds: int,
     *     requires_palace: int|null,
     *     effects: list<array{key: string, value: int|float}>
     * }>
     */
    public function levels(string $type): array
    {
        $definition = GameConfig::building($type);
        $max = (int) $definition['max'];

        $rows = [];
        for ($level = 1; $level <= $max; $level++) {
            $rows[] = [
                'level' => $level,
                'power' => GameConfig::buildingPower($type, $level),
                'cost' => $this->buildings->costFor($type, $level),
                'base_seconds' => $this->buildings->secondsFor($type, $level),
                'requires_palace' => $this->buildings->palaceNeededFor($type, $level),
                'effects' => $this->effects($type, $level),
            ];
        }

        return $rows;
    }

    /** @return list<array{key: string, value: int|float}> */
    private function effects(string $type, int $level): array
    {
        $out = [];

        if (isset(GameConfig::producers()[$type])) {
            $multiplier = (float) (GameConfig::building($type)['production_multiplier'] ?? 1.0);
            $out[] = [
                'key' => 'production_per_hour',
                'value' => Formulas::productionPerHour($level, GameConfig::productionBase(), GameConfig::productionGrowth()) * $multiplier,
            ];
        }

        if (in_array($type, GameConfig::campTypes(), true)) {
            $out[] = ['key' => 'training_batch_cap', 'value' => GameConfig::trainingBatchCap($level)];
            $out[] = ['key' => 'training_speed', 'value' => GameConfig::campTrainingSpeedForLevel($level)];
            $out[] = ['key' => 'top_tier', 'value' => GameConfig::topTierForCampLevel($level)];
        }

        switch ($type) {
            case 'warehouse':
                $out[] = ['key' => 'capacity', 'value' => GameConfig::capacity($level)];
                $out[] = ['key' => 'protected', 'value' => GameConfig::warehouseBaseProtected($level)];
                break;
            case 'hospital':
                $out[] = ['key' => 'hospital_capacity', 'value' => GameConfig::hospitalCapacity($level)];
                break;
            case 'drill_ground':
                $out[] = ['key' => 'march_cap', 'value' => GameConfig::marchCapForLevel($level)];
                break;
            case 'embassy':
                $out[] = ['key' => 'reinforcement_capacity', 'value' => GameConfig::reinforcementCapacityForLevel($level)];
                break;
            case 'wall':
                $out[] = ['key' => 'defense_line_cap', 'value' => GameConfig::defenseLineCapForLevel($level)];
                break;
            case 'hero_hall':
                $out[] = ['key' => 'hero_level_cap', 'value' => GameConfig::heroLevelCapForHall($level)];
                break;
            case 'house_of_wisdom':
                $out[] = ['key' => 'research_unlocked', 'value' => GameConfig::researchUnlockedCount($level)];
                break;
        }

        return $out;
    }
}
