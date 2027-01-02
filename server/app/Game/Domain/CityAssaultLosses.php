<?php

namespace App\Game\Domain;

/**
 * What a city costs the army that attacks it (owner's decision, 2027-01-01 and 2027-01-02).
 *
 * Runs after BattleSimulator and never changes who won, the rounds or the defender's losses. It
 * only re-reads the ATTACKER's losses in a player-versus-player fight over a city:
 *
 *   gap     = defender strength / attacker strength, wall included
 *   pursuit = 0 when the attacker won; otherwise it climbs from 0 at pursuit_gap_start to 1 at
 *             pursuit_gap_full. That share of the soldiers still standing is lost on the way out.
 *   dead    = attacker_dead + wall_dead_max × (wall left after siege engines) + gap_dead_max × pursuit
 *
 * So a close fight costs what it always did, and a weak army thrown at a high wall is wiped out with
 * nobody left to heal. Wounded soldiers still need a free bed; the rest die, as before.
 */
final class CityAssaultLosses
{
    /**
     * @param  array<string, mixed>  $result  BattleSimulator::run() of the assault
     * @param  array<string, float>  $atkBonuses
     * @param  array<string, float>  $defBonuses
     * @param  float  $wallBonus  the wall bonus given to BattleSimulator
     * @param  array<string, mixed>  $config  config('game.battle')
     * @param  int  $hospitalFree  free beds; PHP_INT_MAX when ReinforcementSplitter limits each owner
     * @return array<string, mixed> the same result with the attacker's losses settled
     */
    public static function apply(
        array $result,
        array $atkBonuses,
        array $defBonuses,
        float $wallBonus,
        array $config,
        int $hospitalFree = PHP_INT_MAX,
    ): array {
        $rules = $config['city_assault'] ?? null;
        if ($rules === null || ($result['mode'] ?? '') !== 'pvp') {
            return $result;
        }

        $attacker = $result['attacker'];
        $wallLeft = self::wallLeft($wallBonus, $attacker['stacks'], $config);
        $gap = self::gap($attacker['stacks'], $result['defender']['stacks'], $atkBonuses, $defBonuses, $wallLeft, $config);

        $start = (float) $rules['pursuit_gap_start'];
        $full = max($start + 0.01, (float) $rules['pursuit_gap_full']);
        $pursuit = $result['winner'] === 'attacker'
            ? 0.0
            : min(1.0, max(0.0, ($gap - $start) / ($full - $start)));

        $wallShare = min(1.0, $wallLeft / max(0.01, (float) $rules['wall_full_bonus']));
        $deadRatio = min(1.0, (float) ($config['loss_rules']['pvp']['attacker_dead'] ?? 0.30)
            + (float) $rules['wall_dead_max'] * $wallShare
            + (float) $rules['gap_dead_max'] * $pursuit);

        $beds = max(0, $hospitalFree);
        $stacks = [];
        $totals = ['remaining' => 0, 'wounded' => 0, 'dead' => 0, 'pursued' => 0];
        $power = 0.0;

        foreach ($attacker['stacks'] as $stack) {
            $pursued = (int) round($stack['remaining'] * $pursuit);
            $remaining = $stack['remaining'] - $pursued;
            $lost = $stack['initial'] - $remaining;

            $dead = (int) round($lost * $deadRatio);
            $wounded = min($beds, $lost - $dead);
            $beds -= $wounded;
            $dead = $lost - $wounded;

            $stacks[] = ['remaining' => $remaining, 'wounded' => $wounded, 'dead' => $dead] + $stack;
            $totals['remaining'] += $remaining;
            $totals['wounded'] += $wounded;
            $totals['dead'] += $dead;
            $totals['pursued'] += $pursued;
            $power += $remaining * (2 ** ($stack['tier'] - 1));
        }

        $result['attacker'] = array_merge($attacker, [
            'stacks' => $stacks,
            'remaining_total' => $totals['remaining'],
            'remaining_power' => (int) round($power),
            'wounded_total' => $totals['wounded'],
            'dead_total' => $totals['dead'],
            'pursued_total' => $totals['pursued'],
            'dead_ratio' => round($deadRatio, 4),
        ]);

        return $result;
    }

    /**
     * Puts the pursuit first among the reasons in the report, so a wiped-out army is explained.
     *
     * @param  list<array<string, mixed>>  $reasons
     * @param  array<string, mixed>  $attackerSide
     * @return list<array<string, mixed>>
     */
    public static function explain(array $reasons, array $attackerSide, int $maxReasons): array
    {
        if ((int) ($attackerSide['pursued_total'] ?? 0) <= 0) {
            return $reasons;
        }

        array_unshift($reasons, ['code' => 'pursuit', 'favored' => 'defender']);

        return array_slice($reasons, 0, max(1, $maxReasons));
    }

    /** Siege engines weaken the wall here exactly as they do inside BattleSimulator. */
    private static function wallLeft(float $wallBonus, array $attackers, array $config): float
    {
        $siege = $config['siege'] ?? [];
        $total = array_sum(array_column($attackers, 'initial'));
        $engines = array_sum(array_map(fn ($s) => $s['type'] === 'siege' ? $s['initial'] : 0, $attackers));
        $share = $total > 0 ? $engines / $total : 0.0;
        $ratio = min(1.0, $share / max(0.01, (float) ($siege['wall_reduction_full_share'] ?? 0.20)));

        return max(0.0, $wallBonus) * (1.0 - min(1.0, (float) ($siege['wall_reduction_max'] ?? 0.75)) * $ratio);
    }

    private static function gap(array $atk, array $def, array $atkBonuses, array $defBonuses, float $wallLeft, array $config): float
    {
        // Engines inside a defending city do not fight.
        if ($config['siege']['defender_excludes_siege'] ?? true) {
            $def = array_filter($def, fn ($s) => $s['type'] !== 'siege');
        }
        if ($wallLeft > 0.0) {
            $wallLeft += (float) ($defBonuses['wall_defense'] ?? 0.0);
        }

        $mine = self::strength($atk, $atkBonuses, 0.0, $config);

        return $mine > 0.0 ? self::strength($def, $defBonuses, $wallLeft, $config) / $mine : INF;
    }

    /** Soldiers × tier, with attack and defense bonuses weighing the same. */
    private static function strength(array $stacks, array $bonuses, float $wall, array $config): float
    {
        $sum = 0.0;
        foreach ($stacks as $s) {
            $attack = 1.0 + (float) ($bonuses['all_attack'] ?? 0.0) + (float) ($bonuses["{$s['type']}_attack"] ?? 0.0);
            $defense = 1.0 + (float) ($bonuses['all_defense'] ?? 0.0) + (float) ($bonuses["{$s['type']}_defense"] ?? 0.0) + $wall;
            $sum += $s['initial'] * (float) ($config['tier_stat_mult'][$s['tier']] ?? 1.0) * sqrt($attack * $defense);
        }

        return $sum;
    }
}
