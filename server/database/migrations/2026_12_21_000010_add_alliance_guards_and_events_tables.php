<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('cities', function (Blueprint $table) {
            $table->timestamp('alliance_cooldown_until')->nullable()->after('newbie_shield');
            $table->string('equipped_title', 40)->nullable()->after('alliance_cooldown_until');
        });

        Schema::table('alliance_members', function (Blueprint $table) {
            $table->unsignedSmallInteger('help_honor_today')->default(0)->after('honor_points');
            $table->string('help_honor_day', 10)->nullable()->after('help_honor_today');
        });

        Schema::create('daily_states', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('day', 10); // YYYY-MM-DD in kingdom timezone
            $table->json('progress')->nullable();
            $table->json('claimed_chests')->nullable();
            $table->unsignedInteger('race_points')->default(0);
            $table->json('race_claimed')->nullable();
            $table->json('seasonal_claimed')->nullable();
            $table->timestamps();

            $table->unique(['city_id', 'day']);
        });

        Schema::create('sign_in_states', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->unique()->constrained()->cascadeOnDelete();
            $table->unsignedTinyInteger('streak_day')->default(0); // 0..7
            $table->string('last_claimed_day', 10)->nullable();
            $table->unsignedInteger('total_days')->default(0);
            $table->timestamps();
        });

        Schema::create('player_achievements', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('achievement_key', 40);
            $table->timestamp('unlocked_at')->nullable();
            $table->timestamp('claimed_at')->nullable();
            $table->timestamps();

            $table->unique(['city_id', 'achievement_key']);
        });

        Schema::create('player_titles', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('title_key', 40);
            $table->timestamp('unlocked_at')->useCurrent();
            $table->timestamps();

            $table->unique(['city_id', 'title_key']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('player_titles');
        Schema::dropIfExists('player_achievements');
        Schema::dropIfExists('sign_in_states');
        Schema::dropIfExists('daily_states');

        Schema::table('alliance_members', function (Blueprint $table) {
            $table->dropColumn(['help_honor_today', 'help_honor_day']);
        });

        Schema::table('cities', function (Blueprint $table) {
            $table->dropColumn(['alliance_cooldown_until', 'equipped_title']);
        });
    }
};
