<?php

namespace App\Game\Domain;

use Random\Engine\Mt19937;
use Random\Randomizer;

/**
 * Pure, framework-free, seeded 6-round battle simulator (CLAUDE.md §3.5 & §10).
 *
 * Damage is split by defender HP share (units_d * hp_d / sum(units * hp)):
 *   raw    = units_a * attack_a * counter(a,d) * (1 + attack_bonus_a) * rng
 *   dealt  = raw * share_d * attack_a / (attack_a + defense_d * (1 + defense_bonus_d)) * round_factor
 *   losses = dealt / hp_d
 */
final class BattleSimulator
{
    private const BEATS = [
        'infantry' => 'cavalry',
        'cavalry' => 'archer',
        'archer' => 'infantry',
    ];

    /**
     * @param  array<string, mixed>  $attacker  {troops: list<{type, tier, count}>, formation?: string, bonuses?: array<string, float>, hungry?: bool, hospital_free?: int}
     * @param  array<string, mixed>  $defender  {troops: list<{type, tier, count}>, formation?: string, bonuses?: array<string, float>, hungry?: bool, hospital_free?: int, wall_bonus?: float}
     * @param  array<string, mixed>  $config    config('game.battle')
     * @return array<string, mixed>
     */
    public static function run(
        array $attacker,
        array $defender,
        array $config,
        string $mode = 'pve',
        ?int $seed = null,
    ): array {
        $seed ??= random_int(1, 2_000_000_000);
        $rng = new Randomizer(new Mt19937($seed));

        $rounds = (int) ($config['rounds'] ?? 6);
        $roundFactor = (float) ($config['round_factor'] ?? 0.18);
        $variance = (float) ($config['rng_variance'] ?? 0.05);
        $battleVariance = (float) ($config['battle_rng_variance'] ?? 0.0);
        $atkMomentum = $battleVariance > 0.0
            ? 1.0 + ($rng->getInt(-1000, 1000) / 1000.0) * $battleVariance
            : 1.0;
        $defMomentum = $battleVariance > 0.0
            ? 1.0 + ($rng->getInt(-1000, 1000) / 1000.0) * $battleVariance
            : 1.0;

        $atkUnits = self::normalizeStacks($attacker['troops'] ?? [], $config);
        $defAllUnits = self::normalizeStacks($defender['troops'] ?? [], $config);

        // Defending siege (city or allied garrison) never enters defense combat:
        // it remains parked in the Barracks (0 killed, 0 wounded, 0 looted).
        $excludeDefSiege = (bool) (($config['siege']['defender_excludes_siege'] ?? true)
            && ($defender['exclude_siege'] ?? true));
        $defUnits = [];
        $defShelteredSiege = [];
        foreach ($defAllUnits as $k => $stack) {
            if ($excludeDefSiege && $stack['type'] === 'siege') {
                $defShelteredSiege[$k] = $stack;
            } else {
                $defUnits[$k] = $stack;
            }
        }

        $atkInitial = $atkUnits;
        $defInitial = $defUnits;

        $atkFormation = (string) ($attacker['formation'] ?? 'balanced');
        $defFormation = (string) ($defender['formation'] ?? 'balanced');
        $atkFormMod = $config['formations'][$atkFormation] ?? $config['formations']['balanced'];
        $defFormMod = $config['formations'][$defFormation] ?? $config['formations']['balanced'];

        $atkBonuses = $attacker['bonuses'] ?? [];
        $defBonuses = $defender['bonuses'] ?? [];
        $atkHungry = (bool) ($attacker['hungry'] ?? false);
        $defHungry = (bool) ($defender['hungry'] ?? false);
        $wallBonus = (float) ($defender['wall_bonus'] ?? 0.0);
        $trapBonus = (float) ($defender['traps'] ?? 0.0);

        $roundLog = [];
        $atkCarry = array_fill_keys(array_keys($atkUnits), 0.0);
        $defCarry = array_fill_keys(array_keys($defUnits), 0.0);

        for ($r = 1; $r <= $rounds; $r++) {
            $atkAliveTotal = self::totalCount($atkUnits);
            $defAliveTotal = self::totalCount($defUnits);
            if ($atkAliveTotal <= 0 || $defAliveTotal <= 0) {
                break;
            }

            $atkRng = 1.0 + ($rng->getInt(-1000, 1000) / 1000.0) * $variance;
            $defRng = 1.0 + ($rng->getInt(-1000, 1000) / 1000.0) * $variance;

            // Simultaneous strikes: compute both sides' losses before applying either.
            $atkFormCounter = self::formationCounterMultiplier($atkFormation, $defFormation, $config);
            $defFormCounter = self::formationCounterMultiplier($defFormation, $atkFormation, $config);

            $effectiveWall = self::effectiveWallBonus($wallBonus, $atkUnits, $config)
                + self::effectiveTrapBonus($trapBonus, $atkUnits, $config);

            $defLosses = self::strike(
                $atkUnits,
                $defUnits,
                $atkBonuses,
                $defBonuses,
                $atkFormation,
                $atkFormMod,
                $defFormMod,
                $atkHungry,
                $effectiveWall,
                $r,
                $roundFactor,
                $atkRng * $atkMomentum * $atkFormCounter,
                $config,
                $defCarry,
                attackerIsOffensive: true,
            );

            $atkLosses = self::strike(
                $defUnits,
                $atkUnits,
                $defBonuses,
                $atkBonuses,
                $defFormation,
                $defFormMod,
                $atkFormMod,
                $defHungry,
                0.0,
                $r,
                $roundFactor,
                $defRng * $defMomentum * $defFormCounter,
                $config,
                $atkCarry,
                attackerIsOffensive: false,
            );

            foreach ($defLosses as $k => $lost) {
                $defUnits[$k]['count'] = max(0, $defUnits[$k]['count'] - $lost);
            }
            foreach ($atkLosses as $k => $lost) {
                $atkUnits[$k]['count'] = max(0, $atkUnits[$k]['count'] - $lost);
            }

            $roundLog[] = [
                'round' => $r,
                'attacker_remaining' => self::countsByType($atkUnits),
                'defender_remaining' => self::countsByType($defUnits),
                'attacker_losses' => self::lossesByType($atkUnits, $atkLosses),
                'defender_losses' => self::lossesByType($defUnits, $defLosses),
                'attacker_power' => self::remainingPower($atkUnits),
                'defender_power' => self::remainingPower($defUnits),
            ];
        }

        $atkPower = self::remainingPower($atkUnits);
        $defPower = self::remainingPower($defUnits);
        $atkInitPower = self::remainingPower($atkInitial);
        $defInitPower = self::remainingPower($defInitial);

        // Winner: wiping out the opponent wins immediately; otherwise higher surviving power ratio wins (ties = draw).
        if ($atkPower <= 0 && $defPower <= 0) {
            $winner = 'draw';
        } elseif ($atkPower <= 0) {
            $winner = 'defender';
        } elseif ($defPower <= 0) {
            $winner = 'attacker';
        } else {
            $atkRatio = $atkPower / max(1, $atkInitPower);
            $defRatio = $defPower / max(1, $defInitPower);
            $diff = round($atkRatio - $defRatio, 5);
            $winner = $diff > 0 ? 'attacker' : ($diff < 0 ? 'defender' : 'draw');
        }

        $atkLossSplit = self::splitLosses(
            $atkInitial,
            $atkUnits,
            $mode,
            isAttacker: true,
            hospitalFree: (int) ($attacker['hospital_free'] ?? PHP_INT_MAX),
            config: $config,
        );

        $defLossSplit = self::splitLosses(
            $defInitial,
            $defUnits,
            $mode,
            isAttacker: false,
            hospitalFree: (int) ($defender['hospital_free'] ?? PHP_INT_MAX),
            config: $config,
        );

        // Append sheltered defending siege stacks as 100% intact (0 wounded, 0 dead) so city/garrison sync preserves them.
        foreach ($defShelteredSiege as $sheltered) {
            $defLossSplit['stacks'][] = [
                'type' => $sheltered['type'],
                'tier' => $sheltered['tier'],
                'initial' => $sheltered['count'],
                'remaining' => $sheltered['count'],
                'wounded' => 0,
                'dead' => 0,
            ];
        }

        return [
            'seed' => $seed,
            'mode' => $mode,
            'winner' => $winner,
            'rounds_played' => count($roundLog),
            'attacker' => [
                'formation' => $atkFormation,
                'initial_power' => self::remainingPower($atkInitial),
                'remaining_power' => $atkPower,
                'initial_total' => self::totalCount($atkInitial),
                'remaining_total' => self::totalCount($atkUnits),
                'wounded_total' => $atkLossSplit['wounded_total'],
                'dead_total' => $atkLossSplit['dead_total'],
                'stacks' => $atkLossSplit['stacks'],
            ],
            'defender' => [
                'formation' => $defFormation,
                'initial_power' => self::remainingPower($defInitial),
                'remaining_power' => $defPower,
                'initial_total' => self::totalCount($defInitial),
                'remaining_total' => self::totalCount($defUnits),
                'wounded_total' => $defLossSplit['wounded_total'],
                'dead_total' => $defLossSplit['dead_total'],
                'stacks' => $defLossSplit['stacks'],
            ],
            'round_log' => $roundLog,
        ];
    }

