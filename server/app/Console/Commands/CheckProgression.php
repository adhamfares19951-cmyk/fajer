<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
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

        // Verify NO shop product grants summon_seal, hero shards, or heroes (directly or inside nested chests).
        foreach (GameConfig::shopConfig()['products'] ?? [] as $sku => $product) {
            foreach (self::FORBIDDEN_PAID_HERO_KEYS as $fk) {
                if ($this->arrayContainsKeyRecursive($product, $fk)) {
                    $errors[] = "Shop product [{$sku}] contains forbidden hero/seal grant [{$fk}].";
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

        if (! empty($errors)) {
            foreach ($errors as $e) {
                $this->error($e);
            }

            return self::FAILURE;
        }

        // F2P monthly summon simulation (30-day month, 4.286 weeks).
        $sim = self::simulateMonthlyF2pSummons();
        $this->info('Progression, VIP non-P2W, zero-paid-summons, caps, and device-based anti-cheat checks passed.');
        $this->table(
            ['F2P Tier', 'Seals/Month', 'Seal Adv Pulls', 'Free Adv Pulls', 'Total Adv Pulls/Mo', 'Free Basic/Mo'],
            [
                ['Casual (50%)', $sim['casual']['seals'], $sim['casual']['seal_advanced_pulls'], $sim['free_advanced_pulls'], $sim['casual']['total_advanced_pulls'], $sim['free_basic_pulls']],
                ['Active (80%)', $sim['active']['seals'], $sim['active']['seal_advanced_pulls'], $sim['free_advanced_pulls'], $sim['active']['total_advanced_pulls'], $sim['free_basic_pulls']],
                ['Max (100%)', $sim['max']['seals'], $sim['max']['seal_advanced_pulls'], $sim['free_advanced_pulls'], $sim['max']['total_advanced_pulls'], $sim['free_basic_pulls']],
            ],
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
