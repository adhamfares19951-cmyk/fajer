<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Services\BuildingService;
use App\Game\Services\ResearchService;
use Illuminate\Console\Command;

/**
 * Night 1 / stage 6: a read-only 365-day growth simulation for three player
 * styles. It never writes to the database and never changes a game rule; every
 * number comes from the same config and formulas the game itself uses.
 */
class SimulateGrowth extends Command
{
    protected $signature = 'game:simulate-growth
        {--days=365 : Days to simulate}
        {--markdown : Print the whole report as markdown}';

    protected $description = 'Read-only growth simulation for normal, active and spender players (night 1, stage 6)';

    /** Assumptions, not game rules: how each style plays one day. */
    private const PROFILES = [
        // camps / camp_level: how many Big Raider Camps a style clears per day, and at what level.
        // Books are never sold, so this is play time, not money.
        'normal' => ['label' => 'عادي / normal', 'entries' => 2, 'builder' => 0.45, 'research' => 0.45, 'map_hours' => 4, 'gold_speedups' => 0, 'camps' => 2, 'camp_level' => 2],
        'active' => ['label' => 'نشيط / active', 'entries' => 6, 'builder' => 0.85, 'research' => 0.85, 'map_hours' => 16, 'gold_speedups' => 0, 'camps' => 5, 'camp_level' => 3],
        'spender' => ['label' => 'دافع / spender', 'entries' => 8, 'builder' => 0.97, 'research' => 0.97, 'map_hours' => 24, 'gold_speedups' => 1000, 'camps' => 5, 'camp_level' => 4],
    ];

    private const MILESTONES = [1, 3, 7, 14, 30, 60, 90, 180, 365];

    /** Share of one day's production spent on troops. */
    private const TROOP_SHARE = 0.35;

    /** One map hour yields one hour of the player's own production of each resource. */
    private const MAP_YIELD_FACTOR = 1.0;

    /** Gold spent on speedups buys this many builder seconds per gold (1 gold = 1 minute). */
    private const SECONDS_PER_GOLD = 60;

    public function handle(BuildingService $buildings, ResearchService $research): int
    {
        $days = max(1, (int) $this->option('days'));
        $markdown = (bool) $this->option('markdown');

        $results = [];
        foreach (self::PROFILES as $key => $profile) {
            $results[$key] = $this->simulate($profile, $days, $buildings, $research);

            // The hero question needs a longer horizon than the milestone table.
            $long = $this->simulate($profile, 1000, $buildings, $research);
            $results[$key]['hero_days'] = $long['hero_days'];
            $results[$key]['hero_days_five'] = $this->simulate($profile, 1000, $buildings, $research, 5)['hero_days'];
            $results[$key]['capped_days'] = $long['capped_days'];
        }

        $lines = $this->report($results, $days);

        if ($markdown) {
            foreach ($lines as $line) {
                $this->line($line);
            }

            return self::SUCCESS;
        }

        $this->table(
            ['day', 'style', 'palace', 'building power', 'troops', 'tier', 'hero', 'research', 'first bottleneck'],
            $this->flatRows($results),
        );

        return self::SUCCESS;
    }

