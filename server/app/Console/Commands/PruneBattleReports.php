<?php

namespace App\Console\Commands;

use App\Models\BattleReport;
use Illuminate\Console\Command;

/**
 * Night 2 / stage 2: battle_reports grew forever (AUDIT-NIGHT-1 finding 2).
 * Deletes reports older than the retention window that no mail, march or rally
 * still points at. Read-only with --dry-run.
 */
class PruneBattleReports extends Command
{
    protected $signature = 'game:prune-battle-reports
        {--days=90 : Keep every report newer than this many days}
        {--dry-run : Count what would be deleted without deleting}';

    protected $description = 'Delete old battle reports that nothing points at any more';

    public function handle(): int
    {
        $days = max(1, (int) $this->option('days'));
        $cutoff = now()->subDays($days);

        $query = BattleReport::query()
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
            $this->info(sprintf('Would delete %d battle report(s) older than %d days.', (clone $query)->count(), $days));

            return self::SUCCESS;
        }

        $deleted = $query->delete();
        $this->info(sprintf('Deleted %d battle report(s) older than %d days.', $deleted, $days));

        return self::SUCCESS;
    }
}