    /**
     * @param  list<array<string, mixed>>  $troops
     * @param  array<string, mixed>  $config
     * @return array<string, array{type: string, tier: int, count: int, attack: float, defense: float, hp: float, power: float}>
     */
    private static function normalizeStacks(array $troops, array $config): array
    {
        $stacks = [];
        $unitStats = $config['unit_stats'];
        $tierMults = $config['tier_stat_mult'];

        foreach ($troops as $row) {
            $type = (string) ($row['type'] ?? '');
            $tier = max(1, min(5, (int) ($row['tier'] ?? 1)));
            $count = max(0, (int) ($row['count'] ?? 0));

            if ($count <= 0 || ! isset($unitStats[$type])) {
                continue;
            }

            $key = "{$type}:{$tier}";
            $mult = (float) ($tierMults[$tier] ?? 1.0);
            $base = $unitStats[$type];

            if (! isset($stacks[$key])) {
                $stacks[$key] = [
                    'type' => $type,
                    'tier' => $tier,
                    'count' => 0,
                    'attack' => (float) $base['attack'] * $mult,
                    'defense' => (float) $base['defense'] * $mult,
                    'hp' => (float) $base['hp'] * $mult,
                    'power' => (float) (2 ** ($tier - 1)),
                ];
            }
            $stacks[$key]['count'] += $count;
        }

        return $stacks;
    }

