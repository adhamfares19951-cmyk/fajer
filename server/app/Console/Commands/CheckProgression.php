<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Services\TroopService;
use Illuminate\Console\Command;

/**
 * Sanity-checks game progression numbers, caps, zero-P2W shop/banner invariants,
 * F2P monthly summon rate simulation, and compliance rules before release (CLAUDE.md §19c).
 */
class CheckProgression extends Command
{
    protected $signature = 'game:progression';

    protected $description = 'Verify game config caps, economy invariants, zero-P2W summon rules, F2P monthly pulls, and anti-cheat policy';

    /** Keys forbidden anywhere inside paid shop products or VIP perks (direct or nested in chests). */
    private const FORBIDDEN_PAID_HERO_KEYS = [
        'summon_seal',
        'summon_seals',
        'hero',
        'heroes',
        'hero_shard',
        'hero_shards',
        'universal_shard',
        'universal_shards',
        'recruit_ticket',
    ];

    public function handle(): int
    {
        $errors = [];

        $caps = GameConfig::bonusSourceCaps();
        $globalCap = GameConfig::bonusGlobalCap();
        if ($globalCap > 1.0) {
            $errors[] = "Global bonus cap ({$globalCap}) exceeds 1.00.";
        }
        if (($caps['pets'] ?? 0) > 0.10) {
            $errors[] = 'Pets cap exceeds 10%.';
        }
        if (($caps['titles'] ?? 0) > 0.10) {
            $errors[] = 'Titles cap exceeds 10%.';
        }

        // Verify VIP has zero combat stats, zero extra hunt arrows, and zero hero/seal items.
        $forbiddenVipKeys = array_merge(
            ['all_attack', 'all_defense', 'infantry_attack', 'archer_attack', 'cavalry_attack', 'extra_daily_arrows'],
            self::FORBIDDEN_PAID_HERO_KEYS,
        );
        foreach (GameConfig::shopConfig()['vip']['levels'] ?? [] as $lvl => $def) {
            foreach ($forbiddenVipKeys as $fk) {
                if ($this->arrayContainsKeyRecursive($def, $fk)) {
                    $errors[] = "VIP level {$lvl} contains forbidden non-comfort perk [{$fk}].";
                }
            }
        }

        // Verify NO shop product grants summon_seal, hero shards, heroes, or iron.
        foreach (GameConfig::shopConfig()['products'] ?? [] as $sku => $product) {
            foreach (array_merge(self::FORBIDDEN_PAID_HERO_KEYS, ['iron']) as $fk) {
                if ($this->arrayContainsKeyRecursive($product, $fk)) {
                    $errors[] = "Shop product [{$sku}] contains forbidden grant [{$fk}].";
                }
            }
        }

        // Verify hero banners accept summon_seal ONLY and never gold.
        foreach (GameConfig::heroBanners() as $bannerKey => $banner) {
            if (array_key_exists('gold_cost', $banner)) {
                $errors[] = "Hero banner [{$bannerKey}] must not have gold_cost (use seal_cost only).";
            }
            if ((int) ($banner['seal_cost'] ?? 0) <= 0) {
                $errors[] = "Hero banner [{$bannerKey}] must define a positive seal_cost.";
            }
        }

        // Verify fake billing is never enabled in production.
        if (app()->isProduction() && (GameConfig::shopConfig()['billing_mode'] ?? 'fake') === 'fake') {
            $errors[] = 'Fake billing mode is forbidden when APP_ENV=production.';
        }

        // Verify Gaza / shared-IP anti-cheat policy.
        if (GameConfig::antiCheatConfig()['enforce_by_ip'] ?? false) {
            $errors[] = 'Anti-cheat enforce_by_ip MUST remain false (shared-IP policy).';
        }

        // Verify Milestone 17 hero roster parity (±3%) and F2P ★5 gate (<= +25%, Legendary within ±15%).
        $star5Sim = self::simulateF2pTimeToFiveStars();
        foreach ($star5Sim['rarities'] as $rarity => $row) {
            if ($row['delta_pct'] > 25.0) {
                $errors[] = "F2P time-to-★5 for [{$rarity}] increased by {$row['delta_pct']}% (> 25% limit).";
            }
            if ($rarity === 'legendary' && abs($row['delta_pct']) > 15.0) {
                $errors[] = "F2P time-to-★5 for [legendary] shifted by {$row['delta_pct']}% (outside ±15% target).";
            }
        }
        $parity = self::checkArmyHeroPowerParity();
        foreach ($parity['errors'] as $pe) {
            $errors[] = $pe;
        }

        // Verify Batch 11 3-day starter quests are genuinely achievable for an F2P player in 72h.
        $starterCheck = self::checkThreeDayStarterQuests();
        foreach ($starterCheck['errors'] as $se) {
            $errors[] = $se;
        }

        if (! empty($errors)) {
            foreach ($errors as $e) {
                $this->error($e);
            }

            return self::FAILURE;
        }

        // F2P monthly summon simulation (30-day month, 4.286 weeks).
        $sim = self::simulateMonthlyF2pSummons();
        $this->info('Progression, VIP non-P2W, zero-paid-summons, caps, hero parity (±3%), F2P ★5 gate (<=+25%), and device-based anti-cheat checks passed.');
        $this->table(
            ['F2P Tier', 'Seals/Month', 'Seal Adv Pulls', 'Free Adv Pulls', 'Total Adv Pulls/Mo', 'Free Basic/Mo'],
            [
                ['Casual (50%)', $sim['casual']['seals'], $sim['casual']['seal_advanced_pulls'], $sim['free_advanced_pulls'], $sim['casual']['total_advanced_pulls'], $sim['free_basic_pulls']],
                ['Active (80%)', $sim['active']['seals'], $sim['active']['seal_advanced_pulls'], $sim['free_advanced_pulls'], $sim['active']['total_advanced_pulls'], $sim['free_basic_pulls']],
                ['Max (100%)', $sim['max']['seals'], $sim['max']['seal_advanced_pulls'], $sim['free_advanced_pulls'], $sim['max']['total_advanced_pulls'], $sim['free_basic_pulls']],
            ],
        );

        $starRows = [];
        foreach ($star5Sim['rarities'] as $rarity => $row) {
            $starRows[] = [
                ucfirst($rarity),
                $row['pre_m17_days'].' d',
                $row['post_m17_days'].' d',
                ($row['delta_pct'] >= 0 ? '+' : '').$row['delta_pct'].'%',
                $row['shards_per_month'].'/mo',
                $row['delta_pct'] <= 25.0 ? 'PASS' : 'FAIL',
            ];
        }
        $this->newLine();
        $this->info('F2P Active (80%) Time-to-★5 Comparison (Pre-M17 10 Heroes vs Post-M17 26 Heroes):');
        $this->table(
            ['Rarity', 'Pre-M17 (10 Heroes)', 'Post-M17 (26 Heroes)', 'Delta %', 'Shards/Mo', 'Gate (<=+25%)'],
            $starRows,
        );

        $this->newLine();
        $this->info('Batch 11 — 3-Day F2P Starter Quests Feasibility Check (72h window):');
        $this->table(
            ['Metric', 'Required (Day 3)', '3-Day F2P Estimate', 'Status'],
            $starterCheck['rows'],
        );

        $palaceSim = self::simulatePalaceProgression();
        $this->newLine();
        $this->info('Batch 22b — Palace Progression (1B vs Auto 2nd Builder from Palace 10, Active F2P +45% build speed):');
        $this->table(
            ['Palace', 'Before (1B Raw)', 'After 1B (Raw / F2P)', 'With 2nd@Lv10 (Raw / F2P)', 'Wheat d', 'Wood d', 'Stone d', 'Iron d', 'Bottleneck'],
            $palaceSim['rows'],
        );

        $lootSim = self::simulateLootTable();
        $this->newLine();
        $this->info('Batch 22a — Offline Loot Table (City Lv 5/10/15/20/25, 1d & 3d, 25% ratio / 25k attack cap):');
        $this->table(
            ['City Lv', 'WH Cap', 'Protected (Ratio)', '1d Prod (3 Farms)', '1d Lootable / 1-Atk', '3d Prod (3 Farms)', '3d Lootable / 1-Atk'],
            $lootSim['rows'],
        );

        return self::SUCCESS;
    }

