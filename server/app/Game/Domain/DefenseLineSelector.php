<?php

namespace App\Game\Domain;

/**
 * Pure, deterministic city defense-line selector (Batch 20b).
 *
 * In any attack on a city (solo or rally), at most `cap` (150,000 + 20,000 * wall_level)
 * of the city's own non-siege troops enter battle:
 *   1. Defender siege engines neither fight nor consume defense-line slots.
 *   2. Highest tier enters first (T5 -> T1).
 *   3. Within a partially-fitting tier, slots are split proportionally by troop-type count
 *      using Hamilton's largest-remainder method (ReinforcementSplitter::distributeLargestRemainder).
 *   4. Remaining non-siege city troops stay in reserve (do not fight, take 0 wounded / 0 dead,
 *      and remain available for the next attack).
 *
 * Parity guarantee: when total non-siege city troops <= cap, every non-siege stack fights
 * unchanged and reserve is empty.
 */
final class DefenseLineSelector
{
    /**
     * @param  list<array{type: string, tier: int, count: int}>  $cityTroops
     * @return array{
     *   fighting: list<array{type: string, tier: int, count: int}>,
     *   reserve: list<array{type: string, tier: int, count: int}>,
     *   fighting_total: int,
     *   reserve_total: int,
     *   cap: int
     * }
     */
    public static function select(array $cityTroops, int $cap, bool $excludeSiege = true): array
    {
        $cap = max(0, $cap);

        // Normalize & group non-siege troops by tier -> type -> count.
        /** @var array<int, array<string, int>> $byTier */
        $byTier = [];
        $nonSiegeTotal = 0;

        foreach ($cityTroops as $stack) {
            $type = (string) ($stack['type'] ?? '');
            $tier = (int) ($stack['tier'] ?? 1);
            $count = max(0, (int) ($stack['count'] ?? 0));
            if ($count <= 0) {
                continue;
            }
            if ($excludeSiege && $type === 'siege') {
                continue;
            }
            $byTier[$tier][$type] = ($byTier[$tier][$type] ?? 0) + $count;
            $nonSiegeTotal += $count;
        }

        if ($nonSiegeTotal === 0) {
            return [
                'fighting' => [],
                'reserve' => [],
                'fighting_total' => 0,
                'reserve_total' => 0,
                'cap' => $cap,
            ];
        }

        krsort($byTier, SORT_NUMERIC);

        $fighting = [];
        $reserve = [];
        $fightingTotal = 0;
        $reserveTotal = 0;
        $remainingCap = $cap;

        foreach ($byTier as $tier => $countsByType) {
            ksort($countsByType);
            $tierTotal = array_sum($countsByType);

            if ($remainingCap >= $tierTotal) {
                foreach ($countsByType as $type => $cnt) {
                    $fighting[] = ['type' => $type, 'tier' => (int) $tier, 'count' => $cnt];
                    $fightingTotal += $cnt;
                }
                $remainingCap -= $tierTotal;
            } elseif ($remainingCap > 0) {
                $taken = ReinforcementSplitter::distributeLargestRemainder($remainingCap, $countsByType);
                foreach ($countsByType as $type => $cnt) {
                    $take = (int) ($taken[$type] ?? 0);
                    $res = $cnt - $take;
                    if ($take > 0) {
                        $fighting[] = ['type' => $type, 'tier' => (int) $tier, 'count' => $take];
                        $fightingTotal += $take;
                    }
                    if ($res > 0) {
                        $reserve[] = ['type' => $type, 'tier' => (int) $tier, 'count' => $res];
                        $reserveTotal += $res;
                    }
                }
                $remainingCap = 0;
            } else {
                foreach ($countsByType as $type => $cnt) {
                    $reserve[] = ['type' => $type, 'tier' => (int) $tier, 'count' => $cnt];
                    $reserveTotal += $cnt;
                }
            }
        }

        return [
            'fighting' => $fighting,
            'reserve' => $reserve,
            'fighting_total' => $fightingTotal,
            'reserve_total' => $reserveTotal,
            'cap' => $cap,
        ];
    }
}
