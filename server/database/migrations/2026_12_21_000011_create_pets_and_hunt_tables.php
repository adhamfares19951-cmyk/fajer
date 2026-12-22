<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('city_pet_states', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->unique()->constrained()->cascadeOnDelete();
            $table->unsignedInteger('pet_food')->default(0);
            $table->unsignedInteger('hunt_tokens')->default(0);
            $table->unsignedInteger('total_hunt_points')->default(0);
            $table->unsignedInteger('weekly_hunt_points')->default(0);
            $table->string('weekly_hunt_week', 10)->nullable(); // ISO week YYYY-Www in kingdom TZ
            $table->timestamps();
        });

        Schema::create('player_pets', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('pet_key', 40);
            $table->boolean('unlocked')->default(false);
            $table->unsignedSmallInteger('level')->default(1);
            $table->unsignedInteger('shards')->default(0);
            $table->boolean('active')->default(false);
            $table->timestamps();

            $table->unique(['city_id', 'pet_key']);
        });

        Schema::create('hunt_runs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('day', 10); // YYYY-MM-DD in kingdom timezone
            $table->unsignedBigInteger('seed');
            $table->unsignedSmallInteger('target_count')->default(0);
            $table->unsignedSmallInteger('arrows_used')->default(0);
            $table->unsignedSmallInteger('hits')->default(0);
            $table->unsignedSmallInteger('bullseyes')->default(0);
            $table->unsignedInteger('points')->default(0);
            $table->json('rewards')->nullable();
            $table->string('status', 16)->default('open'); // open | completed
            $table->timestamp('completed_at')->nullable();
            $table->timestamps();

            $table->index(['city_id', 'day']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('hunt_runs');
        Schema::dropIfExists('player_pets');
        Schema::dropIfExists('city_pet_states');
    }
};
