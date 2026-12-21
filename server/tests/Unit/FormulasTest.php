<?php

namespace Tests\Unit;

use App\Game\Domain\Formulas;
use PHPUnit\Framework\TestCase;

/** Values must match the tables in CLAUDE.md §5.3. */
class FormulasTest extends TestCase
{
    public function test_cost_grows_by_1_35_per_level(): void
    {
        $this->assertSame(100, Formulas::cost(100, 1));
        $this->assertSame(135, Formulas::cost(100, 2));
        $this->assertSame(1489, Formulas::cost(100, 10)); // ×14.9
        $this->assertSame(134280, Formulas::cost(100, 25)); // ×1342.8
    }

    public function test_time_matches_the_reference_table(): void
    {
        $this->assertSame(30, Formulas::time(30, 1));
        $this->assertSame(850, Formulas::time(30, 10));        // farm lvl 10 ≈ 14 m
        $this->assertSame(3400, Formulas::time(120, 10));      // palace lvl 10 ≈ 57 m
        $this->assertSame(895392, Formulas::time(120, 25));    // palace lvl 25 ≈ 10 d 8 h
    }

    public function test_power_is_base_times_level_squared(): void
    {
        $this->assertSame(50, Formulas::power(50, 1));
        $this->assertSame(5000, Formulas::power(50, 10));
    }

    public function test_production_matches_the_reference_table(): void
    {
        $this->assertEqualsWithDelta(100, Formulas::productionPerHour(1), 0.01);
        $this->assertEqualsWithDelta(787, Formulas::productionPerHour(5), 1);
        $this->assertEqualsWithDelta(2773, Formulas::productionPerHour(10), 1);
        $this->assertEqualsWithDelta(37947, Formulas::productionPerHour(25), 1);
        $this->assertSame(0.0, Formulas::productionPerHour(0));
    }

    public function test_accrue_adds_rate_over_time_and_stops_at_capacity(): void
    {
        $this->assertEqualsWithDelta(1100, Formulas::accrue(1000, 100, 5000, 3600), 0.001);
        $this->assertEqualsWithDelta(1050, Formulas::accrue(1000, 100, 5000, 1800), 0.001);
        $this->assertSame(5000.0, Formulas::accrue(4990, 100, 5000, 3600));
    }

    public function test_accrue_never_cuts_a_stock_above_capacity_and_never_goes_negative(): void
    {
        $this->assertSame(9000.0, Formulas::accrue(9000, 100, 5000, 3600));
        $this->assertSame(0.0, Formulas::accrue(50, -100, 5000, 3600));
        $this->assertEqualsWithDelta(950, Formulas::accrue(1000, -100, 5000, 1800), 0.001);
    }

    public function test_seconds_until_powers_the_ready_in_helper(): void
    {
        $this->assertSame(0, Formulas::secondsUntil(500, 400, 100, 5000));
        $this->assertSame(3600, Formulas::secondsUntil(1000, 1100, 100, 5000));
        $this->assertNull(Formulas::secondsUntil(1000, 1100, 0, 5000));
        $this->assertNull(Formulas::secondsUntil(1000, 1100, -10, 5000));
        $this->assertNull(Formulas::secondsUntil(1000, 6000, 100, 5000));
    }

    public function test_level_below_one_is_rejected(): void
    {
        $this->expectException(\InvalidArgumentException::class);
        Formulas::cost(100, 0);
    }
}