    /**
     * Pure F2P 30-day hero summon simulation derived strictly from live game configs.
     *
     * @return array<string, mixed>
     */
    public static function simulateMonthlyF2pSummons(): array
    {
        $days = 30;
        $weeks = $days / 7.0;

        $banners = GameConfig::heroBanners();
        $advSealCost = max(1, (int) ($banners['advanced']['seal_cost'] ?? 5));
        $freeAdv = (int) floor(($days * 24) / max(1, (int) ($banners['advanced']['free_cooldown_hours'] ?? 72)));
        $freeBasic = (int) floor(($days * 24) / max(1, (int) ($banners['basic']['free_cooldown_hours'] ?? 24)));

        $events = GameConfig::eventsConfig();
        $dailyChestSeals = 0;
        foreach ($events['daily_chests'] ?? [] as $bundle) {
            $dailyChestSeals += (int) ($bundle['summon_seals'] ?? 0);
        }

        $signInWeeklySeals = 0;
        foreach ($events['sign_in_rewards'] ?? [] as $bundle) {
            $signInWeeklySeals += (int) ($bundle['summon_seals'] ?? 0);
        }

        $raceDailySeals = 0;
        foreach ($events['weekly_race']['milestones'] ?? [] as $bundle) {
            $raceDailySeals += (int) ($bundle['summon_seals'] ?? 0);
        }

        $allianceSealItem = GameConfig::allianceConfig()['shop']['summon_seal'] ?? null;
        $allianceWeeklyMax = $allianceSealItem !== null
            ? (int) ($allianceSealItem['count'] ?? 1) * (int) ($allianceSealItem['weekly_cap'] ?? 2)
            : 0;

        $huntSealItem = GameConfig::petsConfig()['shop']['summon_seal_pack'] ?? null;
        $huntWeeklyActive = $huntSealItem !== null ? (int) ($huntSealItem['reward']['summon_seals'] ?? 1) : 0; // ~1/week at 50 tokens when splitting with pet food/shards

        $computeTier = function (float $dailyRate, float $signInWeeks, int $raceDaysPerMonth, float $allianceRatio, int $huntSealsMonth) use (
            $days,
            $weeks,
            $dailyChestSeals,
            $signInWeeklySeals,
            $raceDailySeals,
            $allianceWeeklyMax,
            $advSealCost,
            $freeAdv,
        ): array {
            $seals = (int) round($dailyChestSeals * $days * $dailyRate)
                + (int) round($signInWeeklySeals * $signInWeeks)
                + ($raceDailySeals * $raceDaysPerMonth)
                + (int) round($allianceWeeklyMax * $weeks * $allianceRatio)
                + $huntSealsMonth;

            $sealAdv = intdiv($seals, $advSealCost);

            return [
                'seals' => $seals,
                'seal_advanced_pulls' => $sealAdv,
                'total_advanced_pulls' => $freeAdv + $sealAdv,
            ];
        };

        return [
            'advanced_seal_cost' => $advSealCost,
            'free_advanced_pulls' => $freeAdv,
            'free_basic_pulls' => $freeBasic,
            'casual' => $computeTier(0.50, 2.5, 2, 0.50, $huntWeeklyActive * 2),
            'active' => $computeTier(0.80, 4.0, 6, 0.75, $huntWeeklyActive * 4),
            'max' => $computeTier(1.00, $weeks, 15, 1.00, $huntWeeklyActive * 8),
        ];
    }