    /** @param array<string, mixed> $profile */
    private function simulate(array $profile, int $days, BuildingService $buildings, ResearchService $research, int $heroCount = 1): array
    {
        $resources = GameConfig::startingResources();
        $levels = [];
        foreach (GameConfig::buildingTypes() as $type) {
            $levels[$type] = 0;
        }
        foreach (GameConfig::startingBuildings() as $row) {
            $levels[$row[0]] = (int) $row[2];
        }

        $researchLevels = [];
        foreach (array_keys(GameConfig::researchTechs()) as $tech) {
            $researchLevels[$tech] = 0;
        }

        $troops = 0;
        $heroLevel = 1;
        $heroXp = 0;
        $booksPerDay = $this->booksXpPerDay($profile);
        $heroDays = [];      // level => day it was reached (first hero)
        $cappedDays = 0;     // days where xp was ready but the Hero Hall was the block
        $builderCarry = 0.0;
        $researchCarry = 0.0;
        $shortCounts = [];
        $rows = [];

        for ($day = 1; $day <= $days; $day++) {
            $gain = array_fill_keys(GameConfig::resourceTypes(), 0.0);

            foreach (GameConfig::producers() as $type => $resource) {
                $level = $levels[$type] ?? 0;
                if ($level <= 0) {
                    continue;
                }
                $multiplier = (float) (GameConfig::building($type)['production_multiplier'] ?? 1.0);
                $perHour = Formulas::productionPerHour($level, GameConfig::productionBase(), GameConfig::productionGrowth()) * $multiplier;
                $gain[$resource] += $perHour * 24;
            }

            foreach ($gain as $resource => $amount) {
                $gain[$resource] += $amount * (self::MAP_YIELD_FACTOR * $profile['map_hours'] / 24);
            }

            foreach ($gain as $resource => $amount) {
                $resources[$resource] = ($resources[$resource] ?? 0) + $amount;
            }

            $builderCarry += GameConfig::builderQueues($levels['palace'] ?? 0) * 86400 * $profile['builder']
                + $profile['gold_speedups'] * self::SECONDS_PER_GOLD;

            $guard = 0;
            while ($guard++ < 60) {
                $applied = false;
                foreach ($this->upgradeCandidates($levels) as [$type, $toLevel]) {
                    $seconds = $buildings->secondsFor($type, $toLevel);
                    if ($builderCarry < $seconds) {
                        continue;
                    }
                    $cost = $buildings->costFor($type, $toLevel);
                    $short = $this->shortResource($resources, $cost);
                    if ($short !== null) {
                        $shortCounts[$short] = ($shortCounts[$short] ?? 0) + 1;
                        continue;
                    }
                    $this->pay($resources, $cost);
                    $levels[$type] = $toLevel;
                    $builderCarry -= $seconds;
                    $applied = true;
                    break;
                }
                if (! $applied) {
                    break;
                }
            }

            $researchCarry += 86400 * $profile['research'] * GameConfig::researchQueues();
            $tech = $this->nextResearch($researchLevels, $levels['house_of_wisdom'] ?? 0);
            if ($tech !== null) {
                $toLevel = $researchLevels[$tech] + 1;
                $seconds = $research->secondsFor($tech, $toLevel);
                if ($researchCarry >= $seconds) {
                    $cost = $research->costFor($tech, $toLevel);
                    if ($this->shortResource($resources, $cost) === null) {
                        $this->pay($resources, $cost);
                        $researchLevels[$tech] = $toLevel;
                        $researchCarry -= $seconds;
                    }
                }
            }

            $topTier = max(1, GameConfig::topTierForCampLevel($this->campLevel($levels)));
            $tierDef = GameConfig::troopTier($topTier);
            $unitCost = [];
            foreach (GameConfig::troop('infantry')['base_cost'] as $resource => $base) {
                $unitCost[$resource] = (float) $base * (float) $tierDef['cost_mult'];
            }
            $budget = [];
            foreach ($gain as $resource => $amount) {
                $budget[$resource] = $amount * self::TROOP_SHARE;
            }
            $units = $this->affordableUnits($budget, $unitCost);
            if ($units > 0) {
                foreach ($unitCost as $resource => $unit) {
                    $resources[$resource] = max(0.0, ($resources[$resource] ?? 0) - $units * $unit);
                }
                $troops += $units;
            }

            // Night 2, stage 8: hero levels come from dinar AND the camp books, and stop at the
            // hall's own cap (level_cap_by_hall).
            $heroXp += intdiv($booksPerDay, max(1, $heroCount));
            $heroCap = GameConfig::heroLevelCapForHall($levels['hero_hall'] ?? 0);
            $guard = 0;
            while ($heroLevel < $heroCap && $guard++ < 500) {
                $cost = $this->heroLevelUpCost($heroLevel);
                if ($heroXp >= $cost) {
                    $heroXp -= $cost;
                } elseif (($resources['dinar'] ?? 0) >= $cost - $heroXp) {
                    $resources['dinar'] -= $cost - $heroXp;
                    $heroXp = 0;
                } else {
                    break;
                }
                $heroLevel++;
                $heroDays[$heroLevel] = $heroDays[$heroLevel] ?? $day;
            }
            if ($heroLevel >= $heroCap && $heroCap < 100) {
                $need = $this->heroLevelUpCost($heroLevel);
                if ($heroXp >= $need) {
                    $cappedDays++;
                }
            }

            if (in_array($day, self::MILESTONES, true)) {
                $rows[$day] = [
                    'palace' => $levels['palace'] ?? 0,
                    'power' => $this->buildingPower($levels),
                    'power_buildings' => $this->buildingPower($levels),
                    'power_troops' => (int) floor($troops * (float) (GameConfig::powerConfig()['troop_tier_power'][$topTier] ?? 0)),
                    'power_heroes' => $this->heroDisplayedPower($heroLevel),
                    'power_research' => $this->researchDisplayedPower($researchLevels),
                    'troops' => $troops,
                    'tier' => $topTier,
                    'hero' => $heroLevel,
                    'research' => array_sum($researchLevels),
                    'bottleneck' => $this->topShort($shortCounts),
                ];
            }
        }

        return ['rows' => $rows, 'hero_days' => $heroDays, 'capped_days' => $cappedDays, 'books_per_day' => $booksPerDay];
    }