    /**
     * Compute losses dealt by $attackers to $defenders in one round.
     *
     * @param  array<string, array{type: string, tier: int, count: int, attack: float, defense: float, hp: float, power: float}>  $attackers
     * @param  array<string, array{type: string, tier: int, count: int, attack: float, defense: float, hp: float, power: float}>  $defenders
     * @param  array<string, float>  $atkBonuses
     * @param  array<string, float>  $defBonuses
     * @param  array<string, float>  $atkForm
     * @param  array<string, float>  $defForm
     * @param  array<string, mixed>  $config
     * @return array<string, int> defender stack key => units lost
     */
    private static function strike(
        array $attackers,
        array $defenders,
        array $atkBonuses,
        array $defBonuses,
        string $atkFormation,
        array $atkForm,
        array $defForm,
        bool $atkHungry,
        float $wallBonus,
        int $round,
        float $roundFactor,
        float $rngFactor,
        array $config,
        array &$dmgCarry,
        bool $attackerIsOffensive = true,
    ): array {
        $totalDefHp = 0.0;
        foreach ($defenders as $d) {
            $totalDefHp += $d['count'] * $d['hp'];
        }
        if ($totalDefHp <= 0.0) {
            return [];
        }

        $counterBonus = (float) ($config['counter_bonus'] ?? 1.25);
        $counterPenalty = (float) ($config['counter_penalty'] ?? 0.80);
        $hungryPenalty = $atkHungry ? (float) ($config['hungry_attack_penalty'] ?? 0.20) : 0.0;

        $siegeCfg = $config['siege'] ?? [];
        $bombardRounds = (int) ($siegeCfg['bombard_rounds'] ?? 2);
        $bombardAtkMult = (float) ($siegeCfg['bombard_attack_mult'] ?? 1.24);
        $bombardRampShare = max(0.01, (float) ($siegeCfg['bombard_ramp_share'] ?? 0.10));
        $backlineDmgMult = (float) ($siegeCfg['backline_damage_mult'] ?? 0.80);
        $optimalMaxShare = (float) ($siegeCfg['optimal_max_share'] ?? 0.25);
        $midExposedShare = (float) ($siegeCfg['mid_exposed_share'] ?? 0.50);
        $midExposureFactor = (float) ($siegeCfg['mid_exposure_factor'] ?? 0.12);
        $midExposureCurve = (float) ($siegeCfg['mid_exposure_curve'] ?? 0.65);
        $fullExposedShare = (float) ($siegeCfg['full_exposed_share'] ?? 0.85);
        $exposedDmgMult = (float) ($siegeCfg['exposed_damage_mult'] ?? 1.50);
        $exposedAtkMult = (float) ($siegeCfg['exposed_attack_mult'] ?? 0.72);
        $spearheadVsSiege = (float) ($siegeCfg['spearhead_vs_siege_bonus'] ?? 0.25);

        $atkSiegeShare = self::siegeShare($attackers);
        $defSiegeShare = self::siegeShare($defenders);
        $atkExposure = self::siegeExposure($atkSiegeShare, $optimalMaxShare, $midExposedShare, $midExposureFactor, $fullExposedShare, $midExposureCurve);
        $defExposure = self::siegeExposure($defSiegeShare, $optimalMaxShare, $midExposedShare, $midExposureFactor, $fullExposedShare, $midExposureCurve);

        // Relative battlefield frontage: when both sides have equal power, scale is 1.0.
        // A larger army engages with (minPower / ownPower)^(1 - frontage_exponent) so headcount
        // doesn't snowball quadratically and drown out heroes, gear, counters, and formations.
        $frontageExp = (float) ($config['frontage_exponent'] ?? 1.0);
        $atkPow = self::remainingPower($attackers);
        $defPow = self::remainingPower($defenders);
        $minPow = min($atkPow, $defPow);
        $frontageScale = ($frontageExp < 1.0 && $atkPow > $minPow && $minPow > 0)
            ? (($minPow / $atkPow) ** (1.0 - $frontageExp))
            : 1.0;

        $damageByDefKey = array_fill_keys(array_keys($defenders), 0.0);

        foreach ($attackers as $a) {
            if ($a['count'] <= 0) {
                continue;
            }

            $typeA = $a['type'];
            $atkBonus = (float) ($atkBonuses['all_attack'] ?? 0.0)
                + (float) ($atkBonuses["{$typeA}_attack"] ?? 0.0);

            if ($typeA === 'cavalry' && $round <= 2) {
                $atkBonus += (float) ($atkForm['cavalry_attack_r12'] ?? 0.0);
            }

            $atkMult = max(0.1, (1.0 + $atkBonus) * (1.0 - $hungryPenalty) * (1.0 + (float) ($atkForm['damage_dealt'] ?? 0.0)));

            if ($typeA === 'siege') {
                $ramp = min(1.0, $atkSiegeShare / $bombardRampShare);
                $effBombard = 1.0 + ($bombardAtkMult - 1.0) * $ramp;
                $baseRoundMult = $round <= $bombardRounds ? $effBombard : 1.0;
                $siegeAtkMult = $baseRoundMult - ($baseRoundMult - $exposedAtkMult) * $atkExposure;
                $atkMult *= $siegeAtkMult;
            }

            foreach ($defenders as $dKey => $d) {
                if ($d['count'] <= 0) {
                    continue;
                }

                $typeD = $d['type'];
                $shareD = ($d['count'] * $d['hp']) / $totalDefHp;
                $counter = self::counterMultiplier($typeA, $typeD, $counterBonus, $counterPenalty);

                $defBonus = (float) ($defBonuses['all_defense'] ?? 0.0)
                    + (float) ($defBonuses["{$typeD}_defense"] ?? 0.0)
                    + $wallBonus
                    + ($wallBonus > 0 ? (float) ($defBonuses['wall_defense'] ?? 0.0) : 0.0);

                if ($typeD === 'infantry') {
                    $defBonus += (float) ($defForm['infantry_defense'] ?? 0.0);
                }

                $raw = ($a['count'] * $frontageScale) * $a['attack'] * $counter * $atkMult * $rngFactor;
                $effDef = $d['defense'] * max(0.1, 1.0 + $defBonus);
                $mitigation = $a['attack'] / ($a['attack'] + $effDef);

                $takenMod = 1.0 + (float) ($defForm['damage_taken'] ?? 0.0);
                if ($typeD === 'archer') {
                    $takenMod += (float) ($defForm['archer_damage_taken'] ?? 0.0);
                } elseif ($typeD === 'cavalry') {
                    $takenMod += (float) ($defForm['cavalry_damage_taken'] ?? 0.0);
                }

                $siegeTakenMult = 1.0;
                if ($typeD === 'siege') {
                    // Smoothly ramps from backlineDmgMult (<=25% siege) up to exposedDmgMult (x1.50 at >=50% siege).
                    $siegeTakenMult = $backlineDmgMult + ($exposedDmgMult - $backlineDmgMult) * $defExposure;
                    if ($atkFormation === 'spearhead') {
                        $siegeTakenMult *= (1.0 + $spearheadVsSiege);
                    }
                }

                $dealt = $raw * $shareD * $mitigation * $roundFactor * max(0.1, $takenMod) * $siegeTakenMult;
                $damageByDefKey[$dKey] += $dealt;
            }
        }

        $losses = [];
        foreach ($defenders as $dKey => $d) {
            if ($d['count'] <= 0) {
                $losses[$dKey] = 0;
                continue;
            }
            $totalDmg = $damageByDefKey[$dKey] + ($dmgCarry[$dKey] ?? 0.0);
            $lost = (int) floor($totalDmg / $d['hp']);
            $dmgCarry[$dKey] = $totalDmg - ($lost * $d['hp']);
            $losses[$dKey] = min($d['count'], max(0, $lost));
        }

        return $losses;
    }

