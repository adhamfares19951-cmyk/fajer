<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('device_id', 128)->nullable()->index()->after('remember_token');
            $table->string('last_ip', 45)->nullable()->after('device_id');
        });

        Schema::create('user_vips', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->unique()->constrained()->cascadeOnDelete();
            $table->unsignedInteger('points')->default(0);
            $table->unsignedTinyInteger('level')->default(0);
            $table->string('last_daily_claim_day', 10)->nullable();
            $table->timestamp('subscription_until')->nullable();
            $table->json('cosmetics')->nullable();
            $table->string('equipped_frame', 40)->nullable();
            $table->string('equipped_castle_skin', 40)->nullable();
            $table->timestamps();
        });

        Schema::create('purchases', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('platform', 24)->default('google_play'); // google_play | fake
            $table->string('product_id', 64);
            $table->string('purchase_token', 191)->unique();
            $table->string('status', 20)->default('verified'); // verified | rejected | refunded
            $table->unsignedInteger('gold_granted')->default(0);
            $table->unsignedInteger('vip_points_granted')->default(0);
            $table->json('payload')->nullable();
            $table->timestamp('verified_at')->nullable();
            $table->timestamps();

            $table->index(['user_id', 'product_id', 'created_at']);
        });

        Schema::create('device_tokens', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('device_id', 128);
            $table->string('platform', 16)->default('android'); // android | ios
            $table->string('fcm_token', 512);
            $table->timestamp('last_seen_at')->useCurrent();
            $table->timestamps();

            $table->unique(['user_id', 'device_id']);
        });

        Schema::create('anti_cheat_audit_logs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->nullable()->constrained()->nullOnDelete();
            $table->unsignedBigInteger('target_user_id')->nullable()->index();
            $table->string('device_id', 128)->nullable()->index();
            $table->string('ip_address', 45)->nullable()->index();
            $table->string('event_type', 40);
            $table->string('severity', 16)->default('info'); // info | flag (manual review only — never auto-ban)
            $table->json('details')->nullable();
            $table->timestamp('reviewed_at')->nullable();
            $table->timestamps();
        });

        Schema::create('account_deletion_requests', function (Blueprint $table) {
            $table->id();
            $table->string('email', 191)->index();
            $table->string('player_name', 60);
            $table->string('reason', 300)->nullable();
            $table->string('status', 20)->default('pending'); // pending | completed
            $table->timestamp('processed_at')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('account_deletion_requests');
        Schema::dropIfExists('anti_cheat_audit_logs');
        Schema::dropIfExists('device_tokens');
        Schema::dropIfExists('purchases');
        Schema::dropIfExists('user_vips');

        Schema::table('users', function (Blueprint $table) {
            $table->dropIndex(['device_id']);
            $table->dropColumn(['device_id', 'last_ip']);
        });
    }
};
