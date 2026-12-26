<?php

namespace Tests\Unit;

use App\Game\Domain\ReinforcementSplitter;
use PHPUnit\Framework\TestCase;

class ReinforcementSplitterTest extends TestCase
{
    public function test_proportional_split_matches_simulator_totals_and_conserves_every_owner(): void
    {
        // 3 owners contribute uneven counts to the same infantry:1 stack (sum = 100).
        $simStacks = [
            [
                'type' => 'infantry',
                'tier' => 1,
                'initial' => 100,
                'remaining' => 53,
                'wounded' => 31,
                'dead' => 16,
            ],
        ];

        $contributions = [
            'city' => ['city_id' => 1, 'stacks' => ['infantry:1' => 33]],
            'march:10' => ['city_id' => 2, 'stacks' => ['infantry:1' => 33]],
            'march:11' => ['city_id' => 3, 'stacks' => ['infantry:1' => 34]],
        ];

        // Plenty of free beds so step 2 cap does not trigger -> must match simulator totals exactly.
        $freeBeds = [1 => 500, 2 => 500, 3 => 500];

        $out = ReinforcementSplitter::split($simStacks, $contributions, $freeBeds, 0.50);

        $sumRem = 0;
        $sumWounded = 0;
        $sumDead = 0;
        foreach ($contributions as $ownerKey => $def) {
            $stack = $out[$ownerKey][0];
            $init = $def['stacks']['infantry:1'];
            $this->assertSame($init, $stack['remaining'] + $stack['wounded'] + $stack['dead']);
            $this->assertGreaterThanOrEqual(0, $stack['remaining']);
            $this->assertGreaterThanOrEqual(0, $stack['wounded']);
            $this->assertGreaterThanOrEqual(0, $stack['dead']);
            $sumRem += $stack['remaining'];
            $sumWounded += $stack['wounded'];
            $sumDead += $stack['dead'];
        }

        $this->assertSame(53, $sumRem);
        $this->assertSame(31, $sumWounded);
        $this->assertSame(16, $sumDead);
    }

    public function test_per_owner_hospital_cap_applies_defender_excess_dead_ratio_and_conserves_troops(): void
    {
        // Combined simulator had 100 beds (from defender city), so all 40 losses became wounded.
        // Ally actually has 0 free beds, so ally's 20 wounded must split 50% dead / 50% healthy.
        $simStacks = [
            [
                'type' => 'infantry',
                'tier' => 1,
                'initial' => 200,
                'remaining' => 160,
                'wounded' => 40,
                'dead' => 0,
            ],
        ];

        $contributions = [
            'city' => ['city_id' => 1, 'stacks' => ['infantry:1' => 100]],
            'march:5' => ['city_id' => 2, 'stacks' => ['infantry:1' => 100]],
        ];

        $freeBeds = [1 => 100, 2 => 0];

        $out = ReinforcementSplitter::split($simStacks, $contributions, $freeBeds, 0.50);

        // Defender city keeps all 20 wounded inside its 100 free beds.
        $cityStack = $out['city'][0];
        $this->assertSame(80, $cityStack['remaining']);
        $this->assertSame(20, $cityStack['wounded']);
        $this->assertSame(0, $cityStack['dead']);
        $this->assertSame(100, $cityStack['remaining'] + $cityStack['wounded'] + $cityStack['dead']);

        // Ally has 0 free beds: 20 excess -> 10 dead (50%), 10 saved back to remaining.
        $allyStack = $out['march:5'][0];
        $this->assertSame(90, $allyStack['remaining']);
        $this->assertSame(0, $allyStack['wounded']);
        $this->assertSame(10, $allyStack['dead']);
        $this->assertSame(100, $allyStack['remaining'] + $allyStack['wounded'] + $allyStack['dead']);
    }

    public function test_custom_config_excess_dead_ratio_is_respected(): void
    {
        $simStacks = [
            [
                'type' => 'archer',
                'tier' => 2,
                'initial' => 100,
                'remaining' => 60,
                'wounded' => 40,
                'dead' => 0,
            ],
        ];

        $contributions = [
            'march:7' => ['city_id' => 9, 'stacks' => ['archer:2' => 100]],
        ];

        // 10 free beds -> 30 excess; with ratio 0.20 -> 6 dead, 24 saved back to remaining.
        $out = ReinforcementSplitter::split($simStacks, $contributions, [9 => 10], 0.20);
        $s = $out['march:7'][0];

        $this->assertSame(10, $s['wounded']);
        $this->assertSame(6, $s['dead']);
        $this->assertSame(84, $s['remaining']);
        $this->assertSame(100, $s['remaining'] + $s['wounded'] + $s['dead']);
    }
}
