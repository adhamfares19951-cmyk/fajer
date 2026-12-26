<?php

namespace App\Console\Commands;

use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\ContentModerationService;
use App\Models\ContentReport;
use Illuminate\Console\Command;

/**
 * Milestone 15b — Moderator CLI for inspecting player/alliance UGC reports and resetting offending names/descriptions.
 *
 * Usage:
 *   php artisan game:moderate                        # List open reports
 *   php artisan game:moderate --status=all           # List all reports
 *   php artisan game:moderate --reset-name=5         # Reset target name for report #5
 *   php artisan game:moderate --reset-description=5  # Clear alliance description for report #5
 *   php artisan game:moderate --reset-all=5          # Reset both name & description for report #5
 *   php artisan game:moderate --dismiss=5            # Dismiss report #5
 */
class ModerateContent extends Command
{
    protected $signature = 'game:moderate
        {--status=open : Filter list by status (open|resolved|dismissed|all)}
        {--reset-name= : Report ID whose target name should be reset}
        {--reset-description= : Report ID whose alliance description should be cleared}
        {--reset-all= : Report ID whose target name and description should be reset}
        {--delete-message= : Report ID whose reported alliance chat message should be deleted}
        {--dismiss= : Report ID to dismiss without changes}
        {--note= : Optional moderator note recorded on the report}';

    protected $description = 'Inspect UGC content reports and reset offending player/alliance names or descriptions';

    public function handle(ContentModerationService $moderation): int
    {
        $note = $this->option('note') !== null ? (string) $this->option('note') : null;

        if ($this->option('reset-all') !== null) {
            return $this->applyReset($moderation, (int) $this->option('reset-all'), true, true, $note);
        }

        if ($this->option('reset-name') !== null || $this->option('reset-description') !== null) {
            $id = (int) ($this->option('reset-name') ?? $this->option('reset-description'));

            return $this->applyReset(
                $moderation,
                $id,
                $this->option('reset-name') !== null,
                $this->option('reset-description') !== null,
                $note,
            );
        }

        if ($this->option('delete-message') !== null) {
            return $this->applyDeleteMessage($moderation, (int) $this->option('delete-message'), $note);
        }

        if ($this->option('dismiss') !== null) {
            $id = (int) $this->option('dismiss');
            $report = ContentReport::query()->find($id);
            if ($report === null) {
                $this->error("Report #{$id} not found.");

                return self::FAILURE;
            }
            $moderation->dismissReport($report, $note);
            $this->info("Report #{$id} dismissed.");

            return self::SUCCESS;
        }

        $status = (string) $this->option('status');
        $query = ContentReport::query()->orderByDesc('id')->limit(50);
        if ($status !== 'all') {
            $query->where('status', $status);
        }

        $reports = $query->get();
        if ($reports->isEmpty()) {
            $this->info("No reports found (status={$status}).");

            return self::SUCCESS;
        }

        $rows = $reports->map(function (ContentReport $r) {
            $snap = $r->target_snapshot ?? [];
            $label = match ($r->target_type) {
                ContentReport::TARGET_ALLIANCE => trim(($snap['name'] ?? '').' ['.($snap['tag'] ?? '').']'),
                ContentReport::TARGET_ALLIANCE_MESSAGE => trim(
                    ($snap['sender_name'] ?? '?').': '.mb_strimwidth((string) ($snap['body'] ?? ''), 0, 60, '…', 'UTF-8')
                ),
                default => (string) ($snap['city_name'] ?? $snap['user_name'] ?? ''),
            };

            return [
                $r->id,
                $r->target_type,
                $r->target_id,
                $label,
                $r->reason,
                $r->status,
                $r->moderator_action ?? '-',
                $r->created_at?->toDateTimeString() ?? '-',
            ];
        })->all();

        $this->table(
            ['ID', 'Type', 'Target ID', 'Snapshot', 'Reason', 'Status', 'Action', 'Created At'],
            $rows,
        );

        return self::SUCCESS;
    }

    private function applyReset(
        ContentModerationService $moderation,
        int $reportId,
        bool $resetName,
        bool $resetDescription,
        ?string $note,
    ): int {
        $report = ContentReport::query()->find($reportId);
        if ($report === null) {
            $this->error("Report #{$reportId} not found.");

            return self::FAILURE;
        }

        try {
            $resolved = $moderation->resolveWithReset($report, $resetName, $resetDescription, $note);
        } catch (GameRuleViolation $e) {
            $this->error($e->getMessage());

            return self::FAILURE;
        }
        $this->info("Report #{$resolved->id} resolved ({$resolved->moderator_action}) for {$resolved->target_type} #{$resolved->target_id}.");

        return self::SUCCESS;
    }

    private function applyDeleteMessage(
        ContentModerationService $moderation,
        int $reportId,
        ?string $note,
    ): int {
        $report = ContentReport::query()->find($reportId);
        if ($report === null) {
            $this->error("Report #{$reportId} not found.");

            return self::FAILURE;
        }

        try {
            $resolved = $moderation->resolveDeleteMessage($report, $note);
        } catch (GameRuleViolation $e) {
            $this->error($e->getMessage());

            return self::FAILURE;
        }

        $this->info("Report #{$resolved->id} resolved (delete_message) for message #{$resolved->target_id}.");

        return self::SUCCESS;
    }
}