    /**
     * Displayed power of one hero at a given level and one star, from config/game/power.php.
     * The old base term is left out on purpose: it is a rounding error next to the new one.
     */
    private function heroDisplayedPower(int $level): int
    {
        $power = GameConfig::powerConfig();
        $rarity = 'legendary';

        return (int) round(
            (float) ($power['hero_full_power'][$rarity] ?? 0)
            * (($level / 100) ** 4)
            * (float) ($power['hero_star_power'][1] ?? 0),
        );
    }

    /** @param array<string, int> $researchLevels */
    private function researchDisplayedPower(array $researchLevels): int
    {
        $techs = GameConfig::researchTechs();
        $total = 0;
        foreach ($researchLevels as $tech => $level) {
            if ($level <= 0 || ! isset($techs[$tech])) {
                continue;
            }
            $total += Formulas::power((float) ($techs[$tech]['base_power'] ?? 0), (int) $level);
        }

        return $total;
    }

    /**
     * Experience the camp books give one hero in a day: the rally loot for the profile's camp
     * level, times the camps it clears, times the xp each book carries.
     *
     * @param  array<string, mixed>  $profile
     */
    private function booksXpPerDay(array $profile): int
    {
        $level = (int) ($profile['camp_level'] ?? 0);
        $camps = (int) ($profile['camps'] ?? 0);
        if ($level <= 0 || $camps <= 0) {
            return 0;
        }

        // The camp loot lives under big_raider_camp, not at the top of rally.php.
        $camp = GameConfig::rallyConfig()['big_raider_camp'] ?? [];
        $reward = $camp['rewards_by_level'][$level] ?? null;
        if (! is_array($reward)) {
            return 0;
        }

        $xp = 0;
        foreach (($reward['items'] ?? []) as $row) {
            $item = GameConfig::itemsConfig()['catalog'][(string) ($row['item_key'] ?? '')] ?? [];
            $xp += (int) ($item['hero_xp'] ?? 0) * (int) ($row['quantity'] ?? 0);
        }

        return $xp * $camps;
    }

    /**
     * Palace first, then every other unlocked building from the lowest level up,
     * so one unaffordable step never freezes the whole city.
     *
     * @param array<string, int> $levels
     * @return list<array{0: string, 1: int}>
     */
    private function upgradeCandidates(array $levels): array
    {
        $palace = $levels['palace'] ?? 0;
        $out = [];

        // Night 2, stage 8: the same rules the server enforces. The palace level needs its
        // required buildings first (BuildingService::requiredBuildingsFor), and every other
        // building needs a palace at least as high as its next level (palaceNeededFor).
        if ($palace < (int) GameConfig::building('palace')['max']) {
            $to = $palace + 1;
            $ready = true;
            foreach (GameConfig::palaceRequiredBuildings($to) as $reqType => $reqLevel) {
                $need = (int) $reqLevel;
                if ($reqType === 'any_camp') {
                    $best = 0;
                    foreach (GameConfig::campTypes() as $campType) {
                        $best = max($best, (int) ($levels[$campType] ?? 0));
                    }
                    if ($best < $need) {
                        $ready = false;
                        break;
                    }
                    continue;
                }
                if (($levels[$reqType] ?? 0) < $need) {
                    $ready = false;
                    break;
                }
            }
            if ($ready) {
                $out[] = ['palace', $to];
            }
        }

        $others = [];
        foreach (GameConfig::buildingTypes() as $type) {
            if ($type === 'palace') {
                continue;
            }
            $definition = GameConfig::building($type);
            $level = $levels[$type] ?? 0;
            $unlock = (int) ($definition['unlock'] ?? 0);
            if ($unlock > $palace || $level >= (int) $definition['max']) {
                continue;
            }
            if ($level + 1 > 1 && $palace < $level + 1) {
                continue;
            }
            $others[] = [$level, (string) $type];
        }

        sort($others);

        foreach ($others as [$level, $type]) {
            $out[] = [$type, $level + 1];
        }

        return $out;
    }

