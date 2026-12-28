<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('gold_ledger', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->bigInteger('delta');
            $table->unsignedBigInteger('balance_after');
            $table->string('reason', 64);
            $table->string('idempotency_key', 120)->unique();
            $table->nullableMorphs('ref');
            $table->timestamp('created_at')->useCurrent();

            $table->index(['user_id', 'created_at']);
        });

        Schema::create('reward_grants', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('idempotency_key', 120)->unique();
            $table->string('reason', 64);
            $table->json('bundle');
            $table->json('granted');
            $table->nullableMorphs('ref');
            $table->timestamp('created_at')->useCurrent();

            $table->index(['city_id', 'created_at']);
        });

        // Idempotent opening-balance backfill for existing wallets.
        $now = now();
        DB::table('user_wallets')
            ->select(['user_id', 'gold'])
            ->orderBy('user_id')
            ->chunk(500, function ($wallets) use ($now): void {
                $rows = [];
                foreach ($wallets as $wallet) {
                    $gold = (int) $wallet->gold;
                    $rows[] = [
                        'user_id' => (int) $wallet->user_id,
                        'delta' => $gold,
                        'balance_after' => $gold,
                        'reason' => 'opening_balance',
                        'idempotency_key' => "opening_balance:{$wallet->user_id}",
                        'ref_type' => null,
                        'ref_id' => null,
                        'created_at' => $now,
                    ];
                }
                if ($rows !== []) {
                    DB::table('gold_ledger')->insertOrIgnore($rows);
                }
            });
    }

    public function down(): void
    {
        Schema::dropIfExists('reward_grants');
        Schema::dropIfExists('gold_ledger');
    }
};
