<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('player_heroes', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('hero_key', 48);
            $table->boolean('recruited')->default(false);
            $table->unsignedTinyInteger('level')->default(1);
            $table->unsignedInteger('xp')->default(0);
            $table->unsignedTinyInteger('stars')->default(1);
            $table->unsignedInteger('shards')->default(0);
            $table->string('status', 16)->default('idle');
            $table->timestamps();

            $table->unique(['city_id', 'hero_key']);
        });

        Schema::create('hero_recruit_states', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->unique()->constrained()->cascadeOnDelete();
            $table->unsignedSmallInteger('advanced_pity')->default(0);
            $table->timestamp('free_basic_at')->nullable();
            $table->timestamp('free_advanced_at')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('hero_recruit_states');
        Schema::dropIfExists('player_heroes');
    }
};