    /** @param array<string, int> $researchLevels */
    private function nextResearch(array $researchLevels, int $houseLevel): ?string
    {
        foreach (GameConfig::researchTechs() as $tech => $definition) {
            if ((int) ($definition['house_level'] ?? 0) > $houseLevel) {
                continue;
            }
            if (($researchLevels[$tech] ?? 0) < (int) ($definition['max'] ?? 0)) {
                return (string) $tech;
            }
        }

        return null;
    }

    /** @param array<string, int> $levels */
    private function campLevel(array $levels): int
    {
        $best = 0;
        foreach (GameConfig::campTypes() as $type) {
            $best = max($best, $levels[$type] ?? 0);
        }

        return $best;
    }

    /** @param array<string, int> $levels */
    private function buildingPower(array $levels): int
    {
        $total = 0;
        foreach ($levels as $type => $level) {
            if ($level > 0) {
                $total += GameConfig::buildingPower((string) $type, (int) $level);
            }
        }

        return $total;
    }

    /** @param array<string, float> $resources @param array<string, float|int> $cost */
    private function shortResource(array $resources, array $cost): ?string
    {
        foreach ($cost as $resource => $amount) {
            if ($amount <= 0) {
                continue;
            }
            if (($resources[$resource] ?? 0) < $amount) {
                return (string) $resource;
            }
        }

        return null;
    }

    /** @param array<string, float> $resources @param array<string, float|int> $cost */
    private function pay(array &$resources, array $cost): void
    {
        foreach ($cost as $resource => $amount) {
            $resources[$resource] = max(0.0, ($resources[$resource] ?? 0) - (float) $amount);
        }
    }

    /** @param array<string, float> $budget @param array<string, float> $unitCost */
    private function affordableUnits(array $budget, array $unitCost): int
    {
        $units = null;
        foreach ($unitCost as $resource => $unit) {
            if ($unit <= 0) {
                continue;
            }
            $possible = (int) floor(($budget[$resource] ?? 0.0) / $unit);
            $units = $units === null ? $possible : min($units, $possible);
        }

        return max(0, (int) $units);
    }

    private function heroLevelUpCost(int $currentLevel): int
    {
        $cfg = GameConfig::heroesConfig();

        return (int) round((int) $cfg['level_up_dinar_base'] * ((float) $cfg['level_up_dinar_growth'] ** max(0, $currentLevel - 1)));
    }

    /** @param array<string, int> $counts */
    private function topShort(array $counts): string
    {
        if ($counts === []) {
            return '-';
        }
        arsort($counts);

        return (string) array_key_first($counts);
    }

    /** @param array<string, array<int, array<string, mixed>>> $results */
    private function flatRows(array $results): array
    {
        $rows = [];
        foreach ($results as $key => $milestones) {
            foreach (($milestones['rows'] ?? []) as $day => $row) {
                $rows[] = [
                    $day,
                    $key,
                    $row['palace'],
                    number_format($row['power_buildings'] ?? $row['power']),
                    number_format($row['power_troops'] ?? 0),
                    number_format($row['power_heroes'] ?? 0),
                    number_format($row['power_research'] ?? 0),
                    number_format(
                        (int) ($row['power_buildings'] ?? $row['power'])
                        + (int) ($row['power_troops'] ?? 0)
                        + (int) ($row['power_heroes'] ?? 0)
                        + (int) ($row['power_research'] ?? 0),
                    ),
                    number_format($row['troops']),
                    'T'.$row['tier'],
                    $row['hero'],
                    $row['research'],
                    $row['bottleneck'],
                ];
            }
        }

        return $rows;
    }

