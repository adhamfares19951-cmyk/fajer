<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Services\BuildingService;
use App\Game\Services\ResearchService;
use Illuminate\Console\Command;

/**
 * Night 4 / stage 6: the economy questions, read straight from the config tables.
 *
 * Read-only and rerunnable:
 *
 *     php artisan game:simulate-economy
 *
 * Everything it prints comes from the same functions the game uses to price a build or a research,
 * so the tables in docs/ECONOMY-SIM.md cannot drift from the game.
 */
class SimulateEconomy extends Command
{
    protected $signature = 'game:simulate-economy {--jump=2.2 : A step bigger than this multiple is reported as a jump}';

    protected $description = 'Print the build-time curve, the free speedups, the chests and the research curve';

    public function handle(BuildingService $buildings, ResearchService $research): int
    {
        $jump = (float) $this->option('jump');
        $this->line('game:simulate-economy');

        // 1. Build time per level, per building, and how long the whole ladder takes.
        $rows = [];
        $worst = [];
        foreach (GameConfig::buildingTypes() as $type) {
            $max = (int) GameConfig::building($type)['max'];
            $cumulative = 0;
            $biggestStep = ['level' => 1, 'from' => 0, 'to' => 0];
            for ($level = 1; $level <= $max; $level++) {
                $seconds = $buildings->secondsFor($type, $level);
                $cumulative += $seconds;
                $previous = $level > 1 ? $buildings->secondsFor($type, $level - 1) : 0;
                if ($previous > 0 && $seconds / $previous > $biggestStep['to']) {
                    $biggestStep = ['level' => $level, 'from' => $previous, 'to' => $seconds];
                }
            }
            $rows[] = [
                $type,
                $max,
                $this->duration($buildings->secondsFor($type, 1)),
                $this->duration($buildings->secondsFor($type, 10)),
                $this->duration($buildings->secondsFor($type, 20)),
                $this->duration($buildings->secondsFor($type, $max)),
                $this->duration($cumulative),
            ];
            $worst[$type] = $biggestStep;
        }
        $this->info('--- 1. Build time per level and the whole ladder ---');
        $this->table(['Building', 'Max', 'L1', 'L10', 'L20', 'Last level', 'Whole ladder'], $rows);

        // 2. Where the ladder jumps: a level that costs more than the previous one times $jump.
        $rows = [];
        foreach ($worst as $type => $step) {
            if ($step['from'] > 0 && $step['to'] / $step['from'] > $jump) {
                $rows[] = [
                    $type,
                    'L'.$step['level'],
                    $this->duration($step['from']),
                    $this->duration($step['to']),
                    sprintf('x%.2f', $step['to'] / $step['from']),
                ];
            }
        }
        $this->info("--- 2. Steps bigger than x{$jump} (build time) ---");
        $this->table(['Building', 'Level', 'Before', 'After', 'Jump'], $rows);

        // 3. Free speedups: how much of a build each free path covers.
        $freeFinish = GameConfig::freeFinishSeconds();
        $beginner = GameConfig::tutorialConfig()['beginner_free_speedups'] ?? [];
        $rows = [];
        foreach ([1, 5, 10, 15, 20] as $level) {
            $seconds = $buildings->secondsFor('palace', $level);
            $rows[] = [
                'palace L'.$level,
                $this->duration($seconds),
                $this->duration($freeFinish),
                $seconds > 0 ? sprintf('%.1f%%', min(100, $freeFinish / $seconds * 100)) : '—',
            ];
        }
        $this->info('--- 3. The free-finish window against a palace build ---');
        $this->table(['Build', 'Time', 'Free finish', 'Covered'], $rows);
        $this->line(sprintf(
            'beginner free speedups: %d of them, max timer %s, expire after %d days',
            (int) ($beginner['count'] ?? 0),
            $this->duration((int) ($beginner['max_seconds'] ?? 0)),
            (int) ($beginner['expires_days'] ?? 0),
        ));

        // 4. Resource chests: what one chest gives, and what a week of free chests is worth.
        $catalog = GameConfig::itemsConfig()['catalog'] ?? [];
        $chestRows = [];
        $weekOfChests = [];
        foreach ($catalog as $key => $def) {
            if (($def['category'] ?? '') !== 'resource_chest') {
                continue;
            }
            $sum = 0;
            foreach (($def['resources'] ?? []) as $amount) {
                $sum += (int) $amount;
            }
            $chestRows[] = [$key, (string) $sum, (string) json_encode($def['resources'] ?? [], JSON_UNESCAPED_UNICODE)];
            $weekOfChests[$key] = $sum;
        }
        $this->info('--- 4. Resource chests in the item catalog ---');
        $this->table(['Chest', 'Total resources', 'Contents'], $chestRows);

        // 5. What a week of daily free rewards is worth against one mid-game upgrade.
        $daily = GameConfig::eventsConfig()['daily_chests'] ?? [];
        $dailyTotal = 0;
        foreach ($daily as $bundle) {
            foreach (($bundle['resources'] ?? []) as $amount) {
                $dailyTotal += (int) $amount;
            }
        }
        $signIn = GameConfig::eventsConfig()['sign_in_rewards'] ?? [];
        $signTotal = 0;
        foreach ($signIn as $bundle) {
            foreach (($bundle['resources'] ?? []) as $amount) {
                $signTotal += (int) $amount;
            }
        }
        $palace20 = $buildings->costFor('palace', 20);
        $palace20Total = array_sum(array_map('intval', $palace20));
        $this->info('--- 5. A week of free rewards against one palace 20 upgrade ---');
        $this->table(
            ['Source', 'Resources'],
            [
                ['daily chests (all 5, one day)', (string) $dailyTotal],
                ['sign-in (one week)', (string) $signTotal],
                ['palace level 20 costs', (string) $palace20Total],
                ['weeks of sign-in to pay it', $signTotal > 0 ? sprintf('%.1f', $palace20Total / $signTotal) : '—'],
            ],
        );

        // 6. Research: the twenty second-stage techs, and any jump over the threshold.
        $techs = GameConfig::researchTechs();
        $rows = [];
        $jumps = [];
        $totalSeconds = 0;
        $secondStage = 0;
        foreach ($techs as $key => $def) {
            $max = (int) $def['max'];
            $seconds = 0;
            $previous = 0;
            for ($level = 1; $level <= $max; $level++) {
                $s = $research->baseSecondsFor($key, $level);
                $seconds += $s;
                if ($previous > 0 && $s / $previous > $jump) {
                    $jumps[] = [$key, 'L'.$level, $this->duration($previous), $this->duration($s), sprintf('x%.2f', $s / $previous)];
                }
                $previous = $s;
            }
            $totalSeconds += $seconds;
            if ((int) ($def['house_level'] ?? 0) >= 2) {
                $secondStage++;
            }
            $rows[] = [$key, (string) $max, $this->duration($seconds)];
        }
        $this->info('--- 6. Research: time to max, per tech ('.count($techs).' techs) ---');
        $this->table(['Tech', 'Max level', 'To max'], array_slice($rows, 0, 20));
        $this->line(sprintf(
            'all research to max: %s; techs that need house level 2 or more: %d',
            $this->duration($totalSeconds),
            $secondStage,
        ));

        $this->info("--- 7. Research steps bigger than x{$jump} ---");
        $this->table(['Tech', 'Level', 'Before', 'After', 'Jump'], $jumps);

        return self::SUCCESS;
    }

    private function duration(int $seconds): string
    {
        if ($seconds < 60) {
            return $seconds.'s';
        }
        if ($seconds < 3600) {
            return sprintf('%.1fm', $seconds / 60);
        }
        if ($seconds < 86400) {
            return sprintf('%.1fh', $seconds / 3600);
        }

        return sprintf('%.1fd', $seconds / 86400);
    }
}
