<?php

namespace Tests\Unit;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Domain\CityAssaultLosses;
use Tests\TestCase;

class CityAssaultLossesTest extends TestCase
{
    /** @return array{0: array<string, mixed>, 1: array<string, mixed>} before and after */
    private function assault(int $atk, int $def, int $wall, float $siege = 0.0, int $beds = PHP_INT_MAX, string $mode = 'pvp'): array
    {
        $engines = (int) ($atk * $siege);
        $cfg = GameConfig::battleConfig();
        $before = BattleSimulator::run(
            ['troops' => array_values(array_filter([
                ['type' => 'infantry', 'tier' => 3, 'count' => $atk - $engines],
                ['type' => 'siege', 'tier' => 3, 'count' => $engines],
            ], fn ($t) => $t['count'] > 0)), 'hospital_free' => $beds],
            ['troops' => [['type' => 'infantry', 'tier' => 3, 'count' => $def]], 'wall_bonus' => $wall * 0.02],
            $cfg,
            $mode,
            seed: 5,
        );

        return [$before, CityAssaultLosses::apply($before, [], [], $wall * 0.02, $cfg, $beds)];
    }

    public function test_an_even_fight_without_a_wall_costs_what_it_always_did(): void
    {
        [$before, $after] = $this->assault(10000, 10000, 0);

        $this->assertSame($before['attacker']['dead_total'], $after['attacker']['dead_total']);
        $this->assertSame($before['attacker']['wounded_total'], $after['attacker']['wounded_total']);
        $this->assertSame(0, $after['attacker']['pursued_total']);
    }

    public function test_a_weak_army_at_a_high_wall_is_wiped_out_with_nobody_wounded(): void
    {
        [$before, $after] = $this->assault(10000, 30000, 25);

        $this->assertLessThan(5000, $before['attacker']['dead_total'] + $before['attacker']['wounded_total']);
        $this->assertSame(10000, $after['attacker']['dead_total']);
        $this->assertSame(0, $after['attacker']['wounded_total']);
        $this->assertSame(0, $after['attacker']['remaining_power']);
    }

    public function test_the_loss_and_the_dead_share_climb_with_the_gap(): void
    {
        $lost = $share = -1.0;
        foreach ([10000, 15000, 20000, 25000, 30000] as $def) {
            $a = $this->assault(10000, $def, 10)[1]['attacker'];
            $now = $a['dead_total'] + $a['wounded_total'];
            $this->assertGreaterThan($lost, $now);
            $this->assertGreaterThanOrEqual($share, $a['dead_ratio']);
            [$lost, $share] = [$now, $a['dead_ratio']];
        }
    }

    public function test_the_wall_kills_winners_too_and_siege_engines_soften_it(): void
    {
        $open = $this->assault(20000, 10000, 0)[1];
        $wall = $this->assault(20000, 10000, 25)[1];
        $siege = $this->assault(20000, 10000, 25, 0.20)[1];

        $this->assertSame('attacker', $wall['winner']);
        $this->assertSame(0, $wall['attacker']['pursued_total']);
        $this->assertSame(0.30, $open['attacker']['dead_ratio']);
        $this->assertSame(0.50, $wall['attacker']['dead_ratio']);
        $this->assertSame(0.35, $siege['attacker']['dead_ratio']);
    }

    public function test_soldiers_are_conserved_beds_are_respected_and_the_rest_is_untouched(): void
    {
        foreach ([[10000, 9000, 25, 500], [10000, 17000, 12, 800], [20000, 10000, 5, 0]] as [$atk, $def, $wall, $beds]) {
            [$before, $after] = $this->assault($atk, $def, $wall, 0.1, $beds);

            $this->assertLessThanOrEqual($beds, $after['attacker']['wounded_total']);
            foreach ($after['attacker']['stacks'] as $s) {
                $this->assertSame($s['initial'], $s['remaining'] + $s['wounded'] + $s['dead']);
            }
            $this->assertSame($before['winner'], $after['winner']);
            $this->assertSame($before['defender'], $after['defender']);
            $this->assertSame($before['round_log'], $after['round_log']);
        }
    }

    public function test_raiders_and_kingdom_war_are_left_alone(): void
    {
        foreach (['pve', 'kingdom_war'] as $mode) {
            [$before, $after] = $this->assault(10000, 30000, 25, mode: $mode);
            $this->assertSame($before, $after);
        }
    }

    public function test_the_numbers_in_config_reach_all_dead_and_no_further(): void
    {
        $cfg = GameConfig::battleConfig();
        $this->assertEqualsWithDelta(
            1.0,
            $cfg['loss_rules']['pvp']['attacker_dead'] + $cfg['city_assault']['wall_dead_max'] + $cfg['city_assault']['gap_dead_max'],
            0.0001,
        );
    }
}