    /** @param array<string, array<int, array<string, mixed>>> $results */
    private function report(array $results, int $days): array
    {
        $lines = [];
        $lines[] = '# Growth simulation ('.$days.' days)';
        $lines[] = '';
        $lines[] = 'Read-only: `php artisan game:simulate-growth --markdown`. No database writes, no rule changes.';
        $lines[] = '';
        $lines[] = '## Assumptions (constants in the command, not game rules)';
        foreach (self::PROFILES as $profile) {
            $lines[] = '- '.$profile['label'].': entries/day '.$profile['entries']
                .', builder duty '.($profile['builder'] * 100).'%'
                .', research duty '.($profile['research'] * 100).'%'
                .', map hours/day '.$profile['map_hours']
                .', gold speedups/day '.$profile['gold_speedups']
                .', camps/day '.$profile['camps'].' (level '.$profile['camp_level'].')';
        }
        $lines[] = '- Troop share of daily production: '.(self::TROOP_SHARE * 100).'%.';
        $lines[] = '- One map hour yields one hour of own production (x'.self::MAP_YIELD_FACTOR.').';
        $lines[] = '- Gold buys builder seconds at '.self::SECONDS_PER_GOLD.' seconds per gold.';
        $lines[] = '';
        $lines[] = '## Where each style stands';
        $lines[] = '';
        $lines[] = 'Power by source. Buildings, troops, heroes and research are simulated; the emir and';
        $lines[] = 'pets are not in this model yet, so they are missing from the total on purpose.';
        $lines[] = '';
        $lines[] = '| day | style | palace | buildings | troops | heroes | research | total (4 sources) | soldiers | tier | hero level | research levels | first bottleneck |';
        $lines[] = '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |';
        foreach ($this->flatRows($results) as $row) {
            $lines[] = '| '.implode(' | ', $row).' |';
        }
        $lines[] = '';
        $lines[] = '## Hero levels: dinar plus camp books (night 2)';
        $lines[] = '';
        $lines[] = 'Levels stop at the Hero Hall cap (`level_cap_by_hall`). Books are never sold, so the';
        $lines[] = 'camp count is play time, not money.';
        $lines[] = '';
        $lines[] = '| style | book xp/day | one hero: day 50 | day 80 | day 100 | five heroes: day 100 | what blocks it |';
        $lines[] = '| --- | --- | --- | --- | --- | --- | --- |';
        foreach ($results as $key => $milestones) {
            $one = $milestones['hero_days'] ?? [];
            $five = $milestones['hero_days_five'] ?? [];
            $lines[] = '| '.self::PROFILES[$key]['label']
                .' | '.number_format((int) ($milestones['books_per_day'] ?? 0))
                .' | '.($one[50] ?? '>'.$days)
                .' | '.($one[80] ?? '>'.$days)
                .' | '.($one[100] ?? '>'.$days)
                .' | '.($five[100] ?? '>'.$days)
                .' | '.((int) ($milestones['capped_days'] ?? 0) > 0 ? 'Hero Hall cap' : 'experience')
                .' |';
        }
        $lines[] = '';
        $lines[] = '## Suggested curves (arithmetic only, nothing applied)';
        $lines[] = '';
        foreach ($this->suggestionLines() as $line) {
            $lines[] = $line;
        }

        return $lines;
    }

