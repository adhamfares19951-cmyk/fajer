<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Domain\WarSimulation;
use Illuminate\Console\Command;

/**
 * Night 4 / stage 4: the six war questions, each answered by 500 real fights with a fixed seed.
 *
 * Read-only: it builds modified copies of the battle config in memory, never writes a file and never
 * touches BattleSimulator or server/config/game. Rerun with:
 *
 *     php artisan game:simulate-war --battles=500 --seed=1
 *
 * The numbers that go into docs/WAR-SIM.md come from this command, not from anyone's head.
 */
class SimulateWar extends Command
{
    protected $signature = 'game:simulate-war
        {--battles=500 : Battles per case}
        {--seed=1 : Base seed, so a rerun gives the same table}
        {--size=3000 : Troops per side}
        {--tier=3 : Troop tier 1..5}';

    protected $description = 'Simulate the war questions: bonus ceilings, heroes, the triangle, the wounded rule and a war hall';

    public function handle(): int
    {
        $battles = max(10, (int) $this->option('battles'));
        $seed = max(1, (int) $this->option('seed'));
        $size = max(30, (int) $this->option('size'));
        $tier = max(1, min(5, (int) $this->option('tier')));
        $cfg = GameConfig::battleConfig();
        $army = WarSimulation::balanced($size, $tier);

        $this->line("game:simulate-war  battles={$battles}  seed={$seed}  size={$size}  tier={$tier}");

        // 1. Bonus ceilings: what an attack bonus buys, and what the 35% cap takes away.
        $rows = [];
        foreach ([0, 10, 20, 35, 50] as $pct) {
            $asIs = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, ['all_attack' => $pct / 100], [], 0.0, $seed);
            $capped = min($pct, (int) round(WarSimulation::BONUS_CAP * 100));
            $withCap = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, ['all_attack' => $capped / 100], [], 0.0, $seed);
            $rows[] = [
                "+{$pct}%",
                sprintf('%.1f%%', $asIs['win']),
                sprintf('%.0f', $asIs['dead'] + $asIs['wounded']),
                sprintf('%.1f%%', $withCap['win']),
                sprintf('%.0f', $withCap['dead'] + $withCap['wounded']),
            ];
        }
        $this->info('--- 1. Bonus ceilings: as-is vs capped at 35% ---');
        $this->table(['Attack bonus', 'As-is win%', 'As-is losses', 'Capped win%', 'Capped losses'], $rows);

        // 2. Legions with 1, 3 and 5 heroes: attack only (today) vs attack and defense (proposed).
        $rows = [];
        foreach ([1, 3, 5] as $heroes) {
            $hero = WarSimulation::heroBonuses($heroes);
            // The defender has no heroes here on purpose: the question is what MY heroes add, not
            // what two equal legions do to each other.
            $attackOnly = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, ['all_attack' => $hero['all_attack']], [], 0.0, $seed);
            $both = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, $hero, [], 0.0, $seed);
            $rows[] = [
                "{$heroes} heroes",
                sprintf('%.0f%%', $hero['all_attack'] * 100),
                sprintf('%.1f%%', $attackOnly['win']),
                sprintf('%.1f%%', $both['win']),
                sprintf('%.0f', $both['dead'] + $both['wounded']),
            ];
        }
        $this->info('--- 2. Legions: 1/3/5 heroes, attack only vs attack and defense ---');
        $this->table(['Legion', 'Bonus each', 'Attack only win%', 'Attack+defense win%', 'Losses'], $rows);

        // 3. Hero load: does the extra army a hero carries change the fight?
        $rows = [];
        foreach ([1, 3, 5] as $heroes) {
            $loaded = WarSimulation::withHeroLoad($army, $heroes);
            $hero = WarSimulation::heroBonuses($heroes);
            $plain = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, $hero, [], 0.0, $seed);
            $withLoad = WarSimulation::batch($loaded, 'balanced', $army, 'balanced', $cfg, $battles, $hero, [], 0.0, $seed);
            $rows[] = [
                "{$heroes} heroes",
                sprintf('+%d troops', $heroes * WarSimulation::HERO_LOAD_TROOPS),
                sprintf('%.1f%%', $plain['win']),
                sprintf('%.1f%%', $withLoad['win']),
                sprintf('%.0f', $withLoad['dead'] + $withLoad['wounded']),
            ];
        }
        $this->info('--- 3. Hero load: the same army, with and without the troops a hero carries ---');
        $this->table(['Legion', 'Extra load', 'Without load win%', 'With load win%', 'Losses'], $rows);

        // 4. The type triangle, in the open field and against a 30% wall.
        $rows = [];
        $pairs = [
            ['Infantry vs Cavalry', 'infantry', 'cavalry'],
            ['Cavalry vs Archer', 'cavalry', 'archer'],
            ['Archer vs Infantry', 'archer', 'infantry'],
            ['Infantry vs Infantry', 'infantry', 'infantry'],
            ['Cavalry vs Cavalry', 'cavalry', 'cavalry'],
            ['Archer vs Archer', 'archer', 'archer'],
        ];
        foreach ($pairs as [$label, $a, $d]) {
            $one = [['type' => $a, 'tier' => $tier, 'count' => $size]];
            $two = [['type' => $d, 'tier' => $tier, 'count' => $size]];
            $field = WarSimulation::batch($one, 'balanced', $two, 'balanced', $cfg, $battles, [], [], 0.0, $seed);
            $walled = WarSimulation::batch($one, 'balanced', $two, 'balanced', $cfg, $battles, [], [], 0.30, $seed);
            $rows[] = [
                $label,
                sprintf('%.1f%%', $field['win']),
                sprintf('%.1f%%', $walled['win']),
                sprintf('%.0f', $walled['dead'] + $walled['wounded']),
            ];
        }
        $this->info('--- 4. The type triangle: open field vs a 30% wall ---');
        $this->table(['Matchup', 'Field win%', 'Wall 30% win%', 'Losses (wall)'], $rows);

        // 5. Deaths and wounded: the same fight, with more or less hospital room.
        $rows = [];
        foreach ([0, 500, 1000, 2000, PHP_INT_MAX] as $beds) {
            $result = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, [], [], 0.0, $seed, $beds);
            $total = max(1.0, $result['dead'] + $result['wounded']);
            $rows[] = [
                $beds === PHP_INT_MAX ? 'unlimited' : (string) $beds,
                sprintf('%.0f', $result['dead']),
                sprintf('%.0f', $result['wounded']),
                sprintf('%.1f%%', ($result['dead'] / $total) * 100),
            ];
        }
        $this->info('--- 5. Deaths vs wounded for the same losses (attacker, pvp) ---');
        $this->table(['Hospital beds', 'Dead', 'Wounded', 'Dead share'], $rows);

        // 6. A war hall that grants the attacker an attack bonus, against a 30% wall.
        $rows = [];
        foreach ([0, 5, 10, 15, 20] as $pct) {
            $result = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, ['all_attack' => $pct / 100], [], 0.30, $seed);
            $rows[] = [
                "+{$pct}%",
                sprintf('%.1f%%', $result['win']),
                sprintf('%.1f%%', $result['draw']),
                sprintf('%.0f', $result['dead'] + $result['wounded']),
            ];
        }
        $this->info('--- 6. A war hall as a proposed attack bonus, against a 30% wall ---');
        $this->table(['War hall bonus', 'Atk win%', 'Draw%', 'Losses'], $rows);

        // 7. Loot (stage 5): one winning attack, against a defender holding 100k of each resource.
        $won = WarSimulation::batch($army, 'balanced', $army, 'balanced', $cfg, $battles, ['all_attack' => 0.20], [], 0.0, $seed);
        $surviving = [['type' => 'infantry', 'tier' => $tier, 'count' => (int) round($size * 0.8)]];
        $rows = [];
        foreach ([0, 5, 10, 15, 20, 25] as $warehouse) {
            $rich = WarSimulation::loot($surviving, $warehouse, 100000);
            $thin = WarSimulation::loot($surviving, $warehouse, 40000);
            $rows[] = [
                (string) $warehouse,
                (string) $rich['protected'],
                (string) $rich['looted'],
                (string) $thin['looted'],
                sprintf('%.1f%%', $thin['share']),
            ];
        }
        $this->info(sprintf(
            '--- 7. Loot from one winning attack (attacker win%% here %.1f%%, 80%% of %d troops surviving, 4 resources) ---',
            $won['win'],
            $size,
        ));
        $this->table(['Warehouse level', 'Protected per resource', 'Looted (100k store)', 'Looted (40k store)', 'Share of a 40k store'], $rows);

        // 7b. What the load allows: the same rule at four army sizes, warehouse 10.
        $rows = [];
        foreach ([500, 1000, 2400, 5000, 10000] as $troops) {
            $loot = WarSimulation::loot([['type' => 'infantry', 'tier' => $tier, 'count' => $troops]], 10, 100000);
            $rows[] = [
                (string) $troops,
                (string) (int) round($troops * 2.5),
                (string) $loot['looted'],
            ];
        }
        $this->info('--- 7b. What the army can carry home (warehouse 10, 100k of each resource) ---');
        $this->table(['Surviving troops', 'Load', 'Looted total'], $rows);

        return self::SUCCESS;
    }
}