    private static function counterMultiplier(string $atkType, string $defType, float $bonus, float $penalty): float
    {
        if ((self::BEATS[$atkType] ?? '') === $defType) {
            return $bonus;
        }
        if ((self::BEATS[$defType] ?? '') === $atkType) {
            return $penalty;
        }

        return 1.0;
    }

    /** @param array<string, mixed> $config */
    private static function formationCounterMultiplier(string $atkForm, string $defForm, array $config): float
    {
        $beats = $config['formation_beats'] ?? [];
        if (($beats[$atkForm] ?? '') === $defForm) {
            return (float) ($config['formation_counter_bonus'] ?? 1.0);
        }
        if (($beats[$defForm] ?? '') === $atkForm) {
            return (float) ($config['formation_counter_penalty'] ?? 1.0);
        }

        return 1.0;
    }

    /**
     * Split total losses into wounded and dead according to CLAUDE.md §10.4 and hospital room.
     *
     * @param  array<string, array{type: string, tier: int, count: int, attack: float, defense: float, hp: float, power: float}>  $initial
     * @param  array<string, array{type: string, tier: int, count: int, attack: float, defense: float, hp: float, power: float}>  $final
     * @param  array<string, mixed>  $config
     * @return array{wounded_total: int, dead_total: int, stacks: list<array{type: string, tier: int, initial: int, remaining: int, wounded: int, dead: int}>}
     */
    private static function splitLosses(
        array $initial,
        array $final,
        string $mode,
        bool $isAttacker,
        int $hospitalFree,
        array $config,
    ): array {
        $rules = $config['loss_rules'][$mode] ?? $config['loss_rules']['pve'];
        $hospitalLeft = max(0, $hospitalFree);
        $woundedTotal = 0;
        $deadTotal = 0;
        $stacks = [];

        foreach ($initial as $key => $init) {
            $rem = $final[$key]['count'] ?? 0;
            $lost = max(0, $init['count'] - $rem);

            $dead = 0;
            $wounded = 0;

            if ($lost > 0) {
                if ($mode === 'pve') {
                    if ($isAttacker) {
                        $wounded = $lost; // 0% dead, 100% wounded in PvE
                    } else {
                        $dead = $lost;
                    }
                } elseif ($mode === 'kingdom_war') {
                    $wounded = $lost; // 0% dead
                } else {
                    // PvP
                    if ($isAttacker) {
                        $baseDead = (int) round($lost * (float) ($rules['attacker_dead'] ?? 0.30));
                        $wantWounded = $lost - $baseDead;
                        $fitHospital = min($hospitalLeft, $wantWounded);
                        $overflow = $wantWounded - $fitHospital;
                        $hospitalLeft -= $fitHospital;
                        $wounded = $fitHospital;
                        $dead = $baseDead + $overflow;
                    } else {
                        // Defender in own city: 0% dead while hospital has room, then 50% of excess dies.
                        $fitHospital = min($hospitalLeft, $lost);
                        $hospitalLeft -= $fitHospital;
                        $excess = $lost - $fitHospital;
                        $excessDead = (int) round($excess * (float) ($rules['defender_excess_dead'] ?? 0.50));
                        $wounded = $fitHospital;
                        $dead = $excessDead;
                        $rem += ($excess - $excessDead);
                    }
                }
            }

            $woundedTotal += $wounded;
            $deadTotal += $dead;

            $stacks[] = [
                'type' => $init['type'],
                'tier' => $init['tier'],
                'initial' => $init['count'],
                'remaining' => $rem,
                'wounded' => $wounded,
                'dead' => $dead,
            ];
        }

        return [
            'wounded_total' => $woundedTotal,
            'dead_total' => $deadTotal,
            'stacks' => $stacks,
        ];
    }

