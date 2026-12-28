<?php

namespace App\Console\Commands;

use App\Game\Services\GoldService;
use Illuminate\Console\Command;

/** Read-only audit comparing SUM(gold_ledger.delta) against user_wallets.gold (Batch 24a). */
class AuditGoldLedger extends Command
{
    protected $signature = 'game:audit-gold {--user= : Audit a single user ID}';

    protected $description = 'Compare SUM(gold_ledger.delta) against user_wallets.gold without modifying any data';

    public function handle(GoldService $gold): int
    {
        $userOpt = $this->option('user');
        $userId = $userOpt !== null ? (int) $userOpt : null;

        $mismatches = $gold->auditAll($userId);

        if ($mismatches === []) {
            $this->info('Gold ledger audit clean: every wallet matches SUM(gold_ledger.delta).');

            return self::SUCCESS;
        }

        $this->error(sprintf('Found %d gold ledger mismatch(es):', count($mismatches)));
        $this->table(
            ['user_id', 'wallet_gold', 'ledger_sum', 'diff'],
            array_map(fn (array $row) => [
                $row['user_id'],
                $row['wallet_gold'],
                $row['ledger_sum'],
                $row['diff'],
            ], $mismatches),
        );

        return self::FAILURE;
    }
}
