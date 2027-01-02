<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Night 3 / stage 3: friendships between two cities, one row per pair. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('friendships', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained('cities')->cascadeOnDelete();
            $table->foreignId('friend_city_id')->constrained('cities')->cascadeOnDelete();
            $table->foreignId('requested_by_city_id')->constrained('cities')->cascadeOnDelete();
            $table->string('status', 16)->default('pending'); // pending | accepted
            $table->timestamp('accepted_at')->nullable();
            $table->timestamps();

            $table->unique(['city_id', 'friend_city_id']);
            $table->index(['friend_city_id', 'status']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('friendships');
    }
};
