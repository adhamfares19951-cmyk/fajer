<?php

namespace App\Game\Domain;

/**
 * Pure, deterministic battle outcome splitter for combined city + allied reinforcements defense (Batch 20a).
 *
 * Step 1 (Proportional split):
 *   Distributes each simulated (type, tier) stack's remaining, wounded, and dead counts across
 *   all contributing owners in proportion to their initial count using a 2-stage largest-remainder
 *   (Hamilton) method, guaranteeing:
 *     - sum_i(remaining_i) === sim.remaining
 *     - sum_i(wounded_i)   === sim.wounded
 *     - sum_i(dead_i)      === sim.dead
 *     - remaining_i + wounded_i + dead_i === initial_i for every owner and stack.
 *
 * Step 2 (Per-owner hospital cap):
 *   Caps each real city owner's wounded across all their stacks to their actual free hospital beds.
 *   Any wounded exceeding a city's own free beds follows the defender excess rule from config
 *   (`defender_excess_dead` dies; the rest return healthy), preserving:
 *     - remaining_i + wounded_i + dead_i === initial_i for every owner and stack.
 */
final class ReinforcementSplitter
{
    /**
     * Split simulated defender stacks across owners and enforce per-owner hospital bed limits.
     *
     * @param  list<array{type: string, tier: int, initial: int, remaining: int, wounded: int, dead: int}>  $simStacks
     * @param  array<string, array{city_id: int, stacks: array<string, int>}>  $ownerContributions  ownerKey => {city_id, "type:tier" => initialCount}
     * @param  array<int, int>  $freeBedsByCityId  city_id => free hospital beds before this battle
     * @param  float  $defenderExcessDeadRatio  config('game.battle.loss_rules.pvp.defender_excess_dead')
     * @return array<string, list<array{type: string, tier: int, initial: int, remaining: int, wounded: int, dead: int}>>
     */
    public static function split(
        array $simStacks,
        array $ownerContributions,
        array $freeBedsByCityId,
        float $defenderExcessDeadRatio,
    ): array {
        $ownerKeys = array_keys($ownerContributions);
        $allocated = [];
        foreach ($ownerKeys as $ownerKey) {
            $allocated[$ownerKey] = [];
        }

        // Step 1: Exact proportional split matching BattleSimulator totals stack-by-stack.
        foreach ($simStacks as $simStack) {
            $type = (string) $simStack['type'];
            $tier = (int) $simStack['tier'];
            $stackKey = "{$type}:{$tier}";

            $simInitial = (int) $simStack['initial'];
            $simRemaining = (int) $simStack['remaining'];
            $simWounded = (int) $simStack['wounded'];
            $simDead = (int) $simStack['dead'];

            $contributors = [];
            foreach ($ownerKeys as $ownerKey) {
                $init = (int) ($ownerContributions[$ownerKey]['stacks'][$stackKey] ?? 0);
                if ($init > 0) {
                    $contributors[$ownerKey] = $init;
                }
            }

            if ($contributors === []) {
                continue;
            }

            if (count($contributors) === 1) {
                $onlyOwner = array_key_first($contributors);
                $allocated[$onlyOwner][] = [
                    'type' => $type,
                    'tier' => $tier,
                    'initial' => $contributors[$onlyOwner],
                    'remaining' => $simRemaining,
                    'wounded' => $simWounded,
                    'dead' => $simDead,
                ];

                continue;
            }

            $totalLost = $simWounded + $simDead;
            // Stage A: split totalLost proportionally across contributors' initial counts.
            $lostByOwner = self::distributeLargestRemainder($totalLost, $contributors);
            // Stage B: split simWounded proportionally across each owner's lost count.
            $woundedByOwner = self::distributeLargestRemainder($simWounded, $lostByOwner);

            foreach ($contributors as $ownerKey => $init) {
                $lost = $lostByOwner[$ownerKey];
                $wounded = $woundedByOwner[$ownerKey];
                $dead = $lost - $wounded;
                $remaining = $init - $lost;

                $allocated[$ownerKey][] = [
                    'type' => $type,
                    'tier' => $tier,
                    'initial' => $init,
                    'remaining' => $remaining,
                    'wounded' => $wounded,
                    'dead' => $dead,
                ];
            }
        }

        // Step 2: Enforce each real city owner's actual free hospital beds with defender_excess_dead.
        $bedsLeft = [];
        foreach ($freeBedsByCityId as $cityId => $beds) {
            $bedsLeft[(int) $cityId] = max(0, (int) $beds);
        }

        foreach ($ownerKeys as $ownerKey) {
            $cityId = (int) $ownerContributions[$ownerKey]['city_id'];
            $available = $bedsLeft[$cityId] ?? 0;

            foreach ($allocated[$ownerKey] as $idx => $entry) {
                $wantWounded = $entry['wounded'];
                if ($wantWounded <= 0) {
                    continue;
                }

                $fit = min($available, $wantWounded);
                $available -= $fit;
                $excess = $wantWounded - $fit;

                if ($excess > 0) {
                    $excessDead = (int) round($excess * $defenderExcessDeadRatio);
                    $excessSaved = $excess - $excessDead;
                    $allocated[$ownerKey][$idx]['wounded'] = $fit;
                    $allocated[$ownerKey][$idx]['dead'] += $excessDead;
                    $allocated[$ownerKey][$idx]['remaining'] += $excessSaved;
                }
            }

            $bedsLeft[$cityId] = $available;
        }

        return $allocated;
    }

    /**
     * Hamilton (largest-remainder) integer distribution of $target across $capacities.
     *
     * Guarantees:
     *   - 0 <= result[k] <= capacities[k] for every k
     *   - sum(result) === min($target, sum($capacities))
     *   - Deterministic tie-breaking by original key order.
     *
     * @param  array<string, int>  $capacities
     * @return array<string, int>
     */
    public static function distributeLargestRemainder(int $target, array $capacities): array
    {
        $result = [];
        $sumCap = 0;
        foreach ($capacities as $k => $cap) {
            $c = max(0, (int) $cap);
            $result[$k] = 0;
            $sumCap += $c;
        }

        $target = max(0, min($target, $sumCap));
        if ($target === 0 || $sumCap === 0) {
            return $result;
        }

        $fractions = [];
        $assigned = 0;
        $order = 0;

        foreach ($capacities as $k => $cap) {
            $c = max(0, (int) $cap);
            if ($c === 0) {
                continue;
            }
            $exact = ($c * $target) / $sumCap;
            $base = min($c, (int) floor($exact));
            $result[$k] = $base;
            $assigned += $base;

            if ($base < $c) {
                $fractions[] = [
                    'key' => $k,
                    'frac' => $exact - $base,
                    'order' => $order,
                ];
            }
            $order++;
        }

        $remainder = $target - $assigned;
        if ($remainder > 0 && $fractions !== []) {
            usort($fractions, static function (array $a, array $b): int {
                if (abs($b['frac'] - $a['frac']) > 1e-12) {
                    return $b['frac'] <=> $a['frac'];
                }

                return $a['order'] <=> $b['order'];
            });

            for ($i = 0; $i < $remainder && $i < count($fractions); $i++) {
                $result[$fractions[$i]['key']]++;
            }
        }

        return $result;
    }
}