    /** @param array<string, array{count: int}> $units */
    private static function totalCount(array $units): int
    {
        $sum = 0;
        foreach ($units as $u) {
            $sum += $u['count'];
        }

        return $sum;
    }

    /** @param array<string, array{count: int, power: float}> $units */
    private static function remainingPower(array $units): int
    {
        $sum = 0.0;
        foreach ($units as $u) {
            $sum += $u['count'] * $u['power'];
        }

        return (int) round($sum);
    }

    /** @param array<string, array{type: string, count: int}> $units */
    private static function frontlineRatio(array $units): float
    {
        $total = 0;
        $frontline = 0;
        foreach ($units as $u) {
            if ($u['count'] <= 0) {
                continue;
            }
            $total += $u['count'];
            if ($u['type'] !== 'siege') {
                $frontline += $u['count'];
            }
        }

        return $total > 0 ? ($frontline / $total) : 1.0;
    }

    /**
     * Smooth piecewise exposure curve:
     * 0.0 at <= optimalMax (25%), ramps gently to midFactor (0.16) at midShare (50%),
     * then accelerates to 1.0 at fullShare (85%+) so pure/90% siege is still crushed.
     */
    private static function siegeExposure(
        float $share,
        float $optimalMax,
        float $midShare,
        float $midFactor,
        float $fullShare,
        float $midCurve = 0.65,
    ): float {
        if ($share <= $optimalMax) {
            return 0.0;
        }
        if ($share <= $midShare) {
            $span = max(0.01, $midShare - $optimalMax);
            $t = ($share - $optimalMax) / $span;

            return ($t ** $midCurve) * $midFactor;
        }
        $upperSpan = max(0.01, $fullShare - $midShare);

        return min(1.0, $midFactor + (($share - $midShare) / $upperSpan) * (1.0 - $midFactor));
    }

