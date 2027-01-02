<?php

namespace App\Game\Domain;

/**
 * Night 4 / stage 4: the war questions, answered by running the real battle engine.
 *
 * Nothing here changes the game. BattleSimulator is called exactly as the game calls it, with a
 * modified copy of the battle config and with bonus maps built here in memory, so a question can be
 * asked without touching server/config/game or the simulator itself.
 *
 * What is exact and what is a model:
 * - The battle itself (rounds, triangle, formations, losses, the dead/wounded split) is exact: it is
 *   the same code that runs in a real fight, with a fixed seed.
 * - The hero contribution is a MODEL. A hero in a real march adds its city skills through
 *   BonusResolver; here a hero is worth a flat attack and defense fraction (see HERO_* below) so the
 *   question "what does one more hero change" has a number. The same is true for the hero load and
 *   for the proposed war hall: they are modelled as bonuses, not read from a building.
 */
class WarSimulation
{
    /** One city hero is worth this much attack and defense in the model. */
    public const HERO_ATTACK = 0.06;

    public const HERO_DEFENSE = 0.06;

    /** The global cap BonusResolver enforces on a single stat. */
    public const BONUS_CAP = 0.35;

    /** Troops one hero adds to what a march can carry, in the model. */
    public const HERO_LOAD_TROOPS = 100;

    /**
     * Run $battles fights and report how often the attacker won, and what it lost.
     *
     * @param  list<array{type: string, tier: int, count: int}>  $atk
     * @param  list<array{type: string, tier: int, count: int}>  $def
     * @param  array<string, mixed>  $cfg
     * @param  array<string, float>  $atkBonuses
     * @param  array<string, float>  $defBonuses
     * @return array{win: float, draw: float, dead: float, wounded: float}
     */
    public static function batch(
        array $atk,
        string $atkFormation,
        array $def,
        string $defFormation,
        array $cfg,
        int $battles,
        array $atkBonuses = [],
        array $defBonuses = [],
        float $wallBonus = 0.0,
        int $seedBase = 1,
        int $atkHospitalFree = PHP_INT_MAX,
        int $defHospitalFree = PHP_INT_MAX,
        string $mode = 'pvp',
    ): array {
        $wins = 0;
        $draws = 0;
        $dead = 0.0;
        $wounded = 0.0;

        for ($i = 0; $i < $battles; $i++) {
            $result = BattleSimulator::run(
                [
                    'troops' => $atk,
                    'formation' => $atkFormation,
                    'bonuses' => $atkBonuses,
                    'hospital_free' => $atkHospitalFree,
                ],
                [
                    'troops' => $def,
                    'formation' => $defFormation,
                    'bonuses' => $defBonuses,
                    'wall_bonus' => $wallBonus,
                    'hospital_free' => $defHospitalFree,
                ],
                $cfg,
                mode: $mode,
                seed: $seedBase + $i,
            );

            if ($result['winner'] === 'attacker') {
                $wins++;
            } elseif ($result['winner'] === 'draw') {
                $draws++;
            }

            $dead += (float) $result['attacker']['dead_total'];
            $wounded += (float) $result['attacker']['wounded_total'];
        }

        return [
            'win' => ($wins / $battles) * 100,
            'draw' => ($draws / $battles) * 100,
            'dead' => $dead / $battles,
            'wounded' => $wounded / $battles,
        ];
    }

    /**
     * A balanced army of $size troops at $tier.
     *
     * @return list<array{type: string, tier: int, count: int}>
     */
    public static function balanced(int $size, int $tier): array
    {
        $third = intdiv($size, 3);

        return [
            ['type' => 'infantry', 'tier' => $tier, 'count' => $third],
            ['type' => 'archer', 'tier' => $tier, 'count' => $third],
            ['type' => 'cavalry', 'tier' => $tier, 'count' => $size - 2 * $third],
        ];
    }

    /** What $heroes heroes are worth in the model, capped like the game caps it. */
    public static function heroBonuses(int $heroes): array
    {
        $raw = self::HERO_ATTACK * $heroes;

        return [
            'all_attack' => min(self::BONUS_CAP, $raw),
            'all_defense' => min(self::BONUS_CAP, self::HERO_DEFENSE * $heroes),
        ];
    }

    /** The army a march with $heroes heroes can carry, in the model. */
    public static function withHeroLoad(array $troops, int $heroes): array
    {
        $extra = $heroes * self::HERO_LOAD_TROOPS;
        if ($extra <= 0) {
            return $troops;
        }

        // The extra load goes to the first stack, so the comparison is "same army plus porters".
        $troops[0]['count'] += $extra;

        return $troops;
    }
}
