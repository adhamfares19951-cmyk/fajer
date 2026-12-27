<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use Illuminate\Console\Command;

/** Balance tool (CLAUDE.md §10.3 & §20): runs simulated battles across mixes, unit triangle, and formations. */
class SimulateBattles extends Command
{
    protected $signature = 'game:simulate
        {--battles=500 : Battles per matchup}
        {--tier=1 : Troop tier 1..5}
        {--size=3000 : Total troops per side}';

    protected $description = 'Run simulated battles across formations, troop mixes, and counter triangles';

    public function handle(): int
    {
        $battles = max(10, (int) $this->option('battles'));
        $tier = max(1, min(5, (int) $this->option('tier')));
        $size = max(30, (int) $this->option('size'));
        $cfg = GameConfig::battleConfig();

        $compositions = [
            'Balanced' => [
                ['type' => 'infantry', 'tier' => $tier, 'count' => intdiv($size, 3)],
                ['type' => 'archer', 'tier' => $tier, 'count' => intdiv($size, 3)],
                ['type' => 'cavalry', 'tier' => $tier, 'count' => $size - 2 * intdiv($size, 3)],
            ],
            'Infantry-Heavy' => [
                ['type' => 'infantry', 'tier' => $tier, 'count' => (int) round($size * 0.6)],
                ['type' => 'archer', 'tier' => $tier, 'count' => (int) round($size * 0.4)],
            ],
            'Cavalry-Heavy' => [
                ['type' => 'cavalry', 'tier' => $tier, 'count' => (int) round($size * 0.6)],
                ['type' => 'infantry', 'tier' => $tier, 'count' => (int) round($size * 0.4)],
            ],
            'Archer-Heavy' => [
                ['type' => 'archer', 'tier' => $tier, 'count' => (int) round($size * 0.6)],
                ['type' => 'infantry', 'tier' => $tier, 'count' => (int) round($size * 0.4)],
            ],
        ];

        $formations = ['balanced', 'shield_wall', 'spearhead', 'skirmish'];

        // 1. Compositions x Formations vs Balanced(balanced)
        $rows = [];
        foreach ($compositions as $compName => $troops) {
            foreach ($formations as $formation) {
                [$win, $draw, $loss] = $this->runBatch(
                    $troops,
                    $formation,
                    $compositions['Balanced'],
                    'balanced',
                    $cfg,
                    $battles,
                );
                $rows[] = [$compName, $formation, sprintf('%.1f%%', $win), sprintf('%.1f%%', $draw), sprintf('%.1f', $loss)];
            }
        }
        $this->info('--- 1. Compositions vs Balanced (balanced) ---');
        $this->table(['Composition', 'Formation', 'Atk Win%', 'Draw%', 'Avg Losses'], $rows);

        // 2. Unit Counter Triangle + Mirrors (equal troop counts)
        $unitRows = [];
        $unitPairs = [
            ['Infantry vs Cavalry (Counter)', 'infantry', 'cavalry'],
            ['Cavalry vs Archer (Counter)', 'cavalry', 'archer'],
            ['Archer vs Infantry (Counter)', 'archer', 'infantry'],
            ['Infantry vs Infantry (Mirror)', 'infantry', 'infantry'],
            ['Cavalry vs Cavalry (Mirror)', 'cavalry', 'cavalry'],
            ['Archer vs Archer (Mirror)', 'archer', 'archer'],
        ];
        foreach ($unitPairs as [$label, $a, $d]) {
            [$win, $draw, $loss] = $this->runBatch(
                [['type' => $a, 'tier' => $tier, 'count' => $size]],
                'balanced',
                [['type' => $d, 'tier' => $tier, 'count' => $size]],
                'balanced',
                $cfg,
                $battles,
            );
            $unitRows[] = [$label, sprintf('%.1f%%', $win), sprintf('%.1f%%', $draw), sprintf('%.1f', $loss)];
        }
        $this->info('--- 2. Unit Counter Triangle & Mirrors ---');
        $this->table(['Matchup', 'Atk Win%', 'Draw%', 'Avg Losses'], $unitRows);

        // 3. Formation Triangle (Balanced vs Balanced)
        $formRows = [];
        foreach ($formations as $af) {
            $sumWin = 0.0;
            $row = [$af];
            foreach ($formations as $df) {
                [$win] = $this->runBatch(
                    $compositions['Balanced'],
                    $af,
                    $compositions['Balanced'],
                    $df,
                    $cfg,
                    $battles,
                );
                $row[] = sprintf('%.1f%%', $win);
                if ($af !== $df) {
                    $sumWin += $win;
                }
            }
            $row[] = sprintf('%.1f%%', $sumWin / 3.0);
            $formRows[] = $row;
        }
        $this->info('--- 3. Formation Matrix (Balanced vs Balanced) ---');
        $this->table(['Atk \ Def', 'balanced', 'shield_wall', 'spearhead', 'skirmish', 'Avg vs Others'], $formRows);

        // 4. Power Scaling (same mix & formation): combat stat advantage (+10/+20/+50%) AND troop count advantage
        $scaleRows = [];
        foreach ([10, 20, 50] as $pct) {
            [$win, $draw, $loss] = $this->runBatch(
                $compositions['Balanced'],
                'balanced',
                $compositions['Balanced'],
                'balanced',
                $cfg,
                $battles,
                ['all_attack' => $pct / 100.0],
            );
            $scaleRows[] = [
                "+{$pct}% Attack ({$size} vs {$size})",
                sprintf('%.1f%%', $win),
                sprintf('%.1f%%', $draw),
                sprintf('%.1f', $loss),
            ];
        }
        foreach ([10, 20, 50] as $pct) {
            $biggerSize = (int) round($size * (1 + $pct / 100));
            $bigger = [
                ['type' => 'infantry', 'tier' => $tier, 'count' => intdiv($biggerSize, 3)],
                ['type' => 'archer', 'tier' => $tier, 'count' => intdiv($biggerSize, 3)],
                ['type' => 'cavalry', 'tier' => $tier, 'count' => $biggerSize - 2 * intdiv($biggerSize, 3)],
            ];
            [$win, $draw, $loss] = $this->runBatch(
                $bigger,
                'balanced',
                $compositions['Balanced'],
                'balanced',
                $cfg,
                $battles,
            );
            $scaleRows[] = [
                "+{$pct}% Troops ({$biggerSize} vs {$size})",
                sprintf('%.1f%%', $win),
                sprintf('%.1f%%', $draw),
                sprintf('%.1f', $loss),
            ];
        }
        $this->info('--- 4. Power Scaling (Balanced vs Balanced) ---');
        $this->table(['Attacker Advantage', 'Atk Win%', 'Draw%', 'Avg Losses'], $scaleRows);

        // 5a. Siege Share Sweep (0%..50% step 5%) vs Balanced (Field & High-Wall 0.30)
        $sweepRows = [];
        for ($pct = 0; $pct <= 50; $pct += 5) {
            $sCount = (int) round($size * ($pct / 100.0));
            $rem = $size - $sCount;
            $inf = intdiv($rem, 3);
            $arc = intdiv($rem, 3);
            $cav = $rem - $inf - $arc;
            $mix = [];
            if ($sCount > 0) {
                $mix[] = ['type' => 'siege', 'tier' => $tier, 'count' => $sCount];
            }
            if ($inf > 0) {
                $mix[] = ['type' => 'infantry', 'tier' => $tier, 'count' => $inf];
            }
            if ($arc > 0) {
                $mix[] = ['type' => 'archer', 'tier' => $tier, 'count' => $arc];
            }
            if ($cav > 0) {
                $mix[] = ['type' => 'cavalry', 'tier' => $tier, 'count' => $cav];
            }

            [$fWin, $fDraw, $fLoss] = $this->runBatch($mix, 'balanced', $compositions['Balanced'], 'balanced', $cfg, $battles, [], 0.0);
            [$wWin, $wDraw, $wLoss] = $this->runBatch($mix, 'balanced', $compositions['Balanced'], 'balanced', $cfg, $battles, [], 0.30);
            $sweepRows[] = [
                "{$pct}%",
                sprintf('%.1f%%', $fWin),
                sprintf('%.1f%%', $fDraw),
                sprintf('%.1f', $fLoss),
                sprintf('%.1f%%', $wWin),
                sprintf('%.1f%%', $wDraw),
                sprintf('%.1f', $wLoss),
            ];
        }
        $this->info('--- 5a. Siege Share Sweep (0%-50% step 5% vs Balanced, Equal Power) ---');
        $this->table(
            ['Siege %', 'Field Atk Win%', 'Field Draw%', 'Field Loss', 'Wall(0.30) Atk Win%', 'Wall Draw%', 'Wall Loss'],
            $sweepRows,
        );

        // 5b. Siege Engine Balance Invariants & Defending Siege (Milestone 16 — CLAUDE.md §19c)
        $siege90 = [
            ['type' => 'siege', 'tier' => $tier, 'count' => (int) round($size * 0.90)],
            ['type' => 'infantry', 'tier' => $tier, 'count' => $size - (int) round($size * 0.90)],
        ];
        $siege100 = [
            ['type' => 'siege', 'tier' => $tier, 'count' => $size],
        ];
        $siege25 = [
            ['type' => 'siege', 'tier' => $tier, 'count' => (int) round($size * 0.25)],
            ['type' => 'infantry', 'tier' => $tier, 'count' => (int) round($size * 0.25)],
            ['type' => 'archer', 'tier' => $tier, 'count' => (int) round($size * 0.25)],
            ['type' => 'cavalry', 'tier' => $tier, 'count' => $size - 3 * (int) round($size * 0.25)],
        ];

        $cityWith25Siege = [
            ['type' => 'infantry', 'tier' => $tier, 'count' => intdiv($size, 3)],
            ['type' => 'archer', 'tier' => $tier, 'count' => intdiv($size, 3)],
            ['type' => 'cavalry', 'tier' => $tier, 'count' => $size - 2 * intdiv($size, 3)],
            ['type' => 'siege', 'tier' => $tier, 'count' => (int) round($size / 3)], // 25% of total garrison (parked in Barracks)
        ];

        $siegeRows = [];
        $siegeCases = [
            ['90% Siege vs Balanced (Field — must lose >=70%)', $siege90, 'balanced', $compositions['Balanced'], 'balanced', 0.0],
            ['100% Siege vs Balanced (Field — must lose >=85%)', $siege100, 'balanced', $compositions['Balanced'], 'balanced', 0.0],
            ['25% Siege vs Balanced (Field — target 54-58%)', $siege25, 'balanced', $compositions['Balanced'], 'balanced', 0.0],
            ['No Siege vs High-Wall City (wall=0.30)', $compositions['Balanced'], 'balanced', $compositions['Balanced'], 'balanced', 0.30],
            ['25% Siege vs High-Wall City (wall=0.30)', $siege25, 'balanced', $compositions['Balanced'], 'balanced', 0.30],
            ['25% Siege vs Balanced (Spearhead Def)', $siege25, 'balanced', $compositions['Balanced'], 'spearhead', 0.0],
            ['Balanced vs City+25% Parked Siege (wall=0.00)', $compositions['Balanced'], 'balanced', $cityWith25Siege, 'balanced', 0.0],
            ['Balanced vs City+25% Parked Siege (wall=0.30)', $compositions['Balanced'], 'balanced', $cityWith25Siege, 'balanced', 0.30],
        ];
        foreach ($siegeCases as [$label, $atkArmy, $af, $defArmy, $df, $wall]) {
            [$win, $draw, $loss] = $this->runBatch(
                $atkArmy,
                $af,
                $defArmy,
                $df,
                $cfg,
                $battles,
                [],
                $wall,
            );
            $defWin = max(0.0, 100.0 - $win - $draw);
            $siegeRows[] = [$label, sprintf('%.1f%%', $win), sprintf('%.1f%%', $draw), sprintf('%.1f%%', $defWin), sprintf('%.1f', $loss)];
        }
        $this->info('--- 5b. Siege Engine Invariants & Defending Siege (Milestone 16) ---');
        $this->table(['Matchup', 'Atk Win%', 'Draw%', 'Def Win%', 'Avg Losses'], $siegeRows);

        return self::SUCCESS;
    }

