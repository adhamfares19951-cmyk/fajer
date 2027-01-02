<?php

namespace App\Console\Commands;

use App\Models\BattleReport;
use Illuminate\Console\Command;

/**
 * Night 2 / stage 2, extended in night 3 / stage 1.
 *
 * Deletes reports older than the retention window (config/game/retention.php) in batches, and
 * never touches a report that a mail, an active march or a rally still points at. The permanent
 * per-city counters in city_battle_records are not affected, so the battle log never shrinks.
 */
class PruneBattleReports extends Command
{
    protected $signature = 'game:prune-battle-reports
        {--days= : Keep every report newer than this many days (default from config/game/retention.php)}
        {--chunk= : Rows per delete (default from config/game/retention.php)}
        {--dry-run : Count what would be deleted without deleting}';

    protected $description = 'Delete old battle reports that nothing points at any more';

    public function handle(): int
    {
        $config = (array) config('game.retention', []);
        $days = max(1, (int) ($this->option('days') ?: ($config['battle_reports_days'] ?? 90)));
        $chunk = max(1, (int) ($this->option('chunk') ?: ($config['chunk'] ?? 500)));
        $cutoff = now()->subDays($days);

        $query = static fn () => BattleReport::query()
            ->where('created_at', '<', $cutoff)
            ->whereNotExists(static function ($sub): void {
                $sub->selectRaw('1')->from('mails')->whereColumn('mails.battle_report_id', 'battle_reports.id');
            })
            ->whereNotExists(static function ($sub): void {
                $sub->selectRaw('1')->from('marches')->whereColumn('marches.battle_report_id', 'battle_reports.id');
            })
            ->whereNotExists(static function ($sub): void {
                $sub->selectRaw('1')->from('rallies')->whereColumn('rallies.battle_report_id', 'battle_reports.id');
            });

        if ($this->option('dry-run')) {
            $this->info(sprintf('Would delete %d battle report(s) older than %d days.', $query()->count(), $days));

            return self::SUCCESS;
        }

        $deleted = 0;
        $guard = 0;
        while ($guard++ < 10_000) {
            $ids = $query()->orderBy('id')->limit($chunk)->pluck('id')->all();
            if ($ids === []) {
                break;
            }

            $deleted += BattleReport::query()->whereIn('id', $ids)->delete();
        }

        $this->info(sprintf('Deleted %d battle report(s) older than %d days.', $deleted, $days));

        return self::SUCCESS;
    }
}
