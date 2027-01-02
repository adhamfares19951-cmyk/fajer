<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Models\City;

/**
 * The single bonus pipeline for the entire game (CLAUDE.md §3.4 & §17).
 *
 * Every stat bonus from every source passes through here so per-source caps
 * and the global cap per stat are always enforced consistently.
 */
class BonusResolver
{
    /**
     * One resolved map per city instance and context, for as long as that instance lives.
     *
     * The city payload asks for a single stat dozens of times (one per building, one per catalog
     * entry, one per research node, one per troop type), and every ask used to re-read the research,
     * the heroes, the gear, the gems, the pets, the titles and the alliance tech. A new city needed
     * 537 queries for one screen. The map depends only on the rows behind that city instance, and a
     * payload is always rendered from a fresh instance (CityController::present() calls fresh()), so
     * caching against the instance keeps every value identical while reading those rows once.
     *
     * The keys are held weakly, so an instance that goes out of scope takes its entry with it: no
     * stale bonus can outlive the object it was read from.
     *
     * @var \WeakMap<City, array<string, array<string, float>>>|null
     */
    private static ?\WeakMap $resolved = null;

    /**
     * Resolve all active bonuses for a city, applying per-source and global caps.
     *
     * @param  array<string, mixed>  $context  Optional context (e.g. hero_id for march-scoped bonuses).
     * @return array<string, float> stat_key => capped bonus fraction (e.g. 0.15 = +15%)
     */
    public function all(City $city, array $context = []): array
    {
        $slot = $context === [] ? '' : json_encode($context);
        if ($slot === false) {
            return $this->aggregate($this->collectBySource($city, $context));
        }

        self::$resolved ??= new \WeakMap();
        $perCity = self::$resolved[$city] ?? [];

        if (! array_key_exists($slot, $perCity)) {
            $perCity[$slot] = $this->aggregate($this->collectBySource($city, $context));
            self::$resolved[$city] = $perCity;
        }

        return $perCity[$slot];
    }

    /** Resolve a single stat bonus for a city. */
    public function forStat(City $city, string $stat, array $context = []): float
    {
        return $this->all($city, $context)[$stat] ?? 0.0;
    }

    /**
     * Capture a frozen bonus snapshot for a TimedAction at the moment it starts.
     *
     * @param  list<string>  $stats
     * @param  array<string, mixed>  $context
     * @return array<string, float>
     */
    public function snapshot(City $city, array $stats, array $context = []): array
    {
        $resolved = $this->all($city, $context);
        $snap = [];

        foreach ($stats as $stat) {
            $snap[$stat] = round($resolved[$stat] ?? 0.0, 4);
        }

        return $snap;
    }

    /**
     * Read-only per-source raw (uncapped) bonus map for inspection/UI breakdown.
     *
     * @param  array<string, mixed>  $context
     * @return array<string, array<string, float>>
     */
    public function breakdown(City $city, array $context = []): array
    {
        return $this->collectBySource($city, $context);
    }

    /** Per-source cap fraction for a single bonus source. */
    public function sourceCap(string $source): float
    {
        $sourceCaps = GameConfig::bonusSourceCaps();
        $globalCap = GameConfig::bonusGlobalCap();

        return (float) ($sourceCaps[$source] ?? $globalCap);
    }

    /** Clamp a raw source value to [0, sourceCap($source)] — single source of truth shared with breakdown UI. */
    public function clampSourceValue(string $source, float $value): float
    {
        return min($this->sourceCap($source), max(0.0, $value));
    }

    /**
     * Pure aggregation: clamps each source to its cap, sums across sources,
     * and clamps each stat total to the global cap.
     *
     * @param  array<string, array<string, float>>  $bySource  source => [stat => raw_value]
     * @return array<string, float> stat => final capped value
     */
    public function aggregate(array $bySource): array
    {
        $globalCap = GameConfig::bonusGlobalCap();
        $totals = [];

        foreach ($bySource as $source => $stats) {
            foreach ($stats as $stat => $value) {
                $clamped = $this->clampSourceValue($source, (float) $value);
                if ($clamped <= 0.0) {
                    continue;
                }

                $totals[$stat] = ($totals[$stat] ?? 0.0) + $clamped;
            }
        }

        foreach ($totals as $stat => $sum) {
            $totals[$stat] = round(min($globalCap, $sum), 4);
        }

        return $totals;
    }

