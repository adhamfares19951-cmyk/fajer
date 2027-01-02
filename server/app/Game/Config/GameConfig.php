<?php

namespace App\Game\Config;

/**
 * Typed access to config/game/*.php (CLAUDE.md §3.5). Every game number is read through here.
 */
final class GameConfig
{
    /** @return list<string> */
    public static function resourceTypes(): array
    {
        return config('game.resources.types');
    }

    /** @return array<string, int> */
    public static function startingResources(): array
    {
        return config('game.resources.starting_amounts');
    }

    public static function startingGold(): int
    {
        return (int) config('game.resources.starting_gold');
    }

    public static function capacity(int $warehouseLevel): int
    {
        $lvl = max(0, $warehouseLevel);
        $legacy = (int) config('game.resources.base_capacity')
            + $lvl * (int) config('game.resources.capacity_per_warehouse_level');
        $table = config('game.resources.warehouse_capacity_by_level', []);

        if (isset($table[$lvl])) {
            return max($legacy, (int) $table[$lvl]);
        }

        return $legacy;
    }

    /**
     * Base loot-protected amount per resource at warehouse level $warehouseLevel (before city capacity bonuses).
     * 10% of capacity up to Lv20 (710,000), then ramps linearly to 4,000,000 at Lv25, never below legacy.
     */
    public static function warehouseBaseProtected(int $warehouseLevel): int
    {
        $lvl = max(0, $warehouseLevel);
        $cfg = config('game.resources.warehouse_protection', []);
        $baseRatio = (float) ($cfg['base_ratio'] ?? 0.10);
        $untilLvl = (int) ($cfg['ratio_until_level'] ?? 20);
        $maxLvl = max($untilLvl + 1, (int) ($cfg['max_level'] ?? 25));
        $maxProtected = (int) ($cfg['max_protected_amount'] ?? 4000000);

        if ($lvl <= $untilLvl) {
            $amount = (int) round(self::capacity($lvl) * $baseRatio);
        } elseif ($lvl >= $maxLvl) {
            $amount = $maxProtected;
        } else {
            $anchor = self::capacity($untilLvl) * $baseRatio;
            $progress = ($lvl - $untilLvl) / ($maxLvl - $untilLvl);
            $amount = (int) round($anchor + ($maxProtected - $anchor) * $progress);
        }

        return max(self::warehouseMinProtected($lvl), $amount);
    }

    public static function warehouseProtectionRatio(int $warehouseLevel): float
    {
        $cap = max(1, self::capacity($warehouseLevel));

        return self::warehouseBaseProtected($warehouseLevel) / $cap;
    }

    public static function warehouseMinProtected(int $warehouseLevel): int
    {
        $lvl = max(0, $warehouseLevel);
        $cfg = config('game.resources.warehouse_protection', []);

        return (int) ($cfg['min_base'] ?? 1500) + $lvl * (int) ($cfg['min_per_level'] ?? 1500);
    }

    /** @return array<string, string> building type => resource it produces */
    public static function producers(): array
    {
        return config('game.resources.producers');
    }

    /** @return array<string, mixed> */
    public static function building(string $type): array
    {
        $definition = config("game.buildings.types.{$type}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown building type [{$type}].");
        }