    /**
     * @param  list<array{type: string, tier: int, count: int}>  $atk
     * @param  list<array{type: string, tier: int, count: int}>  $def
     * @param  array<string, mixed>  $cfg
     * @param  array<string, float>  $atkBonuses
     * @return array{0: float, 1: float, 2: float} [winPct, drawPct, avgAtkLoss]
     */
    private function runBatch(
        array $atk,
        string $atkForm,
        array $def,
        string $defForm,
        array $cfg,
        int $battles,
        array $atkBonuses = [],
        float $wallBonus = 0.0,
    ): array {
        $wins = 0;
        $draws = 0;
        $losses = 0.0;

        for ($i = 0; $i < $battles; $i++) {
            $res = BattleSimulator::run(
                ['troops' => $atk, 'formation' => $atkForm, 'bonuses' => $atkBonuses],
                ['troops' => $def, 'formation' => $defForm, 'wall_bonus' => $wallBonus],
                $cfg,
                mode: 'pvp',
                seed: $i + 1,
            );
            if ($res['winner'] === 'attacker') {
                $wins++;
            } elseif ($res['winner'] === 'draw') {
                $draws++;
            }
            $losses += ($res['attacker']['dead_total'] + $res['attacker']['wounded_total']);
        }

        return [($wins / $battles) * 100, ($draws / $battles) * 100, $losses / $battles];
    }
}
