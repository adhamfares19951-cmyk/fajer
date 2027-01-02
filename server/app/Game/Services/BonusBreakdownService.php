<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Models\City;

/**
 * Milestone 15 — Read-only bonus breakdown service using composition over BonusResolver.
 *
 * Delegates all source collection, per-source clamping, and global aggregation
 * directly to BonusResolver so UI numbers are guaranteed identical to gameplay math.
 */
class BonusBreakdownService
{
    public function __construct(
        private readonly BonusResolver $bonuses,
    ) {}

    /**
     * Present every active stat with per-source raw %, cap %, effective %, and final total vs global cap.
     *
     * @return array<string, mixed>
     */
    public function present(City $city): array
    {
        $bySource = $this->bonuses->breakdown($city);
        $sourceCaps = GameConfig::bonusSourceCaps();
        $globalCap = GameConfig::bonusGlobalCap();
        $totals = $this->bonuses->aggregate($bySource);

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

                $cap = $this->bonuses->sourceCap($source, $stat);
                $effective = round($this->bonuses->clampSourceValue($source, $stat, $raw), 4);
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
            $statCap = GameConfig::bonusGlobalCapFor($stat);
            $rows[] = [
                'stat' => $stat,
                'total' => $total,
                'global_cap' => $statCap,
                'capped_by_global' => round($sumEffective, 4) > $statCap,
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
