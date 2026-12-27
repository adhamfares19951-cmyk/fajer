<?php

namespace Tests\Unit;

use App\Game\Domain\DefenseLineSelector;
use PHPUnit\Framework\TestCase;

class DefenseLineSelectorTest extends TestCase
{
    public function test_army_under_cap_fights_in_full_with_empty_reserve(): void
    {
        $troops = [
            ['type' => 'infantry', 'tier' => 2, 'count' => 4000],
            ['type' => 'archer', 'tier' => 1, 'count' => 3000],
        ];

        $res = DefenseLineSelector::select($troops, 15000);

        $this->assertSame(7000, $res['fighting_total']);
        $this->assertSame(0, $res['reserve_total']);
        $this->assertSame([], $res['reserve']);
        $this->assertCount(2, $res['fighting']);
    }

    public function test_highest_tier_selected_first_and_proportional_split_within_partial_tier(): void
    {
        $troops = [
            ['type' => 'infantry', 'tier' => 5, 'count' => 5000],
            ['type' => 'cavalry', 'tier' => 4, 'count' => 6000],
            ['type' => 'archer', 'tier' => 4, 'count' => 6000],
            ['type' => 'infantry', 'tier' => 4, 'count' => 12000],
            ['type' => 'infantry', 'tier' => 1, 'count' => 10000],
        ];

        // Cap = 17,000: all 5,000 T5 enter; 12,000 slots remain for 24,000 T4 (50% each); all 10,000 T1 go to reserve.
        $res = DefenseLineSelector::select($troops, 17000);

        $this->assertSame(17000, $res['fighting_total']);
        $this->assertSame(22000, $res['reserve_total']);

        $fightMap = [];
        foreach ($res['fighting'] as $st) {
            $fightMap["{$st['type']}:{$st['tier']}"] = $st['count'];
        }
        $reserveMap = [];
        foreach ($res['reserve'] as $st) {
            $reserveMap["{$st['type']}:{$st['tier']}"] = $st['count'];
        }

        $this->assertSame(5000, $fightMap['infantry:5']);
        $this->assertSame(3000, $fightMap['cavalry:4']);
        $this->assertSame(3000, $fightMap['archer:4']);
        $this->assertSame(6000, $fightMap['infantry:4']);
        $this->assertArrayNotHasKey('infantry:1', $fightMap);

        $this->assertSame(3000, $reserveMap['cavalry:4']);
        $this->assertSame(3000, $reserveMap['archer:4']);
        $this->assertSame(6000, $reserveMap['infantry:4']);
        $this->assertSame(10000, $reserveMap['infantry:1']);
    }

    public function test_defender_siege_does_not_fight_or_consume_defense_line_slots(): void
    {
        $troops = [
            ['type' => 'siege', 'tier' => 5, 'count' => 10000],
            ['type' => 'infantry', 'tier' => 3, 'count' => 15000],
        ];

        $res = DefenseLineSelector::select($troops, 15000, excludeSiege: true);

        $this->assertSame(15000, $res['fighting_total']);
        $this->assertSame(0, $res['reserve_total']);
        $this->assertCount(1, $res['fighting']);
        $this->assertSame('infantry', $res['fighting'][0]['type']);
    }
}
