<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Tests\TestCase;

/**
 * Night 4 / stage 6: the economy simulation, run so its tables land in the build log.
 *
 * The numbers in docs/ECONOMY-SIM.md come from this test's output, or from the same command by hand:
 *
 *     cd server && php artisan game:simulate-economy
 *     cd server && vendor/bin/phpunit --filter EconomySimulationReportTest
 */
class EconomySimulationReportTest extends TestCase
{
    use RefreshDatabase;

    public function test_the_economy_simulation_is_repeatable_and_reads_only(): void
    {
        $before = file_get_contents(config_path('game/buildings.php'));

        Artisan::call('game:simulate-economy');
        $first = Artisan::output();

        Artisan::call('game:simulate-economy');
        $second = Artisan::output();

        fwrite(STDERR, "\nECONOMY-SIM-REPORT-START\n".$first."ECONOMY-SIM-REPORT-END\n");

        $this->assertSame($first, $second, 'The economy table must not change between two runs.');
        $this->assertStringContainsString('--- 7.', $first, 'The economy report must print every section.');
        $this->assertSame(
            $before,
            file_get_contents(config_path('game/buildings.php')),
            'The simulation must never write the config it reads.',
        );
    }
}
