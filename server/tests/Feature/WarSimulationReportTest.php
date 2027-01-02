<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Tests\TestCase;

/**
 * Night 4 / stage 4: the war simulation, run so its tables land in the build log.
 *
 * The numbers in docs/WAR-SIM.md come from this test's output (or from the same command by hand):
 *
 *     cd server && vendor/bin/phpunit --filter WarSimulationReportTest
 *     cd server && php artisan game:simulate-war --battles=500 --seed=1
 *
 * The point of the assertions is that the simulation is safe to rerun: the same seed gives the same
 * table, and it changes nothing on disk or in the game config.
 */
class WarSimulationReportTest extends TestCase
{
    use RefreshDatabase;

    public function test_the_war_simulation_is_repeatable_and_changes_nothing(): void
    {
        $configBefore = file_get_contents(config_path('game/battle.php'));

        Artisan::call('game:simulate-war', ['--battles' => 500, '--seed' => 1]);
        $first = Artisan::output();

        Artisan::call('game:simulate-war', ['--battles' => 500, '--seed' => 1]);
        $second = Artisan::output();

        // The tables go into the build log, so the document cites numbers that can be rerun.
        fwrite(STDERR, "\nWAR-SIM-REPORT-START\n".$first."WAR-SIM-REPORT-END\n");

        $this->assertSame($first, $second, 'The same seed must give the same table, or the numbers cannot be trusted.');
        $this->assertStringContainsString('--- 6.', $first, 'The simulation must print all six tables.');
        $this->assertSame(
            $configBefore,
            file_get_contents(config_path('game/battle.php')),
            'The simulation must never write the battle config it reads.',
        );
    }
}
