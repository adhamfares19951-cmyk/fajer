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

        // Verify VIP has zero combat stat keys.
        $combatKeys = ['all_attack', 'all_defense', 'infantry_attack', 'archer_attack', 'cavalry_attack'];
        foreach (GameConfig::shopConfig()['vip']['levels'] ?? [] as $lvl => $def) {
            foreach ($combatKeys as $ck) {
                if (isset($def[$ck])) {
                    $errors[] = "VIP level {$lvl} contains forbidden combat stat [{$ck}].";
                }
            }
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