    /**
     * Compare Active (80%) F2P days to reach ★5 on a focused hero:
     * Pre-M17 baseline (10 heroes: 3L/4R/3C, 38 universal shards/mo, dupes 5/10/15)
     * vs live Post-M17 config (26 heroes: 5L/11R/10C, live free universal shards/mo, live dupes).
     *
     * @return array{universal_shards_per_month: int, rarities: array<string, array{pre_m17_days: float, post_m17_days: float, delta_pct: float, shards_per_month: float}>}
     */
    public static function simulateF2pTimeToFiveStars(): array
    {
        $sim = self::simulateMonthlyF2pSummons();
        $basicPerMo = (float) $sim['free_basic_pulls'];
        $advPerMo = (float) $sim['active']['total_advanced_pulls'];

        $banners = GameConfig::heroBanners();
        $basicOdds = $banners['basic']['odds'];
        $advOdds = $banners['advanced']['odds'];
        $pity = max(1, (int) ($banners['advanced']['pity_threshold'] ?? 40));

        // Effective legendary rate on advanced banner including 40-pull pity.
        $baseAdvLeg = ((float) ($advOdds['legendary'] ?? 1000)) / GameConfig::PROBABILITY_SUM;
        $effAdvLeg = $baseAdvLeg + ((1.0 - $baseAdvLeg) ** $pity) / $pity;

        // Live Active (80%) F2P universal shards/month from events.php (daily chests + 7-day sign-in + weekly race).
        $events = GameConfig::eventsConfig();
        $dailyUniv = 0;
        foreach ($events['daily_chests'] ?? [] as $b) {
            $dailyUniv += (int) ($b['universal_shards'] ?? 0);
        }
        $signInUniv = 0;
        foreach ($events['sign_in_rewards'] ?? [] as $b) {
            $signInUniv += (int) ($b['universal_shards'] ?? 0);
        }
        $raceUniv = 0;
        foreach ($events['weekly_race']['milestones'] ?? [] as $b) {
            $raceUniv += (int) ($b['universal_shards'] ?? 0);
        }
        $liveUnivPerMo = (int) round($dailyUniv * 30 * 0.80) + (int) round($signInUniv * 4.0) + ($raceUniv * 6);

        // Pre-M17 fixed baseline (Milestone 15b: 10 heroes = 3L, 4R, 3C; dupes 5/10/15; 38 universal/mo).
        $prePool = ['common' => 3, 'rare' => 4, 'legendary' => 3];
        $preDupes = ['common' => 5, 'rare' => 10, 'legendary' => 15];
        $preUnivPerMo = 38;

        // Live pool counts.
        $livePool = ['common' => 0, 'rare' => 0, 'legendary' => 0];
        foreach (GameConfig::heroRoster() as $def) {
            $r = (string) ($def['rarity'] ?? 'common');
            if (isset($livePool[$r])) {
                $livePool[$r]++;
            }
        }

        $featuredWeight = max(1, (int) (GameConfig::heroesConfig()['hero_of_the_month_weight'] ?? 3));
        $raritiesOut = [];

        foreach (['common', 'rare', 'legendary'] as $rarity) {
            $cfg = GameConfig::heroRarity($rarity);
            $totalNeeded = (int) $cfg['recruit_shards'] + array_sum($cfg['star_shards']);
            $bRate = ((float) ($basicOdds[$rarity] ?? 0)) / GameConfig::PROBABILITY_SUM;
            $aRate = $rarity === 'legendary' ? $effAdvLeg : (((float) ($advOdds[$rarity] ?? 0)) / GameConfig::PROBABILITY_SUM);

            $calcDays = function (int $poolSize, int $dupeShards, int $univPerMo) use ($rarity, $basicPerMo, $advPerMo, $bRate, $aRate, $featuredWeight, $totalNeeded): array {
                $advDenom = $rarity === 'legendary' ? ($poolSize - 1 + $featuredWeight) : max(1, $poolSize);
                $specificPulls = ($basicPerMo * $bRate / max(1, $poolSize)) + ($advPerMo * $aRate / max(1, $advDenom));
                $shardsPerMo = $specificPulls * $dupeShards + $univPerMo;
                $days = ($totalNeeded / max(0.01, $shardsPerMo)) * 30.0;

                return [round($days, 1), round($shardsPerMo, 2)];
            };

            $legWeeklyCap = (int) (GameConfig::heroesConfig()['legendary_universal_weekly_cap'] ?? 10);
            $effectiveLiveUniv = ($rarity === 'legendary' && $legWeeklyCap > 0)
                ? min($liveUnivPerMo, (int) round($legWeeklyCap * 4.0))
                : $liveUnivPerMo;

            [$preDays] = $calcDays($prePool[$rarity], $preDupes[$rarity], $preUnivPerMo);
            [$postDays, $postShardsMo] = $calcDays($livePool[$rarity], (int) $cfg['duplicate_shards'], $effectiveLiveUniv);
            $deltaPct = round((($postDays - $preDays) / max(0.1, $preDays)) * 100.0, 1);

            $raritiesOut[$rarity] = [
                'pre_m17_days' => $preDays,
                'post_m17_days' => $postDays,
                'delta_pct' => $deltaPct,
                'shards_per_month' => $postShardsMo,
            ];
        }

        return [
            'universal_shards_per_month' => $liveUnivPerMo,
            'rarities' => $raritiesOut,
        ];
    }

