<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // 1. Replace gold-based hero summoning with non-monetized summon_seals.
        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->unsignedInteger('summon_seals')->default(0)->after('universal_shards');
            $table->dropColumn(['monthly_gold_pulls', 'monthly_gold_month']);
        });

        // 2. Per-item weekly caps for Alliance Shop (e.g. universal_shard & summon_seal).
        Schema::table('alliance_members', function (Blueprint $table) {
            $table->json('weekly_shop_buys')->nullable()->after('weekly_shard_week');
        });

        // 3. Player & Alliance UGC moderation reports.
        Schema::create('reports', function (Blueprint $table) {
            $table->id();
            $table->foreignId('reporter_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('target_type', 24)->index(); // player | alliance
            $table->unsignedBigInteger('target_id')->index(); // city_id for player, alliance_id for alliance
            $table->json('target_snapshot')->nullable();
            $table->string('reason', 40);
            $table->string('details', 500)->nullable();
            $table->string('status', 20)->default('open')->index(); // open | resolved | dismissed
            $table->string('moderator_action', 40)->nullable();
            $table->string('moderator_note', 300)->nullable();
            $table->timestamp('resolved_at')->nullable();
            $table->timestamps();

            $table->index(['target_type', 'target_id', 'status']);
            $table->index(['reporter_user_id', 'target_type', 'target_id', 'status'], 'reports_reporter_target_status_idx');
        });

        // 4. Anonymized purchase retention on account deletion (accounting/tax compliance):
        //    keep product_id, amount_cents, currency, order_id, created_at; set user_id = null.
        Schema::table('purchases', function (Blueprint $table) {
            $table->unsignedInteger('amount_cents')->default(0)->after('product_id');
            $table->string('currency', 8)->default('USD')->after('amount_cents');
            $table->string('order_id', 128)->nullable()->index()->after('purchase_token');
        });

        Schema::table('purchases', function (Blueprint $table) {
            $table->dropForeign(['user_id']);
        });

        Schema::table('purchases', function (Blueprint $table) {
            $table->unsignedBigInteger('user_id')->nullable()->change();
            $table->foreign('user_id')->references('id')->on('users')->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('purchases', function (Blueprint $table) {
            $table->dropForeign(['user_id']);
            $table->dropColumn(['amount_cents', 'currency', 'order_id']);
        });

        Schema::table('purchases', function (Blueprint $table) {
            $table->unsignedBigInteger('user_id')->nullable(false)->change();
            $table->foreign('user_id')->references('id')->on('users')->cascadeOnDelete();
        });

        Schema::dropIfExists('reports');

        Schema::table('alliance_members', function (Blueprint $table) {
            $table->dropColumn('weekly_shop_buys');
        });

        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->unsignedSmallInteger('monthly_gold_pulls')->default(0)->after('advanced_pity');
            $table->string('monthly_gold_month', 7)->nullable()->after('monthly_gold_pulls');
            $table->dropColumn('summon_seals');
        });
    }
};
