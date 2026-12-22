<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use Illuminate\Console\Command;

/**
 * Sanity-checks game progression numbers, caps, and compliance rules before release (CLAUDE.md §19c).
 */
class CheckProgression extends Command
{
    protected $signature = 'game:progression';

    protected $description = 'Verify game config caps, economy invariants, and anti-cheat policy before launch';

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

        // Verify VIP has zero combat stats and zero extra hunt arrows (no P2W).
        $forbiddenVipKeys = ['all_attack', 'all_defense', 'infantry_attack', 'archer_attack', 'cavalry_attack', 'extra_daily_arrows'];
        foreach (GameConfig::shopConfig()['vip']['levels'] ?? [] as $lvl => $def) {
            foreach ($forbiddenVipKeys as $fk) {
                if (isset($def[$fk])) {
                    $errors[] = "VIP level {$lvl} contains forbidden non-comfort perk [{$fk}].";
                }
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

        $this->info('Progression, VIP non-P2W, caps, and device-based anti-cheat checks passed.');

        return self::SUCCESS;
    }
}