        return $definition;
    }

    /** @return list<string> */
    public static function buildingTypes(): array
    {
        return array_keys(config('game.buildings.types'));
    }

    /** Displayed-power numbers (config/game/power.php). @return array<string, mixed> */
    public static function powerConfig(): array
    {
        return config('game.power');
    }

    /** Displayed power of one building at $level; 0 before it is built. */
    public static function buildingPower(string $type, int $level): int
    {
        if ($level <= 0) {
            return 0;
        }

        $curve = self::powerConfig()['building_curve'];
        if (! isset($curve[$level])) {
            throw new \InvalidArgumentException("No power for building level [{$level}].");
        }

        return (int) round((float) self::building($type)['base_power'] * $curve[$level]);
    }

    /** @return list<array{0: string, 1: int|null, 2: int}> */
    public static function startingBuildings(): array
    {
        return config('game.buildings.starting_buildings');
    }

    public static function productionBase(): float
    {
        return (float) config('game.buildings.production_base');
    }

    public static function productionGrowth(): float
    {
        return (float) config('game.buildings.production_growth');
    }

    public static function costGrowth(): float
    {
        return (float) config('game.buildings.cost_growth');
    }

    public static function costGrowthAfterLevel(): int
    {
        return (int) config('game.buildings.cost_growth_after_level', 10);
    }

    public static function costGrowthHigh(string $buildingType = '', string $resource = ''): float
    {
        $override = config("game.buildings.cost_growth_high_overrides.{$buildingType}.{$resource}");
        if ($override !== null) {
            return (float) $override;
        }

        return (float) config('game.buildings.cost_growth_high', config('game.buildings.cost_growth'));
    }

    public static function timeGrowth(): float
    {
        return (float) config('game.buildings.time_growth');
    }

    public static function timeGrowthAfterLevel(): int
    {
        return (int) config('game.buildings.time_growth_after_level', 15);
    }

    public static function timeGrowthHigh(): float
    {
        return (float) config('game.buildings.time_growth_high', config('game.buildings.time_growth'));
    }

    /** @return array<string, mixed> */
    public static function map(): array
    {
        return config('game.map');
    }

    public static function freeFinishSeconds(): int
    {
        return (int) config('game.buildings.free_finish_seconds');
    }

    public static function builderQueues(?int $palaceLevel = null): int
    {
        if ($palaceLevel === null) {
            return (int) config('game.buildings.builder_queues', 1);
        }

        $tiers = config('game.buildings.builder_queues_by_palace', [1 => (int) config('game.buildings.builder_queues', 1)]);
        ksort($tiers);
        $allowed = (int) config('game.buildings.builder_queues', 1);

        foreach ($tiers as $minPalace => $queues) {
            if ($palaceLevel >= (int) $minPalace) {
                $allowed = max($allowed, (int) $queues);
            }
        }

        return $allowed;
    }

    public static function secondBuilderPalaceLevel(): int
    {
        return (int) config('game.buildings.second_builder_palace_level', 10);
    }

    public static function speedupGoldPerMinute(): int
    {
        return (int) config('game.buildings.speedup_gold_per_minute');
    }

    /** @return array<int, int> plot number => palace level that opens it */
    public static function plots(): array
    {
        return config('game.buildings.plots');
    }

    /** @return list<string> */
    public static function plotTypes(): array
    {
        return config('game.buildings.plot_types');
    }

    public static function plotReservedFor(int $plot): ?string
    {
        $val = config("game.buildings.plot_reserved_for.{$plot}");

        return is_string($val) ? $val : null;
    }

    public static function ironCostFromLevel(): int
    {
        return (int) config('game.buildings.iron_cost_from_level', 16);
    }

    public static function ironCostWoodRatio(): float
    {
        return (float) config('game.buildings.iron_cost_wood_ratio', 0.10);
    }

    /**
     * Building prerequisites for upgrading the palace to $targetLevel.
     *
     * @return array<string, int> building_type => minimum_level
     */
    public static function palaceRequiredBuildings(int $targetLevel): array
    {
        $rules = config('game.buildings.palace_requires_previous_level', []);
        $requiredTypes = [];

        foreach ($rules as $fromLevel => $types) {
            if ($targetLevel >= (int) $fromLevel) {
                $requiredTypes = $types;
            }
        }

        $prev = max(1, $targetLevel - 1);
        $out = [];
        foreach ($requiredTypes as $type) {
            $out[(string) $type] = $prev;
        }

        return $out;
    }

    /** @return list<string> */
    public static function troopTypes(): array
    {
        return array_keys(config('game.troops.types'));
    }

    /** @return array<string, mixed> */
    public static function troop(string $type): array
    {
        $definition = config("game.troops.types.{$type}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown troop type [{$type}].");
        }

        return $definition;
    }

    /** @return array<int, array<string, mixed>> */
    public static function troopTiers(): array
    {
        return config('game.troops.tiers');
    }

    /** @return array<string, mixed> */
    public static function troopTier(int $tier): array
    {
        $definition = config("game.troops.tiers.{$tier}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown troop tier [{$tier}].");
        }

        return $definition;
    }

    /** @return list<string> */
    public static function campTypes(): array
    {
        return config('game.buildings.camp_types', ['infantry_camp', 'archery_camp', 'cavalry_camp', 'siege_workshop']);
    }

    public static function campTypeForTroop(string $troopType): string
    {
        return (string) (self::troop($troopType)['camp'] ?? 'infantry_camp');
    }

    public static function troopTypeForCamp(string $campType): ?string
    {
        foreach (config('game.troops.types', []) as $troopType => $def) {
            if (($def['camp'] ?? null) === $campType) {
                return (string) $troopType;
            }
        }

        return null;
    }

    /** @return array<string, mixed> */
    public static function demolishConfig(): array
    {
        return config('game.buildings.demolish', [
            'protected_types' => ['palace', 'wall', 'warehouse', 'iron_mine', 'infantry_camp'],
            'time_factor' => 0.50,
            'max_seconds' => 1800,
            'refund_ratio_resource' => 0.0,
            'refund_ratio_other' => 0.10,
        ]);
    }

    /** @return list<string> */
    public static function demolishProtectedTypes(): array
    {
        return self::demolishConfig()['protected_types'] ?? ['palace', 'wall', 'warehouse', 'iron_mine', 'infantry_camp'];
    }

    public static function campTrainingSpeedPerLevel(): float
    {
        return (float) config('game.troops.camp_training_speed_per_level', 0.01);
    }

    /** Training speed a camp level grants, as a fraction (0.05 = +5%). */
    public static function campTrainingSpeedForLevel(int $campLevel): float
    {
        return round(max(0, $campLevel) * self::campTrainingSpeedPerLevel(), 4);
    }

    /** Max troops in one march at a given drill-ground level. */
    public static function marchCapForLevel(int $drillGroundLevel): int
    {
        $cfg = self::map()['march'];
        $base = (int) ($cfg['march_cap_base'] ?? 5000);
        $perLevel = (int) ($cfg['march_cap_per_drill_ground_level'] ?? 3000);

        return $base + max(0, $drillGroundLevel) * $perLevel;
    }

    /** Max defending city troops at a given wall level. */
    public static function defenseLineCapForLevel(int $wallLevel): int
    {
        $cfg = self::map()['march'];
        $base = (int) ($cfg['defense_line_base'] ?? 150000);
        $perLevel = (int) ($cfg['defense_line_per_wall_level'] ?? 20000);

        return $base + max(0, $wallLevel) * $perLevel;
    }

    /** Reinforcement capacity an embassy level grants. */
    public static function reinforcementCapacityForLevel(int $embassyLevel): int
    {
        $perLevel = (int) (self::allianceConfig()['reinforcement_capacity_per_embassy_level'] ?? 2000);

        return max(0, $embassyLevel) * $perLevel;
    }

    /** Highest hero level a Hero Hall level allows (table in heroes.php; hall 0 stays at 1). */
    public static function heroLevelCapForHall(int $hallLevel): int
    {
        if ($hallLevel <= 0) {
            return 1;
        }

        $cfg = self::heroesConfig();
        $table = $cfg['level_cap_by_hall'] ?? [];
        ksort($table);

        $cap = 1;
        foreach ($table as $minHall => $levelCap) {
            if ($hallLevel >= (int) $minHall) {
                $cap = (int) $levelCap;
            }
        }

        return min((int) $cfg['max_level'], max(1, $cap));
    }

    /** How many research techs a House of Wisdom level opens. */
    public static function researchUnlockedCount(int $houseLevel): int
    {
        $count = 0;
        foreach (self::researchTechs() as $tech) {
            if ((int) ($tech['house_level'] ?? 0) <= $houseLevel) {
                $count++;
            }
        }

        return $count;
    }

    /** Highest troop tier a camp level opens; 0 when none. */
    public static function topTierForCampLevel(int $campLevel): int
    {
        $top = 0;
        foreach (self::troopTiers() as $tier => $def) {
            if (self::troopTierCampLevel((int) $tier) <= $campLevel) {
                $top = max($top, (int) $tier);
            }
        }

        return $top;
    }

    public static function troopUpgradeTimeFactor(): float
    {
        return (float) config('game.troops.upgrade_time_factor', 1.0);
    }

    public static function troopTierCampLevel(int $tier): int
    {
        $def = self::troopTier($tier);

        return (int) ($def['camp_level'] ?? $def['barracks'] ?? 1);
    }

    public static function trainingBatchCap(int $campLevel): int
    {
        $perLevel = (int) config('game.troops.batch_per_camp_level', config('game.troops.batch_per_barracks_level', 400));

        return (int) config('game.troops.batch_base')
            + max(0, $campLevel) * $perLevel;
    }

    public static function hospitalCapacity(int $hospitalLevel): int
    {
        return (int) config('game.troops.hospital_base')
            + max(0, $hospitalLevel) * (int) config('game.troops.hospital_per_level');
    }

    public static function trainingQueues(): int
    {
        return (int) config('game.troops.training_queues');
    }

    public static function healingQueues(): int
    {
        return (int) config('game.troops.healing_queues');
    }

    public static function healCostFactor(): float
    {
        return (float) config('game.troops.heal_cost_factor');
    }

    public static function healTimeFactor(): float
    {
        return (float) config('game.troops.heal_time_factor');
    }

    /** @return array<string, float> source => max fraction */
    public static function bonusSourceCaps(): array
    {
        return config('game.caps.sources');
    }

    public static function bonusGlobalCap(): float
    {
        return (float) config('game.caps.global');
    }

    /** Attack or defense of all troops or of one type: these have their own ceilings. */
    public static function isCombatStat(string $stat): bool
    {
        return preg_match('/^(all|infantry|archer|cavalry|siege)_(attack|defense)$/', $stat) === 1;
    }

    /** The most one source may add to one stat. */
    public static function bonusSourceCapFor(string $source, string $stat): float
    {
        $combat = self::isCombatStat($stat) ? (config('game.caps.combat.sources')[$source] ?? null) : null;

        return (float) ($combat ?? self::bonusSourceCaps()[$source] ?? self::bonusGlobalCapFor($stat));
    }

    /** The most all sources together may add to one stat. */
    public static function bonusGlobalCapFor(string $stat): float
    {
        return self::isCombatStat($stat)
            ? (float) (config('game.caps.combat.global') ?? self::bonusGlobalCap())
            : self::bonusGlobalCap();
    }

    public static function researchQueues(): int
    {
        return (int) config('game.research.queues');
    }

    public static function researchCostGrowth(): float
    {
        return (float) config('game.research.cost_growth');
    }

    public static function researchTimeGrowth(): float
    {
        return (float) config('game.research.time_growth');
    }

    /** @return list<string> */
    public static function researchBranches(): array
    {
        return config('game.research.branches');
    }

    /** @return array<string, array<string, mixed>> */
    public static function researchTechs(): array
    {
        return config('game.research.techs');
    }

    /** @return array<string, mixed> */
    public static function researchTech(string $key): array
    {
        $definition = config("game.research.techs.{$key}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown research tech [{$key}].");
        }

        return $definition;
    }

    /** @return array<string, mixed> */
    public static function heroesConfig(): array
    {
        return config('game.heroes');
    }

    /** @return array<string, array<string, mixed>> */
    public static function heroRoster(): array
    {
        return config('game.heroes.roster');
    }

    /** @return array<string, mixed> */
    public static function heroDef(string $key): array
    {
        $definition = config("game.heroes.roster.{$key}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown hero [{$key}].");
        }

        return $definition;
    }

    /** @return array<string, mixed> */
    public static function heroRarity(string $rarity): array
    {
        $definition = config("game.heroes.rarities.{$rarity}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown hero rarity [{$rarity}].");
        }

        return $definition;
    }

    public const PROBABILITY_SUM = 10000;

    /**
     * Assert a weighted probability table contains non-negative integer weights summing to 10,000.
     *
     * @param  array<string, int|float>  $weights
     */
    public static function assertProbabilityTable(array $weights, string $tableName): void
    {
        $total = 0;
        foreach ($weights as $key => $value) {
            if (! is_int($value) || $value < 0) {
                throw new \InvalidArgumentException("Probability table [{$tableName}] has invalid weight for [{$key}].");
            }
            $total += $value;
        }

        if ($total !== self::PROBABILITY_SUM) {
            throw new \InvalidArgumentException(
                "Probability table [{$tableName}] must sum to ".self::PROBABILITY_SUM.", got {$total}."
            );
        }
    }

    /**
     * Convert a 10,000-basis-point odds map to whole-number percentages for API clients.
     *
     * @param  array<string, int>  $odds
     * @return array<string, int>
     */
    public static function oddsToPercent(array $odds): array
    {
        $out = [];
        foreach ($odds as $key => $weight) {
            $out[(string) $key] = (int) round(((int) $weight) / (self::PROBABILITY_SUM / 100));
        }

        return $out;
    }

    /** @return array<string, array<string, mixed>> */
    public static function heroBanners(): array
    {
        return config('game.heroes.banners');
    }

    /** @return array<string, mixed> */
    public static function heroBanner(string $banner): array
    {
        $definition = config("game.heroes.banners.{$banner}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown hero banner [{$banner}].");
        }

        return $definition;
    }

    /** @return array<string, mixed> */
    public static function forgeConfig(): array
    {
        return config('game.forge');
    }

    /** @return array<string, string> slot_name => slot_type */
    public static function emirSlots(): array
    {
        return config('game.forge.slots');
    }

    /** @return array<string, array<string, mixed>> */
    public static function forgeQualities(): array
    {
        return config('game.forge.qualities');
    }

    /** @return array<string, mixed> */
    public static function forgeQuality(string $quality): array
    {
        $definition = config("game.forge.qualities.{$quality}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown quality [{$quality}].");
        }

        return $definition;
    }

    /** @return list<string> */
    public static function materialFamilies(): array
    {
        return config('game.forge.materials');
    }

    /** @return array<string, array<string, mixed>> */
    public static function forgeSets(): array
    {
        return config('game.forge.sets');
    }

    /** @return array<string, mixed> */
    public static function forgeSet(string $setKey): array
    {
        $definition = config("game.forge.sets.{$setKey}");

        if (! is_array($definition)) {
            throw new \InvalidArgumentException("Unknown set [{$setKey}].");
        }

        return $definition;
    }

    /** @return array<string, mixed> */
    public static function gemsConfig(): array
    {
        return config('game.gems');
    }

    /** @return array<string, mixed> */
    public static function emirSkillsConfig(): array
    {
        return config('game.emir_skills');
    }

    /** @return array<string, mixed> */
    public static function battleConfig(): array
    {
        return config('game.battle');
    }

    /** @return array<string, mixed> */
    public static function allianceConfig(): array
    {
        return config('game.alliance');
    }

    /** @return array<string, mixed> */
    public static function eventsConfig(): array
    {
        return config('game.events');
    }

    /** @return array<string, mixed> */
    public static function petsConfig(): array
    {
        return config('game.pets');
    }

    /** @return array<string, mixed> */
    public static function shopConfig(): array
    {
        return config('game.shop');
    }

    /** @return array<string, mixed> */
    public static function antiCheatConfig(): array
    {
        return config('game.anti_cheat');
    }

    /** @return array<string, mixed> */
    public static function tutorialConfig(): array
    {
        return config('game.tutorial');
    }

    /** @return array<string, mixed> */
    public static function moderationConfig(): array
    {
        return config('game.moderation');
    }

    /** @return array<string, mixed> */
    public static function settingsConfig(): array
    {
        return config('game.settings');
    }

    /** @return array<string, mixed> */
    public static function mailConfig(): array
    {
        return config('game.mail');
    }

    /** @return array<string, mixed> */
    public static function chatConfig(): array
    {
        return config('game.chat');
    }

    /** @return array<string, mixed> */
    public static function itemsConfig(): array
    {
        return config('game.items');
    }

    /** @return array<string, mixed> */
    public static function rankingsConfig(): array
    {
        return config('game.rankings');
    }

    /** @return array<string, mixed> */
    public static function rallyConfig(): array
    {
        return config('game.rally');
    }
}