    /** @param array<string, array{type: string, count: int}> $units */
    private static function siegeShare(array $units): float
    {
        $total = 0;
        $siege = 0;
        foreach ($units as $u) {
            if ($u['count'] <= 0) {
                continue;
            }
            $total += $u['count'];
            if ($u['type'] === 'siege') {
                $siege += $u['count'];
            }
        }

        return $total > 0 ? ($siege / $total) : 0.0;
    }

    /**
     * Reduce defender wall_bonus proportionally to attacker siege share up to config cap.
     *
     * @param  array<string, array{type: string, count: int}>  $attackers
     * @param  array<string, mixed>  $config
     */
    private static function effectiveWallBonus(float $wallBonus, array $attackers, array $config): float
    {
        if ($wallBonus <= 0.0) {
            return 0.0;
        }
        $siegeCfg = $config['siege'] ?? [];
        $fullShare = max(0.01, (float) ($siegeCfg['wall_reduction_full_share'] ?? 0.20));
        $maxReduction = min(1.0, max(0.0, (float) ($siegeCfg['wall_reduction_max'] ?? 0.75)));
        $share = self::siegeShare($attackers);
        if ($share <= 0.0) {
            return $wallBonus;
        }

        $ratio = min(1.0, $share / $fullShare);

        return $wallBonus * (1.0 - ($maxReduction * $ratio));
    }