    /** Reduce a duration in seconds using a speed bonus fraction (e.g. 0.25 => base / 1.25). */
    public function applySpeed(int $baseSeconds, float $speedBonus): int
    {
        $factor = 1.0 + max(0.0, $speedBonus);

        return max(1, (int) ceil($baseSeconds / $factor));
    }

    /** Increase a base value by a bonus fraction (e.g. 0.20 => base * 1.20). */
    public function applyMultiplier(float $base, float $bonus): float
    {
        return $base * (1.0 + max(0.0, $bonus));
    }

    /**
     * Collect raw (uncapped) bonuses from every source.
     * Future sources (heroes, emir gear, skills, pets, titles, buffs) return empty until implemented.
     *
     * @param  array<string, mixed>  $context
     * @return array<string, array<string, float>>
     */
    protected function collectBySource(City $city, array $context = []): array
    {
        return [
            'research' => $this->researchBonuses($city),
            'hero' => $this->heroBonuses($city, $context),
            'emir_gear' => $this->emirGearBonuses($city),
            'emir_skills' => $this->emirSkillBonuses($city),
            'pets' => $this->petBonuses($city),
            'titles' => $this->titleBonuses($city),
            'buffs' => $this->buffBonuses($city),
            'alliance' => $this->allianceBonuses($city),
            'camp' => $this->campBonuses($city, $context),
        ];
    }

    /** @return array<string, float> */
    protected function researchBonuses(City $city): array
    {
        $techs = GameConfig::researchTechs();
        $totals = [];

        foreach ($city->research()->get() as $row) {
            if ($row->level <= 0 || ! isset($techs[$row->tech_key])) {
                continue;
            }

            foreach ($techs[$row->tech_key]['effects'] ?? [] as $stat => $perLevel) {
                $totals[$stat] = ($totals[$stat] ?? 0.0) + ($row->level * (float) $perLevel);
            }
        }

        return $totals;
    }

    /** @return array<string, float> */
    protected function heroBonuses(City $city, array $context = []): array
    {
        return app(HeroService::class)->bonusesFor($city, $context);
    }

    /** @return array<string, float> */
    protected function emirGearBonuses(City $city): array
    {
        $gear = app(EmirService::class)->gearBonusesFor($city);
        $gems = app(GemService::class)->equippedGemBonuses($city);

        foreach ($gems as $stat => $val) {
            $gear[$stat] = ($gear[$stat] ?? 0.0) + $val;
        }

        return $gear;
    }

    /** @return array<string, float> */
    protected function emirSkillBonuses(City $city): array
    {
        return app(EmirSkillService::class)->passiveBonusesFor($city);
    }

    /** @return array<string, float> */
    protected function petBonuses(City $city): array
    {
        return app(PetHuntService::class)->petBonusesFor($city);
    }

    /** @return array<string, float> */
    protected function titleBonuses(City $city): array
    {
        return app(EventService::class)->titleBonusesFor($city);
    }

    /** @return array<string, float> */
    protected function buffBonuses(City $city): array
    {
        return app(EmirSkillService::class)->activeBuffBonusesFor($city);
    }

    /** @return array<string, float> */
    protected function allianceBonuses(City $city): array
    {
        return app(AllianceService::class)->techBonusesFor($city);
    }

    /**
     * Per-camp training speed bonus (+1% per camp level, up to +25%, for its OWN troop type only).
     * Never grants attack, defense, or HP.
     *
     * @param  array<string, mixed>  $context
     * @return array<string, float>
     */
    protected function campBonuses(City $city, array $context = []): array
    {
        $troopType = $context['troop_type'] ?? null;
        if (! is_string($troopType) || ! in_array($troopType, GameConfig::troopTypes(), true)) {
            return [];
        }

        $campType = GameConfig::campTypeForTroop($troopType);
        $level = (int) ($city->buildings()->where('type', $campType)->value('level') ?? 0);
        if ($level <= 0) {
            return [];
        }

        return [
            'training_speed' => round($level * GameConfig::campTrainingSpeedPerLevel(), 4),
        ];
    }
}
