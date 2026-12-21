<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('emirs', function (Blueprint $table) {
            $table->unsignedTinyInteger('loadout_slots')->default(2)->after('starter_chest_claimed');
            $table->timestamp('skills_reset_at')->nullable()->after('loadout_slots');
        });

        Schema::create('gems', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('gem_key', 32);
            $table->unsignedTinyInteger('grade'); // 1..5
            $table->unsignedInteger('quantity')->default(0);
            $table->timestamps();

            $table->unique(['city_id', 'gem_key', 'grade']);
        });

        Schema::create('emir_item_gems', function (Blueprint $table) {
            $table->id();
            $table->foreignId('emir_item_id')->constrained('emir_items')->cascadeOnDelete();
            $table->unsignedTinyInteger('socket'); // 1..4
            $table->string('gem_key', 32);
            $table->unsignedTinyInteger('grade'); // 1..5
            $table->timestamps();

            $table->unique(['emir_item_id', 'socket']);
        });

        Schema::create('emir_loadouts', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->unsignedTinyInteger('slot_index'); // 1..4
            $table->string('name', 32);
            $table->json('slots'); // slot_name => emir_item_id
            $table->timestamps();

            $table->unique(['city_id', 'slot_index']);
        });

        Schema::create('emir_skills', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('node_key', 32);
            $table->unsignedTinyInteger('level')->default(0);
            $table->timestamps();

            $table->unique(['city_id', 'node_key']);
        });

        Schema::create('emir_skill_cooldowns', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('skill_key', 32);
            $table->timestamp('active_until')->nullable();
            $table->timestamp('ready_at');
            $table->timestamps();

            $table->unique(['city_id', 'skill_key']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('emir_skill_cooldowns');
        Schema::dropIfExists('emir_skills');
        Schema::dropIfExists('emir_loadouts');
        Schema::dropIfExists('emir_item_gems');
        Schema::dropIfExists('gems');

        Schema::table('emirs', function (Blueprint $table) {
            $table->dropColumn(['loadout_slots', 'skills_reset_at']);
        });
    }
};