    /**
     * Phase 2 traps hook: reduces defender trap bonus cleanly when attacker brings siege engines.
     *
     * @param  array<string, array{type: string, count: int}>  $attackers
     * @param  array<string, mixed>  $config
     */
    private static function effectiveTrapBonus(float $trapBonus, array $attackers, array $config): float
    {
        if ($trapBonus <= 0.0) {
            return 0.0;
        }
        $siegeCfg = $config['siege'] ?? [];
        $fullShare = max(0.01, (float) ($siegeCfg['wall_reduction_full_share'] ?? 0.20));
        $maxReduction = min(1.0, max(0.0, (float) ($siegeCfg['trap_reduction_max'] ?? 0.50)));
        $share = self::siegeShare($attackers);
        if ($share <= 0.0) {
            return $trapBonus;
        }

        $ratio = min(1.0, $share / $fullShare);

        return $trapBonus * (1.0 - ($maxReduction * $ratio));
    }

    /**
     * @param  array<string, array{type: string, count: int}>  $units
     * @return array<string, int>
     */
    private static function countsByType(array $units): array
    {
        $out = ['infantry' => 0, 'archer' => 0, 'cavalry' => 0, 'siege' => 0];
        foreach ($units as $u) {
            $out[$u['type']] = ($out[$u['type']] ?? 0) + $u['count'];
        }

        return $out;
    }

    /**
     * @param  array<string, array{type: string}>  $units
     * @param  array<string, int>  $losses
     * @return array<string, int>
     */
    private static function lossesByType(array $units, array $losses): array
    {
        $out = ['infantry' => 0, 'archer' => 0, 'cavalry' => 0, 'siege' => 0];
        foreach ($losses as $k => $lost) {
            $type = $units[$k]['type'] ?? null;
            if ($type !== null) {
                $out[$type] = ($out[$type] ?? 0) + $lost;
            }
        }

        return $out;
    }
}