    /**
     * Night 2, stage 8: every number here is read from config, not typed in twice.
     * Nothing is applied; this is the proposal the report carries.
     */
    private function suggestionLines(): array
    {
        $lines = [];
        $power = GameConfig::powerConfig();
        $heroCfg = GameConfig::heroesConfig();
        $base = (int) $heroCfg['level_up_dinar_base'];

        $sum = static function (float $growth, int $toLevel) use ($base): int {
            $total = 0;
            for ($level = 2; $level <= $toLevel; $level++) {
                $total += (int) round($base * ($growth ** ($level - 1)));
            }

            return $total;
        };

        $lines[] = '### 1. Hero level 100 (dinar only, no books)';
        $lines[] = '';
        $lines[] = '| growth per level | total dinar to 50 | total dinar to 100 |';
        $lines[] = '| --- | --- | --- |';
        foreach ([1.10, 1.11, 1.12] as $growth) {
            $lines[] = '| '.$growth.' | '.number_format($sum($growth, 50)).' | '.number_format($sum($growth, 100)).' |';
        }
        $lines[] = '';

        $lines[] = '### 2. Hero power for 26 heroes (config/game/power.php)';
        $lines[] = '';
        $lines[] = 'One hero at five stars, by rarity, at four levels; the last column is the whole roster.';
        $lines[] = '';
        $lines[] = '| level | legendary | rare | common | 26 heroes at 5 stars |';
        $lines[] = '| --- | --- | --- | --- | --- |';
        $counts = ['legendary' => 0, 'rare' => 0, 'common' => 0];
        foreach (array_keys(GameConfig::heroRoster()) as $key) {
            $rarity = (string) (GameConfig::heroDef($key)['rarity'] ?? 'common');
            $counts[$rarity] = ($counts[$rarity] ?? 0) + 1;
        }
        foreach ([10, 25, 50, 75, 100] as $level) {
            $factor = (($level / 100) ** 4) * $power['hero_star_power'][5];
            $row = [];
            $total = 0;
            foreach (['legendary', 'rare', 'common'] as $rarity) {
                $one = (int) round($power['hero_full_power'][$rarity] * $factor);
                $row[$rarity] = $one;
                $total += $one * ($counts[$rarity] ?? 0);
            }
            $lines[] = '| '.$level.' | '.number_format($row['legendary']).' | '.number_format($row['rare'])
                .' | '.number_format($row['common']).' | '.number_format($total).' |';
        }
        $lines[] = '';

        // Research: find the multiplier that lands the 20 extra levels on 54,000,000.
        $lines[] = '### 3. Research power: a curve that actually reaches 54,000,000';
        $lines[] = '';
        $techs = GameConfig::researchTechs();
        $basePower = 0;
        foreach ($techs as $tech) {
            $basePower += (int) ($tech['base_power'] ?? 0);
        }
        $target = (int) round($power['target_total'] * $power['target_shares']['research']);
        $growth = 1.35;
        $levels = 10;
        $series = 0.0;
        for ($n = 1; $n <= $levels; $n++) {
            $series += $growth ** ($n - 1);
        }
        $k = (int) round($target / ($basePower * $series));
        $lines[] = '- '.count($techs).' techs, base power sum '.number_format($basePower).'.';
        $lines[] = '- Proposal: the 10 extra levels of each tech are worth base_power × '.$k.' × '.$growth.'^(n-1).';
        $lines[] = '- That lands the stage on '.number_format((int) round($basePower * $k * $series)).' (target '.number_format($target).').';
        $lines[] = '';
        $lines[] = '| extra level | added by all 20 techs | running total | one tech with base 25 |';
        $lines[] = '| --- | --- | --- | --- |';
        $running = 0.0;
        for ($n = 1; $n <= $levels; $n++) {
            $added = $basePower * $k * ($growth ** ($n - 1));
            $running += $added;
            $lines[] = '| '.$n.' | '.number_format((int) round($added)).' | '.number_format((int) round($running))
                .' | '.number_format((int) round(25 * $k * ($growth ** ($n - 1)))).' |';
        }
        $lines[] = '';

        $lines[] = '### 4. Troop power (config/game/power.php troop_tier_power)';
        $lines[] = '';
        $lines[] = '| tier | today (troops.php) | displayed (power.php) |';
        $lines[] = '| --- | --- | --- |';
        foreach (GameConfig::troopTiers() as $tier => $definition) {
            $lines[] = '| T'.$tier.' | '.$definition['power'].' | '.($power['troop_tier_power'][$tier] ?? '-').' |';
        }
        $lines[] = '';

        $lines[] = '### 5. Emir and gear (config/game/power.php and forge.php)';
        $lines[] = '';
        $lines[] = '- Emir level: '.$power['emir_power_cube'].' × (level³ − 1) = '
            .number_format($power['emir_power_cube'] * ((100 ** 3) - 1)).' at level 100.';
        $qualities = ['grey', 'green', 'blue', 'purple', 'gold', 'red'];
        $slots = ['head', 'chest', 'weapon', 'gloves', 'boots', 'accessory'];
        $lines[] = '- Gear: '.count($slots).' slots, eight pieces when the two accessory slots are both filled.';
        $lines[] = '- One piece per quality: '
            .implode(', ', array_map(
                fn (string $q) => $q.' '.(int) GameConfig::forgeQuality($q)['power'],
                $qualities,
            )).'.';
        $lines[] = '- Eight red pieces = '.number_format(8 * (int) GameConfig::forgeQuality('red')['power']).'.';
        $lines[] = '';

        $lines[] = '### 6. Target mix at completion';
        $lines[] = '';
        $lines[] = '| source | target share | target power |';
        $lines[] = '| --- | --- | --- |';
        foreach ($power['target_shares'] as $source => $share) {
            $lines[] = '| '.$source.' | '.($share * 100).'% | '.number_format((int) round($share * $power['target_total'])).' |';
        }

        return $lines;
    }
}
