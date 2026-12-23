<?php

namespace App\Game\Domain;

/**
 * Pure, framework-free analyzer that explains *why* a battle ended the way it did
 * (type counter, formation counter, heroes, wall/siege, army power, hunger).
 *
 * Strictly read-only: never alters BattleSimulator math or balance numbers.
 */
final class BattleSummary
{
    private const BEATS = [
        'infantry' => 'cavalry',
        'cavalry' => 'archer',
        'archer' => 'infantry',
    ];

    /**
     * @param  array<string, mixed>  $attackerSide  BattleSimulator result['attacker']
     * @param  array<string, mixed>  $defenderSide  BattleSimulator result['defender']
     * @param  array<string, mixed>  $context       Optional metadata: winner, attacker_hero_key, defender_hero_key, attacker_hero_bonus, defender_hero_bonus, wall_bonus, attacker_hungry, defender_hungry
     * @param  array<string, mixed>  $battleCfg     config('game.battle')
     * @param  array<string, mixed>  $thresholds    config('game.mail.reason_thresholds')
     * @return list<array<string, mixed>>
     */
    public static function reasons(
        array $attackerSide,
        array $defenderSide,
        array $context,
        array $battleCfg,
        array $thresholds = [],
    ): array {
        $typeEdgeMin = (float) ($thresholds['type_counter_edge'] ?? 0.12);
        $powerRatioMin = (float) ($thresholds['army_power_ratio'] ?? 1.25);
        $heroEdgeMin = (float) ($thresholds['hero_bonus_edge'] ?? 0.03);
        $maxReasons = max(1, (int) ($thresholds['max_reasons'] ?? 3));

        $winner = (string) ($context['winner'] ?? 'draw');
        $candidates = [];

        // 1. Troop-type counter triangle (infantry > cavalry > archer > infantry).
        $counterScore = self::typeCounterScore(
            $attackerSide['stacks'] ?? [],
            $defenderSide['stacks'] ?? [],
        );
        if (abs($counterScore) >= $typeEdgeMin) {
            $favored = $counterScore > 0 ? 'attacker' : 'defender';
            $candidates[] = [
                'priority' => $favored === $winner ? 100 : 45,
                'weight' => abs($counterScore),
                'reason' => [
                    'code' => 'type_counter',
                    'favored' => $favored,
                    'dominant_type' => self::dominantTriangleType(
                        $favored === 'attacker' ? ($attackerSide['stacks'] ?? []) : ($defenderSide['stacks'] ?? []),
                    ),
                ],
            ];
        }

        // 2. Formation triangle (spearhead > skirmish > shield_wall > spearhead).
        $atkForm = (string) ($attackerSide['formation'] ?? 'balanced');
        $defForm = (string) ($defenderSide['formation'] ?? 'balanced');
        $formBeats = $battleCfg['formation_beats'] ?? [];
        if (($formBeats[$atkForm] ?? null) === $defForm) {
            $candidates[] = [
                'priority' => $winner === 'attacker' ? 95 : 40,
                'weight' => 0.5,
                'reason' => [
                    'code' => 'formation',
                    'favored' => 'attacker',
                    'formation' => $atkForm,
                    'countered' => $defForm,
                ],
            ];
        } elseif (($formBeats[$defForm] ?? null) === $atkForm) {
            $candidates[] = [
                'priority' => $winner === 'defender' ? 95 : 40,
                'weight' => 0.5,
                'reason' => [
                    'code' => 'formation',
                    'favored' => 'defender',
                    'formation' => $defForm,
                    'countered' => $atkForm,
                ],
            ];
        }

        // 3. Hero leadership / hero bonus edge.
        $atkHeroKey = $context['attacker_hero_key'] ?? null;
        $defHeroKey = $context['defender_hero_key'] ?? null;
        $atkHeroBonus = (float) ($context['attacker_hero_bonus'] ?? ($atkHeroKey ? 0.08 : 0.0));
        $defHeroBonus = (float) ($context['defender_hero_bonus'] ?? ($defHeroKey ? 0.08 : 0.0));
        $heroDiff = $atkHeroBonus - $defHeroBonus;
        if (abs($heroDiff) >= $heroEdgeMin || ($atkHeroKey !== null && $defHeroKey === null) || ($defHeroKey !== null && $atkHeroKey === null)) {
            $favored = $heroDiff >= 0 ? 'attacker' : 'defender';
            $heroKey = $favored === 'attacker' ? $atkHeroKey : $defHeroKey;
            if ($heroKey !== null || abs($heroDiff) >= $heroEdgeMin) {
                $candidates[] = [
                    'priority' => $favored === $winner ? 90 : 35,
                    'weight' => max(0.05, abs($heroDiff)),
                    'reason' => array_filter([
                        'code' => 'heroes',
                        'favored' => $favored,
                        'hero_key' => $heroKey,
                    ], fn ($v) => $v !== null),
                ];
            }
        }

        // 4. City wall vs siege engines.
        $wallBonus = (float) ($context['wall_bonus'] ?? 0.0);
        if ($wallBonus > 0.0) {
            $atkSiege = self::siegeShare($attackerSide['stacks'] ?? []);
            if ($atkSiege >= 0.10) {
                $candidates[] = [
                    'priority' => $winner === 'attacker' ? 88 : 50,
                    'weight' => $atkSiege,
                    'reason' => [
                        'code' => 'siege_wall',
                        'favored' => 'attacker',
                    ],
                ];
            } else {
                $candidates[] = [
                    'priority' => $winner === 'defender' ? 88 : 50,
                    'weight' => $wallBonus,
                    'reason' => [
                        'code' => 'wall',
                        'favored' => 'defender',
                    ],
                ];
            }
        }

        // 5. Hunger penalty (-20% attack).
        $atkHungry = (bool) ($context['attacker_hungry'] ?? false);
        $defHungry = (bool) ($context['defender_hungry'] ?? false);
        if ($atkHungry !== $defHungry) {
            $favored = $atkHungry ? 'defender' : 'attacker';
            $candidates[] = [
                'priority' => $favored === $winner ? 85 : 30,
                'weight' => 0.2,
                'reason' => [
                    'code' => 'hungry',
                    'favored' => $favored,
                ],
            ];
        }

        // 6. Initial army power advantage.
        $atkPwr = max(1, (int) ($attackerSide['initial_power'] ?? 0));
        $defPwr = max(1, (int) ($defenderSide['initial_power'] ?? 0));
        $ratio = max($atkPwr, $defPwr) / min($atkPwr, $defPwr);
        if ($ratio >= $powerRatioMin) {
            $favored = $atkPwr >= $defPwr ? 'attacker' : 'defender';
            $candidates[] = [
                'priority' => $favored === $winner ? 80 : 25,
                'weight' => $ratio,
                'reason' => [
                    'code' => 'army_size',
                    'favored' => $favored,
                ],
            ];
        }

        usort($candidates, function (array $a, array $b): int {
            if ($a['priority'] !== $b['priority']) {
                return $b['priority'] <=> $a['priority'];
            }

            return $b['weight'] <=> $a['weight'];
        });

        $reasons = array_map(
            fn (array $c) => $c['reason'],
            array_slice($candidates, 0, $maxReasons),
        );

        if ($reasons === []) {
            $reasons[] = [
                'code' => 'even_match',
                'favored' => $winner === 'draw' ? 'none' : $winner,
            ];
        }

        return $reasons;
    }

