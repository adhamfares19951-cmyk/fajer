<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Domain\DefenseLineSelector;
use Illuminate\Console\Command;

/**
 * Standalone rally-vs-city balance check command (Batch 20b).
 * Uses DefenseLineSelector + BattleSimulator without modifying BattleSimulator or game:simulate.
 */
class SimulateRally extends Command
{
    protected $signature = 'game:simulate-rally
        {--battles=200 : Battles per scenario}
        {--tier=3 : Troop tier 1..5}';

    protected $description = 'Simulate alliance rallies against defended cities with the wall defense line';

    public function handle(): int
    {
        $battles = max(10, (int) $this->option('battles'));
        $tier = max(1, min(5, (int) $this->option('tier')));
        $battleCfg = GameConfig::battleConfig();
        $marchCfg = GameConfig::map()['march'];

        $defBase = (int) ($marchCfg['defense_line_base'] ?? 150000);
        $defPerWall = (int) ($marchCfg['defense_line_per_wall_level'] ?? 20000);

        $scenarios = [
            ['Rally 200k vs City 200k (Wall 0, Cap 150k)', 200000, 200000, 0, 0, 0.0],
            ['Rally 350k vs City 500k (Wall 10, Cap 350k)', 350000, 500000, 10, 0, 0.0],
            ['Rally 500k vs City 800k (Wall 15, Cap 450k)', 500000, 800000, 15, 0, 0.0],
            ['Rally 650k vs City 1000k (Wall 25, Cap 650k)', 650000, 1000000, 25, 0, 0.0],
            ['Rally 800k vs City 1000k + 50k Reinf (Wall 25)', 800000, 1000000, 25, 50000, 0.0],
            ['Rally 800k vs City 1500k (Wall 25, Cap 650k)', 800000, 1500000, 25, 0, 0.0],
            ['Rally 350k (20% Siege) vs City 500k (Wall 10)', 350000, 500000, 10, 0, 0.20],
            ['Rally 500k (20% Siege) vs City 800k (Wall 15)', 500000, 800000, 15, 0, 0.20],
            ['Rally 650k (20% Siege) vs City 1000k (Wall 25)', 650000, 1000000, 25, 0, 0.20],
            ['Rally 800k (20% Siege) vs City 1000k + 50k Reinf (Wall 25)', 800000, 1000000, 25, 50000, 0.20],
            ['Rally 800k (20% Siege) vs City 1500k (Wall 25)', 800000, 1500000, 25, 0, 0.20],
        ];

        $rows = [];
        foreach ($scenarios as [$label, $rallySize, $citySize, $wallLevel, $reinfSize, $siegeShare]) {
            $atkArmy = $this->balancedArmy($rallySize, $tier, $siegeShare);
            $cityArmy = $this->balancedArmy($citySize, $tier);
            $cap = $defBase + $defPerWall * $wallLevel;
            $selected = DefenseLineSelector::select($cityArmy, $cap, excludeSiege: true);
            $defArmy = $selected['fighting'];
            if ($reinfSize > 0) {
                $defArmy = array_merge($defArmy, $this->balancedArmy($reinfSize, $tier));
            }

            $wins = 0;
            $atkLoss = 0.0;
            $defLoss = 0.0;
            for ($i = 0; $i < $battles; $i++) {
                $res = BattleSimulator::run(
                    ['troops' => $atkArmy, 'formation' => 'balanced', 'hospital_free' => PHP_INT_MAX],
                    ['troops' => $defArmy, 'formation' => 'shield_wall', 'wall_bonus' => $wallLevel * 0.02, 'hospital_free' => PHP_INT_MAX],
                    $battleCfg,
                    mode: 'pvp',
                    seed: $i + 1,
                );
                if ($res['winner'] === 'attacker') {
                    $wins++;
                }
                $atkLoss += ($res['attacker']['dead_total'] + $res['attacker']['wounded_total']);
                $defLoss += ($res['defender']['dead_total'] + $res['defender']['wounded_total']);
            }

            $rows[] = [
                $label,
                (string) $selected['fighting_total'],
                (string) $selected['reserve_total'],
                sprintf('%.1f%%', ($wins / $battles) * 100),
                sprintf('%.0f', $atkLoss / $battles),
                sprintf('%.0f', $defLoss / $battles),
            ];
        }

        $this->info("--- Rally vs City Defense Line Simulation (Tier {$tier}, {$battles} battles/row) ---");
        $this->table(
            ['Scenario', 'Def Fighting', 'Def Reserve', 'Rally Win%', 'Avg Atk Loss', 'Avg Def Loss'],
            $rows,
        );

        return self::SUCCESS;
    }

    /** @return list<array{type: string, tier: int, count: int}> */
    private function balancedArmy(int $total, int $tier, float $siegeShare = 0.0): array
    {
        $siege = $siegeShare > 0.0 ? (int) round($total * $siegeShare) : 0;
        $rem = max(0, $total - $siege);
        $inf = intdiv($rem, 3);
        $arc = intdiv($rem, 3);
        $cav = $rem - $inf - $arc;

        $stacks = [
            ['type' => 'infantry', 'tier' => $tier, 'count' => $inf],
            ['type' => 'archer', 'tier' => $tier, 'count' => $arc],
            ['type' => 'cavalry', 'tier' => $tier, 'count' => $cav],
        ];
        if ($siege > 0) {
            $stacks[] = ['type' => 'siege', 'tier' => $tier, 'count' => $siege];
        }

        return $stacks;
    }
}
