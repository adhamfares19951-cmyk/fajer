<?php

namespace App\Game\Domain;

/**
 * Pure game formulas (CLAUDE.md §5.3). No Laravel inside: balance commands and tests use it directly.
 */
final class Formulas
{
    /** Resource cost of upgrading to level $level (piecewise growth after $afterLevel when provided). */
    public static function cost(
        float $baseCost,
        int $level,
        float $growth = 1.35,
        ?int $afterLevel = null,
        ?float $highGrowth = null,
    ): int {
        self::assertLevel($level);

        if ($afterLevel !== null && $highGrowth !== null && $level > $afterLevel) {
            return (int) round(
                $baseCost * ($growth ** ($afterLevel - 1)) * ($highGrowth ** ($level - $afterLevel))
            );
        }

        return (int) round($baseCost * $growth ** ($level - 1));
    }

    /** Seconds to upgrade to level $level, before bonuses (piecewise growth after $afterLevel when provided). */
    public static function time(
        float $baseSeconds,
        int $level,
        float $growth = 1.45,
        ?int $afterLevel = null,
        ?float $highGrowth = null,
    ): int {
        self::assertLevel($level);

        if ($afterLevel !== null && $highGrowth !== null && $level > $afterLevel) {
            return (int) round(
                $baseSeconds * ($growth ** ($afterLevel - 1)) * ($highGrowth ** ($level - $afterLevel))
            );
        }

        return (int) round($baseSeconds * $growth ** ($level - 1));
    }

    /** Power a building adds at level $level. */
    public static function power(float $basePower, int $level): int
    {
        self::assertLevel($level);

        return (int) round($basePower * $level ** 2);
    }

    /** Resource production per hour of one building at level $level. */
    public static function productionPerHour(int $level, float $base = 100, float $growth = 1.12): float
    {
        if ($level <= 0) {
            return 0.0;
        }

        return $base * $level * $growth ** ($level - 1);
    }

    /**
     * Lazy resource value: min(capacity, amount + rate × hours), never below zero (CLAUDE.md §3.2).
     * A stock already above capacity (e.g. from rewards) is not cut, it just stops growing.
     */
    public static function accrue(
        float $amount,
        float $ratePerHour,
        int $capacity,
        float $elapsedSeconds,
        float $floor = 0.0,
    ): float {
        $elapsedSeconds = max(0.0, $elapsedSeconds);
        $next = $amount + $ratePerHour * ($elapsedSeconds / 3600);

        if ($ratePerHour > 0) {
            $next = $amount >= $capacity ? $amount : min($capacity, $next);
        }

        // Night 2, stage 6: wheat stops at the Warehouse's protected amount. A stock that is
        // already at or below the floor does not move at all, up or down.
        if ($floor > 0.0 && $ratePerHour < 0.0) {
            if ($amount <= $floor) {
                return $amount;
            }
            $next = max($floor, $next);
        }

        return max(0.0, $next);
    }

    /**
     * Seconds until $amount reaches $target at $ratePerHour, or null if it never will
     * (rate ≤ 0 or target above capacity). Powers the "ready in" helper (CLAUDE.md §5.4).
     */
    public static function secondsUntil(float $amount, float $target, float $ratePerHour, int $capacity): ?int
    {
        if ($amount >= $target) {
            return 0;
        }

        if ($ratePerHour <= 0 || $target > $capacity) {
            return null;
        }

        return (int) ceil(($target - $amount) / $ratePerHour * 3600);
    }

    private static function assertLevel(int $level): void
    {
        if ($level < 1) {
            throw new \InvalidArgumentException("Level must be 1 or more, got {$level}.");
        }
    }
}
