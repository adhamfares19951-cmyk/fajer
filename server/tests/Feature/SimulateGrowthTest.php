<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/** Night 1 / stage 6: the growth simulation is read-only, deterministic and stable. */
class SimulateGrowthTest extends TestCase
{
    use RefreshDatabase;

    private function report(): string
    {
        Artisan::call('game:simulate-growth', ['--markdown' => true]);

        return Artisan::output();
    }

    public function test_it_runs_on_an_empty_database_and_writes_nothing(): void
    {
        $this->assertSame(0, DB::table('users')->count());

        $output = $this->report();

        $this->assertStringContainsString('Growth simulation', $output);
        $this->assertSame(0, DB::table('users')->count());
        $this->assertSame(0, DB::table('cities')->count());
        $this->assertSame(0, DB::table('buildings')->count());
    }

    public function test_the_same_inputs_give_the_same_output(): void
    {
        $first = $this->report();
        $second = $this->report();

        // Printed so a human can read the report straight from the job log.
        fwrite(STDOUT, "\n".$first."\n");

        $this->assertSame($first, $second);
    }

    public function test_every_milestone_row_is_there_and_stays_there(): void
    {
        $output = $this->report();
        $lines = preg_split('/\R/', $output) ?: [];

        $rows = array_values(array_filter(
            $lines,
            static fn (string $line): bool => (bool) preg_match('/^\| \d+ \| (normal|active|spender) \|/', $line),
        ));

        // Three styles over the nine milestone days.
        $this->assertCount(27, $rows);

        $again = preg_split('/\R/', $this->report()) ?: [];
        $rowsAgain = array_values(array_filter(
            $again,
            static fn (string $line): bool => (bool) preg_match('/^\| \d+ \| (normal|active|spender) \|/', $line),
        ));

        $this->assertSame($rows, $rowsAgain);
    }

    public function test_the_suggestion_tables_are_filled(): void
    {
        $output = $this->report();

        $this->assertStringContainsString('Hero level 100', $output);
        $this->assertStringContainsString('Hero power for 26 heroes', $output);
        $this->assertStringContainsString('Research power', $output);
        $this->assertStringContainsString('Troop power', $output);
        $this->assertStringContainsString('Emir and gear', $output);
        $this->assertStringContainsString('Target mix at completion', $output);
    }
}