    /**
     * Verify equal-rarity army heroes across all 4 troop types stay within ±3% power parity
     * (both base stats power and ★5 total skill bonus).
     *
     * @return array{errors: list<string>}
     */
    public static function checkArmyHeroPowerParity(): array
    {
        $errors = [];
        $roster = GameConfig::heroRoster();
        $byRarity = ['common' => [], 'rare' => [], 'legendary' => []];

        foreach ($roster as $key => $def) {
            if (($def['scope'] ?? 'march') !== 'march') {
                continue;
            }
            $r = (string) ($def['rarity'] ?? 'common');
            $weightSum = (float) ($def['weights']['attack'] ?? 0)
                + (float) ($def['weights']['defense'] ?? 0)
                + (float) ($def['weights']['leadership'] ?? 0);

            $skillSum = 0.0;
            foreach ($def['skills'] ?? [] as $unlockStar => $sk) {
                $extra = max(0, 5 - (int) $unlockStar);
                $skillSum += (float) $sk['base'] + $extra * (float) $sk['per_star'];
            }

            $byRarity[$r][$key] = ['weights' => $weightSum, 'skills' => $skillSum];
        }

        foreach ($byRarity as $rarity => $entries) {
            if (empty($entries)) {
                continue;
            }
            $avgW = array_sum(array_column($entries, 'weights')) / count($entries);
            $avgS = array_sum(array_column($entries, 'skills')) / count($entries);

            foreach ($entries as $key => $vals) {
                if (abs($vals['weights'] - $avgW) / max(0.001, $avgW) > 0.03) {
                    $errors[] = "Hero [{$key}] ({$rarity}) stat weights ({$vals['weights']}) diverge >3% from rarity average ({$avgW}).";
                }
                if (abs($vals['skills'] - $avgS) / max(0.001, $avgS) > 0.03) {
                    $errors[] = "Hero [{$key}] ({$rarity}) ★5 skill total ({$vals['skills']}) diverges >3% from rarity average ({$avgS}).";
                }
            }
        }

        return ['errors' => $errors];
    }

