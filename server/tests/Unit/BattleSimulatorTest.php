<?php

namespace Tests\Unit;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use Tests\TestCase;

class BattleSimulatorTest extends TestCase
{
    public function test_same_seed_produces_identical_results(): void
    {
        $cfg = GameConfig::battleConfig();
        $atk = ['troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]], 'formation' => 'shield_wall'];
        $def = ['troops' => [['type' => 'cavalry', 'tier' => 1, 'count' => 100]], 'formation' => 'spearhead'];

        $r1 = BattleSimulator::run($atk, $def, $cfg, 'pvp', seed: 12345);
        $r2 = BattleSimulator::run($atk, $def, $cfg, 'pvp', seed: 12345);

        $this->assertSame($r1, $r2);
        $this->assertCount(6, $r1['round_log']);
    }

    public function test_counter_triangle_infantry_beats_cavalry(): void
    {
        $cfg = GameConfig::battleConfig();
        $atk = ['troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 150]]];
        $def = ['troops' => [['type' => 'cavalry', 'tier' => 1, 'count' => 150]]];

        $res = BattleSimulator::run($atk, $def, $cfg, 'pvp', seed: 42);
        $this->assertSame('attacker', $res['winner']);
        $this->assertGreaterThan($res['defender']['remaining_total'], $res['attacker']['remaining_total']);
    }

    public function test_pve_attacker_has_zero_dead_and_all_losses_are_wounded(): void
    {
        $cfg = GameConfig::battleConfig();
        $atk = ['troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]]];
        $def = ['troops' => [['type' => 'archer', 'tier' => 1, 'count' => 80]]];

        $res = BattleSimulator::run($atk, $def, $cfg, 'pve', seed: 99);
        $this->assertSame(0, $res['attacker']['dead_total']);
        $this->assertGreaterThan(0, $res['attacker']['wounded_total']);
    }

    public function test_hungry_penalty_weakens_attacker(): void
    {
        $cfg = GameConfig::battleConfig();
        $troops = [['type' => 'infantry', 'tier' => 1, 'count' => 300]];

        $fed = BattleSimulator::run(['troops' => $troops, 'hungry' => false], ['troops' => $troops], $cfg, 'pvp', seed: 7);
        $hungry = BattleSimulator::run(['troops' => $troops, 'hungry' => true], ['troops' => $troops], $cfg, 'pvp', seed: 7);

        // Hungry attacker deals 20% less damage -> defender keeps more troops alive.
        $this->assertGreaterThan($fed['defender']['remaining_power'], $hungry['defender']['remaining_power']);
    }

    public function test_fractional_carry_over_and_frontage_resolve_small_pve_cleanly(): void
    {
        $cfg = GameConfig::battleConfig();
        $atk = ['troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]]];
        $def = ['troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 25]]];

        $res = BattleSimulator::run($atk, $def, $cfg, 'pve', seed: 11);
        $this->assertSame('attacker', $res['winner']);
        $this->assertGreaterThan(0, $res['defender']['dead_total']);
    }
}