    /**
     * Net triangle counter score in [-1.0, +1.0]: positive favors attacker, negative favors defender.
     *
     * @param  list<array<string, mixed>>  $atkStacks
     * @param  list<array<string, mixed>>  $defStacks
     */
    private static function typeCounterScore(array $atkStacks, array $defStacks): float
    {
        $atkShares = self::triangleShares($atkStacks);
        $defShares = self::triangleShares($defStacks);
        if ($atkShares === [] || $defShares === []) {
            return 0.0;
        }

        $score = 0.0;
        foreach ($atkShares as $aType => $aShare) {
            foreach ($defShares as $dType => $dShare) {
                if ((self::BEATS[$aType] ?? null) === $dType) {
                    $score += $aShare * $dShare;
                } elseif ((self::BEATS[$dType] ?? null) === $aType) {
                    $score -= $aShare * $dShare;
                }
            }
        }

        return $score;
    }

    /**
     * @param  list<array<string, mixed>>  $stacks
     * @return array<string, float>
     */
    private static function triangleShares(array $stacks): array
    {
        $counts = ['infantry' => 0, 'cavalry' => 0, 'archer' => 0];
        $total = 0;
        foreach ($stacks as $s) {
            $type = (string) ($s['type'] ?? '');
            $cnt = (int) ($s['initial'] ?? $s['count'] ?? 0);
            if ($cnt <= 0 || ! isset($counts[$type])) {
                continue;
            }
            $counts[$type] += $cnt;
            $total += $cnt;
        }
        if ($total <= 0) {
            return [];
        }

        return array_map(fn (int $c) => $c / $total, $counts);
    }

    /** @param list<array<string, mixed>> $stacks */
    private static function dominantTriangleType(array $stacks): string
    {
        $shares = self::triangleShares($stacks);
        if ($shares === []) {
            return 'infantry';
        }
        arsort($shares);

        return (string) array_key_first($shares);
    }

    /** @param list<array<string, mixed>> $stacks */
    private static function siegeShare(array $stacks): float
    {
        $total = 0;
        $siege = 0;
        foreach ($stacks as $s) {
            $cnt = (int) ($s['initial'] ?? $s['count'] ?? 0);
            if ($cnt <= 0) {
                continue;
            }
            $total += $cnt;
            if (($s['type'] ?? '') === 'siege') {
                $siege += $cnt;
            }
        }

        return $total > 0 ? $siege / $total : 0.0;
    }
}