    /**
     * Verify Batch 11 3-day starter quest targets (Palace 5, Power 1,500, 300 troops, 2 heroes)
     * are genuinely achievable for a free player within 72 hours using live config numbers.
     *
     * @return array{errors: list<string>, rows: list<list<string>>}
     */
    public static function checkThreeDayStarterQuests(): array
    {
        $errors = [];
        $growth = GameConfig::costGrowth();
        $timeGrowth = GameConfig::timeGrowth();
        $palaceDef = GameConfig::building('palace');
        $starterItems = GameConfig::tutorialConfig()['starter_quests']['items'] ?? [];
        $targetPalace = (int) ($starterItems['d3_palace_5']['target'] ?? 5);
        $targetPower = (int) ($starterItems['d3_power_1500']['target'] ?? 1500);

        $palaceSeconds = 0;
        $palaceCost = ['wheat' => 0, 'wood' => 0, 'stone' => 0];
        for ($lvl = 2; $lvl <= $targetPalace; $lvl++) {
            $palaceSeconds += Formulas::time($palaceDef['base_time'], $lvl, $timeGrowth);
            foreach (['wheat', 'wood', 'stone'] as $res) {
                $base = (int) ($palaceDef['base_cost'][$res] ?? 0);
                if ($base > 0) {
                    $palaceCost[$res] += Formulas::cost($base, $lvl, $growth);
                }
            }
        }

        // 3-day F2P income: starting resources + tutorial rewards + Day 1-2 starter rewards + 48h Lv2 base production.
        $income = ['wheat' => 0, 'wood' => 0, 'stone' => 0];
        $starting = GameConfig::startingResources();
        foreach (['wheat', 'wood', 'stone'] as $res) {
            $income[$res] += (int) ($starting[$res] ?? 0);
        }
        foreach (GameConfig::tutorialConfig()['steps'] ?? [] as $step) {
            foreach (['wheat', 'wood', 'stone'] as $res) {
                $income[$res] += (int) ($step['reward'][$res] ?? 0);
            }
        }
        foreach ($starterItems as $q) {
            if ((int) ($q['day'] ?? 3) <= 2) {
                foreach (['wheat', 'wood', 'stone'] as $res) {
                    $income[$res] += (int) ($q['reward'][$res] ?? 0);
                }
            }
        }
        foreach (['farm' => 'wheat', 'sawmill' => 'wood', 'quarry' => 'stone'] as $bType => $res) {
            $prod = Formulas::productionPerHour(2, (float) (GameConfig::building($bType)['base_production'] ?? 120), GameConfig::productionGrowth());
            $income[$res] += (int) round($prod * 48);
        }

        // Day-3 F2P power estimate: Palace Lv5 + starting buildings + Warehouse/HeroHall/Wisdom/Hospital Lv1 + 300 T1 troops + 2 heroes (Rare Lv5 + Common Lv1).
        $heroService = app(\App\Game\Services\HeroService::class);
        $rareHeroKey = (string) collect(GameConfig::heroRoster())
            ->filter(fn (array $d) => ($d['rarity'] ?? '') === 'rare' && ($d['scope'] ?? 'march') === 'march')
            ->keys()
            ->first();
        $commonHeroKey = (string) collect(GameConfig::heroRoster())
            ->filter(fn (array $d) => ($d['rarity'] ?? '') === 'common')
            ->keys()
            ->first();
        $heroPower = ($rareHeroKey !== '' ? $heroService->statsFor($rareHeroKey, 5, 1)['power'] : 0)
            + ($commonHeroKey !== '' ? $heroService->statsFor($commonHeroKey, 1, 1)['power'] : 0);

        $estPower = Formulas::power($palaceDef['base_power'], $targetPalace)
            + Formulas::power(GameConfig::building('infantry_camp')['base_power'], 2)
            + Formulas::power(GameConfig::building('warehouse')['base_power'], 1)
            + Formulas::power(GameConfig::building('hero_hall')['base_power'], 1)
            + Formulas::power(GameConfig::building('house_of_wisdom')['base_power'], 1)
            + Formulas::power(GameConfig::building('hospital')['base_power'], 1)
            + app(TroopService::class)->stacksPower([['tier' => 1, 'count' => 300]])
            + $heroPower;

        $palaceMinutes = round($palaceSeconds / 60, 1);
        if ($palaceSeconds > 12 * 3600) {
            $errors[] = "Palace 1->{$targetPalace} build time ({$palaceMinutes}m) exceeds 12h F2P budget.";
        }
        foreach (['wheat', 'wood', 'stone'] as $res) {
            if ($income[$res] < $palaceCost[$res]) {
                $errors[] = "3-day F2P {$res} income ({$income[$res]}) is below Palace 1->{$targetPalace} cost ({$palaceCost[$res]}).";
            }
        }
        if ($estPower < $targetPower) {
            $errors[] = "3-day F2P power estimate ({$estPower}) is below Day-3 target ({$targetPower}).";
        }

        $rows = [
            ['Palace 1->'.$targetPalace.' build time', '<= 720 min', $palaceMinutes.' min', $palaceSeconds <= 12 * 3600 ? 'PASS' : 'FAIL'],
            ['Palace 1->'.$targetPalace.' wheat', (string) $palaceCost['wheat'], (string) $income['wheat'], $income['wheat'] >= $palaceCost['wheat'] ? 'PASS' : 'FAIL'],
            ['Palace 1->'.$targetPalace.' wood', (string) $palaceCost['wood'], (string) $income['wood'], $income['wood'] >= $palaceCost['wood'] ? 'PASS' : 'FAIL'],
            ['Palace 1->'.$targetPalace.' stone', (string) $palaceCost['stone'], (string) $income['stone'], $income['stone'] >= $palaceCost['stone'] ? 'PASS' : 'FAIL'],
            ['Day-3 Power target', (string) $targetPower, (string) $estPower, $estPower >= $targetPower ? 'PASS' : 'FAIL'],
        ];

        return ['errors' => $errors, 'rows' => $rows];
    }

