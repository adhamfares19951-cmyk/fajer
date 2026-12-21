<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Models\City;

/**
 * Milestone 15 — Read-only bonus breakdown service.
 *
 * Extends BonusResolver purely to read `collectBySource()` and `all()` without
 * modifying BonusResolver.php or changing any calculation formula.
 */
class BonusBreakdownService extends BonusResolver
{
    /**
     * Present every active stat with per-source raw %, cap %, effective %, and final total vs global cap.
     *
     * @return array<string, mixed>
     */
    public function present(City $city): array
    {
        $bySource = $this->collectBySource($city);
        $sourceCaps = GameConfig::bonusSourceCaps();
        $globalCap = GameConfig::bonusGlobalCap();
        $totals = $this->aggregate($bySource);

        // Collect all stat keys that have any positive raw contribution.
        $statKeys = [];
        foreach ($bySource as $stats) {
            foreach ($stats as $stat => $val) {
                if ((float) $val > 0.0) {
                    $statKeys[$stat] = true;
                }
            }
        }
        $orderedStats = array_keys($statKeys);
        sort($orderedStats);

        $rows = [];
        foreach ($orderedStats as $stat) {
            $sources = [];
            $sumEffective = 0.0;

            foreach ($bySource as $source => $stats) {
                $raw = round(max(0.0, (float) ($stats[$stat] ?? 0.0)), 4);
                if ($raw <= 0.0) {
                    continue;
                }

                $cap = (float) ($sourceCaps[$source] ?? $globalCap);
                $effective = round(min($cap, $raw), 4);
                $sumEffective += $effective;

                $sources[] = [
                    'source' => $source,
                    'raw' => $raw,
                    'cap' => $cap,
                    'effective' => $effective,
                    'capped' => $raw > $cap,
                ];
            }

            $total = (float) ($totals[$stat] ?? 0.0);
            $rows[] = [
                'stat' => $stat,
                'total' => $total,
                'global_cap' => $globalCap,
                'capped_by_global' => round($sumEffective, 4) > $globalCap,
                'sources' => $sources,
            ];
        }

        return [
            'global_cap' => $globalCap,
            'source_caps' => $sourceCaps,
            'stats' => $rows,
        ];
    }
}
