<?php

namespace App\Game\Services;

use App\Game\Exceptions\GameRuleViolation;
use App\Models\GoldLedger;
use App\Models\User;
use App\Models\UserWallet;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\DB;

/**
 * Single authorized mutator for user gold balances (Batch 24a).
 * Every credit/debit is atomic, locked, non-negative, idempotent, and recorded in `gold_ledger`.
 */
class GoldService
{
    /**
     * Initialize a new user's wallet and record its starting grant in `gold_ledger` once.
     */
    public function initWallet(User|int $user, int $startingGold, ?string $idempotencyKey = null): UserWallet
    {
        if ($startingGold < 0) {
            throw new \InvalidArgumentException('Starting gold cannot be negative.');
        }

        $userId = $user instanceof User ? (int) $user->id : $user;
        $key = $idempotencyKey ?? "opening_balance:{$userId}";

        return DB::transaction(function () use ($userId, $startingGold, $key) {
            $wallet = UserWallet::query()
                ->where('user_id', $userId)
                ->lockForUpdate()
                ->first();

            if ($wallet !== null) {
                return $wallet;
            }

            $wallet = UserWallet::create([
                'user_id' => $userId,
                'gold' => $startingGold,
            ]);

            if ($startingGold > 0) {
                GoldLedger::create([
                    'user_id' => $userId,
                    'delta' => $startingGold,
                    'balance_after' => $startingGold,
                    'reason' => 'starting_grant',
                    'idempotency_key' => $key,
                ]);
            }

            return $wallet;
        });
    }

    /**
     * Atomically credit gold to a user wallet with idempotency protection.
     */
    public function credit(
        User|int $user,
        int $amount,
        string $reason,
        string $idempotencyKey,
        ?Model $ref = null,
    ): GoldLedger {
        if ($amount <= 0) {
            throw new \InvalidArgumentException('Gold credit amount must be positive.');
        }
        if ($idempotencyKey === '') {
            throw new \InvalidArgumentException('Idempotency key is required.');
        }

        $userId = $user instanceof User ? (int) $user->id : $user;

        return DB::transaction(function () use ($userId, $amount, $reason, $idempotencyKey, $ref) {
            $existing = GoldLedger::query()
                ->where('idempotency_key', $idempotencyKey)
                ->lockForUpdate()
                ->first();
            if ($existing !== null) {
                return $existing;
            }

            $wallet = UserWallet::query()
                ->where('user_id', $userId)
                ->lockForUpdate()
                ->first();
            if ($wallet === null) {
                $wallet = UserWallet::create(['user_id' => $userId, 'gold' => 0]);
                $wallet = UserWallet::query()->where('user_id', $userId)->lockForUpdate()->firstOrFail();
            }

            $newBalance = (int) $wallet->gold + $amount;
            $wallet->gold = $newBalance;
            $wallet->save();

            return GoldLedger::create([
                'user_id' => $userId,
                'delta' => $amount,
                'balance_after' => $newBalance,
                'reason' => $reason,
                'idempotency_key' => $idempotencyKey,
                'ref_type' => $ref?->getMorphClass(),
                'ref_id' => $ref?->getKey(),
            ]);
        });
    }

    /**
     * Atomically debit gold from a user wallet, forbidding negative balances and duplicate charges.
     */
    public function debit(
        User|int $user,
        int $amount,
        string $reason,
        string $idempotencyKey,
        ?Model $ref = null,
    ): GoldLedger {
        if ($amount <= 0) {
            throw new \InvalidArgumentException('Gold debit amount must be positive.');
        }
        if ($idempotencyKey === '') {
            throw new \InvalidArgumentException('Idempotency key is required.');
        }

        $userId = $user instanceof User ? (int) $user->id : $user;

        return DB::transaction(function () use ($userId, $amount, $reason, $idempotencyKey, $ref) {
            $existing = GoldLedger::query()
                ->where('idempotency_key', $idempotencyKey)
                ->lockForUpdate()
                ->first();
            if ($existing !== null) {
                return $existing;
            }

            $wallet = UserWallet::query()
                ->where('user_id', $userId)
                ->lockForUpdate()
                ->firstOrFail();

            if ((int) $wallet->gold < $amount) {
                throw new GameRuleViolation('not_enough_gold', 'Not enough gold.');
            }

            $newBalance = (int) $wallet->gold - $amount;
            $wallet->gold = $newBalance;
            $wallet->save();

            return GoldLedger::create([
                'user_id' => $userId,
                'delta' => -$amount,
                'balance_after' => $newBalance,
                'reason' => $reason,
                'idempotency_key' => $idempotencyKey,
                'ref_type' => $ref?->getMorphClass(),
                'ref_id' => $ref?->getKey(),
            ]);
        });
    }

    /**
     * Read-only reconciliation comparing SUM(gold_ledger.delta) against user_wallets.gold.
     *
     * @return list<array{user_id: int, wallet_gold: int, ledger_sum: int, diff: int}>
     */
    public function auditAll(?int $onlyUserId = null): array
    {
        $walletQuery = UserWallet::query()->select(['user_id', 'gold'])->orderBy('user_id');
        if ($onlyUserId !== null) {
            $walletQuery->where('user_id', $onlyUserId);
        }
        $wallets = $walletQuery->get();

        $ledgerQuery = DB::table('gold_ledger')
            ->selectRaw('user_id, COALESCE(SUM(delta), 0) AS ledger_sum')
            ->groupBy('user_id');
        if ($onlyUserId !== null) {
            $ledgerQuery->where('user_id', $onlyUserId);
        }
        $ledgerSums = $ledgerQuery->pluck('ledger_sum', 'user_id');

        $mismatches = [];
        $seen = [];

        foreach ($wallets as $wallet) {
            $uid = (int) $wallet->user_id;
            $seen[$uid] = true;
            $walletGold = (int) $wallet->gold;
            $ledgerSum = (int) ($ledgerSums[$uid] ?? 0);
            if ($walletGold !== $ledgerSum) {
                $mismatches[] = [
                    'user_id' => $uid,
                    'wallet_gold' => $walletGold,
                    'ledger_sum' => $ledgerSum,
                    'diff' => $walletGold - $ledgerSum,
                ];
            }
        }

        foreach ($ledgerSums as $uid => $sum) {
            $uidInt = (int) $uid;
            if (! isset($seen[$uidInt])) {
                $mismatches[] = [
                    'user_id' => $uidInt,
                    'wallet_gold' => 0,
                    'ledger_sum' => (int) $sum,
                    'diff' => -(int) $sum,
                ];
            }
        }

        return $mismatches;
    }
}