    /**
     * Batch 22a: Compare Before (legacy ×1.35 cost / ×1.45 time, no palace prereqs)
     * vs After (Long Speed piecewise cost/time, iron from Lv16, palace prereqs Lv8 & Lv16)
     * for Palace 10, 15, 20, and 25 with 1 and 2 builders, plus resource gathering days.
     *
     * @return array{rows: list<list<string>>, bottlenecks: list<string>}
     */
    public static function simulatePalaceProgression(): array
    {
        $buildings = app(\App\Game\Services\BuildingService::class);
        $palaceDef = GameConfig::building('palace');
        $f2pBuildMult = 1.45; // active F2P mid-to-late average (+45% construction speed)
        $f2pProdMult = 1.30;  // active F2P production bonus (+30%)
        $rows = [];
        $bottlenecks = [];

        foreach ([10, 15, 20, 25] as $target) {
            // Legacy raw seconds (Palace 2..target only at 1.45).
            $oldSec = 0;
            for ($n = 2; $n <= $target; $n++) {
                $oldSec += Formulas::time((float) $palaceDef['base_time'], $n, 1.45);
            }

            // New required chain: Palace 2..T + Wall 1..T-1 (>=8) + Barracks 2..T-1 (>=8) + Warehouse 1..T-1 (>=16).
            $secondBuilderAt = GameConfig::secondBuilderPalaceLevel();
            $pSec = 0;
            $prereqSec = 0;
            $soloSec = 0;      // Before Palace 10: strictly 1 builder
            $parallelPalace = 0;
            $parallelPrereq = 0;
            $totCost = ['wheat' => 0, 'wood' => 0, 'stone' => 0, 'iron' => 0];

            $addBuilding = function (string $type, int $from, int $to, bool $isPalace) use (
                $buildings,
                $secondBuilderAt,
                &$pSec,
                &$prereqSec,
                &$soloSec,
                &$parallelPalace,
                &$parallelPrereq,
                &$totCost,
            ): void {
                for ($n = $from; $n <= $to; $n++) {
                    $sec = $buildings->secondsFor($type, $n);
                    if ($isPalace) {
                        $pSec += $sec;
                        if ($n <= $secondBuilderAt) {
                            $soloSec += $sec;
                        } else {
                            $parallelPalace += $sec;
                        }
                    } else {
                        $prereqSec += $sec;
                        // Wall/Barracks 1..9 must finish before Palace 10 while still on 1 builder.
                        if ($n < $secondBuilderAt) {
                            $soloSec += $sec;
                        } else {
                            $parallelPrereq += $sec;
                        }
                    }
                    foreach ($buildings->costFor($type, $n) as $res => $amt) {
                        if (isset($totCost[$res])) {
                            $totCost[$res] += $amt;
                        }
                    }
                }
            };

            $addBuilding('palace', 2, $target, true);
            if ($target >= 8) {
                $addBuilding('wall', 1, $target - 1, false);
                $addBuilding('infantry_camp', 2, $target - 1, false);
            }
            if ($target >= 16) {
                $addBuilding('warehouse', 1, $target - 1, false);
            }

            $raw1b = ($pSec + $prereqSec) / 86400;
            $raw2b = ($soloSec + max($parallelPalace, $parallelPrereq)) / 86400;
            $f2p1b = $raw1b / $f2pBuildMult;
            $f2p2b = $raw2b / $f2pBuildMult;

            // City-only daily output at avg producer level (target - 2): 3 farms, 3 sawmills, 2 quarries, 1 iron_mine (>=16).
            $prodLvl = max(1, $target - 2);
            $baseHr = Formulas::productionPerHour($prodLvl, GameConfig::productionBase(), GameConfig::productionGrowth()) * $f2pProdMult;
            $ironMult = (float) (GameConfig::building('iron_mine')['production_multiplier'] ?? 0.5);
            $perDay = [
                'wheat' => $baseHr * 3 * 24,
                'wood' => $baseHr * 3 * 24,
                'stone' => $baseHr * 2 * 24,
                'iron' => $target >= 16 ? $baseHr * $ironMult * 24 : 0.0,
            ];

            $resDays = [];
            $slowest = 'None';
            $slowestDays = 0.0;
            foreach (['wheat', 'wood', 'stone', 'iron'] as $res) {
                if ($totCost[$res] <= 0 || $perDay[$res] <= 0) {
                    $resDays[$res] = '-';

                    continue;
                }
                $d = $totCost[$res] / $perDay[$res];
                $resDays[$res] = round($d, 1).'d';
                if ($d > $f2p2b && $d > $slowestDays) {
                    $slowestDays = $d;
                    $slowest = "{$res} (".round($d, 1).'d > 2B)';
                }
            }
            if ($slowest !== 'None') {
                $bottlenecks[] = "Palace {$target}: {$slowest}";
            }

            $rows[] = [
                "Lv {$target}",
                round($oldSec / 86400, 1).'d',
                round($raw1b, 1).'d / '.round($f2p1b, 1).'d',
                round($raw2b, 1).'d / '.round($f2p2b, 1).'d',
                $resDays['wheat'],
                $resDays['wood'],
                $resDays['stone'],
                $resDays['iron'],
                $slowest,
            ];
        }

        return ['rows' => $rows, 'bottlenecks' => $bottlenecks];
    }

