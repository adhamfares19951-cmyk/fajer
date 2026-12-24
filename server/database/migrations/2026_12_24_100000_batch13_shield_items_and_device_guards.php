<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Player bag of consumable items (CLAUDE.md §18). Shields are the first ones.
        Schema::create('inventory', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->string('item_key', 50);
            $table->unsignedInteger('quantity')->default(0);
            $table->timestamps();
            $table->unique(['city_id', 'item_key']);
        });

        Schema::table('cities', function (Blueprint $table) {
            $table->timestamp('shield_bought_at')->nullable();
        });

        // One lockable row per device, so two sign-ups at once cannot both pass the limit.
        Schema::create('device_guards', function (Blueprint $table) {
            $table->id();
            $table->char('device_hash', 64)->unique();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('device_guards');
        Schema::table('cities', fn (Blueprint $table) => $table->dropColumn('shield_bought_at'));
        Schema::dropIfExists('inventory');
    }
};
