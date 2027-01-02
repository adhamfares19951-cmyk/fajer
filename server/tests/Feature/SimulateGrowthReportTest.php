<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * Night 2 / stage 8: the growth report must come from the command itself.
 *
 * This test runs `game:simulate-growth --markdown` twice, proves the two runs are identical and
 * that nothing was written, and prints the whole report into the CI log so docs/GROWTH-SIM.md is
 * copied from the command rather than typed by hand.
 */
class SimulateGrowthReportTest extends TestCase
{
    use RefreshDatabase;

    private function markdown(): string
    {
        Artisan::call('game:simulate-growth', ['--markdown' => true]);

        return Artisan::output();
    }

    public function test_the_report_is_the_same_every_run_and_writes_nothing(): void
    {
        $first = $this->markdown();

        $cities = DB::table('cities')->count();
        $second = $this->markdown();

        $this->assertSame($first, $second, 'the same input must give the same report');
        $this->assertSame($cities, DB::table('cities')->count(), 'the report must not write');

        fwrite(STDERR, "\n===GROWTH-SIM-START===\n".$first."\n===GROWTH-SIM-END===\n");

        $this->assertStringContainsString('## Where each style stands', $first);
        $this->assertStringContainsString('## Hero levels: dinar plus camp books', $first);
    }
}