    /**
     * Batch 22a (Item 6): Offline loot exposure for a city at Lv 5, 10, 15, 20, and 25
     * after 1 day (24h) and 3 days (72h) of city production (3 farms/sawmills at city level).
     *
     * @return array{rows: list<list<string>>}
     */
    public static function simulateLootTable(): array
    {
        $marchCfg = GameConfig::map()['march'];
        $lootRatio = (float) ($marchCfg['pvp_loot_ratio'] ?? 0.25);
        $maxPerAtk = (int) ($marchCfg['pvp_max_loot_per_attack'] ?? 25000);
        $rows = [];

        foreach ([5, 10, 15, 20, 25] as $lvl) {
            $cap = GameConfig::capacity($lvl);
            $prot = GameConfig::warehouseBaseProtected($lvl);
            $ratio = $prot / max(1, $cap);
            $hr = Formulas::productionPerHour($lvl, GameConfig::productionBase(), GameConfig::productionGrowth()) * 3;

            $prod1d = min($cap, (int) round($hr * 24));
            $prod3d = min($cap, (int) round($hr * 72));

            $lootable1d = max(0, $prod1d - $prot);
            $lootable3d = max(0, $prod3d - $prot);

            $oneAtk1d = min($maxPerAtk, (int) floor($lootable1d * $lootRatio));
            $oneAtk3d = min($maxPerAtk, (int) floor($lootable3d * $lootRatio));

            $rows[] = [
                "Lv {$lvl}",
                number_format($cap),
                number_format($prot).' ('.round($ratio * 100, 1).'%)',
                number_format($prod1d),
                number_format($lootable1d).' / '.number_format($oneAtk1d),
                number_format($prod3d),
                number_format($lootable3d).' / '.number_format($oneAtk3d),
            ];
        }

        return ['rows' => $rows];
    }

    /** @param array<mixed> $data */
    private function arrayContainsKeyRecursive(array $data, string $needle): bool
    {
        foreach ($data as $k => $v) {
            if (is_string($k) && strtolower($k) === $needle) {
                return true;
            }
            if (is_string($v) && strtolower($v) === $needle) {
                return true;
            }
            if (is_array($v) && $this->arrayContainsKeyRecursive($v, $needle)) {
                return true;
            }
        }

        return false;
    }
}
