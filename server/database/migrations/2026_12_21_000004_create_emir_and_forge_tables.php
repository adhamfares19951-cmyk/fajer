<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('emirs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->unique()->constrained()->cascadeOnDelete();
            $table->unsignedTinyInteger('level')->default(1);
            $table->unsignedBigInteger('xp')->default(0);
            $table->unsignedSmallInteger('energy')->default(100);
            $table->unsignedSmallInteger('stamina')->default(100);
            $table->timestamp('daily_chest_at')->nullable();
            $table->boolean('starter_chest_claimed')->default(false);
            $table->timestamps();
        });

        Schema::create('emir_items', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('set_key', 32);
            $table->string('slot_type', 24);
            $table->string('quality', 16);
            $table->string('equipped_slot', 24)->nullable();
            $table->boolean('crafting_locked')->default(false);
            $table->timestamps();

            $table->index(['city_id', 'equipped_slot']);
        });

        Schema::create('materials', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('material_key', 32);
            $table->string('quality', 16);
            $table->unsignedInteger('quantity')->default(0);
            $table->timestamps();

            $table->unique(['city_id', 'material_key', 'quality']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('materials');
        Schema::dropIfExists('emir_items');
        Schema::dropIfExists('emirs');
    }
};
