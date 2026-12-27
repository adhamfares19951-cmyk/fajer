<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('rallies', function (Blueprint $table) {
            $table->id();
            $table->foreignId('kingdom_id')->constrained('kingdoms')->cascadeOnDelete();
            $table->foreignId('alliance_id')->constrained('alliances')->cascadeOnDelete();
            $table->foreignId('leader_city_id')->nullable()->constrained('cities')->nullOnDelete();
            $table->string('target_type', 32); // city | big_raider_camp
            $table->foreignId('target_tile_id')->nullable()->constrained('map_tiles')->nullOnDelete();
            $table->foreignId('target_city_id')->nullable()->constrained('cities')->nullOnDelete();
            $table->unsignedSmallInteger('target_x');
            $table->unsignedSmallInteger('target_y');
            $table->string('target_label', 100);
            $table->unsignedSmallInteger('target_level')->nullable();
            $table->string('formation', 32)->default('balanced');
            $table->unsignedBigInteger('hero_id')->nullable();
            $table->string('hero_key', 64)->nullable();
            $table->string('leader_name', 100);
            $table->unsignedSmallInteger('leader_x');
            $table->unsignedSmallInteger('leader_y');
            $table->unsignedSmallInteger('duration_minutes');
            $table->unsignedInteger('max_troops');
            $table->string('status', 24)->default('gathering'); // gathering | marching | resolved | cancelled
            $table->timestamp('launches_at');
            $table->timestamp('launched_at')->nullable();
            $table->timestamp('arrives_at')->nullable();
            $table->timestamp('resolved_at')->nullable();
            $table->string('cancel_reason', 64)->nullable();
            $table->foreignId('battle_report_id')->nullable()->constrained('battle_reports')->nullOnDelete();
            $table->json('leader_bonuses_snapshot')->nullable();
            $table->boolean('leader_hungry_snapshot')->default(false);
            $table->timestamps();

            $table->index(['alliance_id', 'status'], 'rallies_alliance_status_idx');
            $table->index(['status', 'launches_at'], 'rallies_status_launches_idx');
            $table->index(['status', 'arrives_at'], 'rallies_status_arrives_idx');
            $table->index(['target_city_id', 'status'], 'rallies_target_city_status_idx');
        });

        Schema::create('rally_participants', function (Blueprint $table) {
            $table->id();
            $table->foreignId('rally_id')->constrained('rallies')->cascadeOnDelete();
            $table->foreignId('city_id')->nullable()->constrained('cities')->nullOnDelete();
            $table->foreignId('march_id')->nullable()->constrained('marches')->nullOnDelete();
            $table->boolean('is_leader')->default(false);
            $table->string('status', 24)->default('marching_to_leader');
            $table->json('troops');
            $table->unsignedInteger('troops_count');
            $table->unsignedSmallInteger('energy_spent')->default(0);
            $table->timestamp('energy_refunded_at')->nullable();
            $table->timestamp('joined_at');
            $table->timestamp('arrives_at_leader');
            $table->timestamps();

            $table->unique(['rally_id', 'city_id'], 'rally_participants_rally_city_unique');
            $table->index(['city_id', 'status'], 'rally_participants_city_status_idx');
        });

        Schema::create('rally_daily_rewards', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained('cities')->cascadeOnDelete();
            $table->string('day', 10);
            $table->unsignedSmallInteger('count')->default(0);
            $table->timestamps();

            $table->unique(['city_id', 'day'], 'rally_daily_rewards_city_day_unique');
        });

        Schema::table('marches', function (Blueprint $table) {
            $table->foreignId('rally_id')->nullable()->after('target_city_id')->constrained('rallies')->nullOnDelete();
            $table->index(['rally_id', 'status'], 'marches_rally_status_idx');
        });
    }

    public function down(): void
    {
        Schema::table('marches', function (Blueprint $table) {
            $table->dropIndex('marches_rally_status_idx');
            $table->dropConstrainedForeignId('rally_id');
        });
        Schema::dropIfExists('rally_daily_rewards');
        Schema::dropIfExists('rally_participants');
        Schema::dropIfExists('rallies');
    }
};
