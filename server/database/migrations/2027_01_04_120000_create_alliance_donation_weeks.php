<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Night 3 / stage 7: what each member gave, week by week.
 * Recording starts with this migration; the screen says from which week it counts.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('alliance_donation_weeks', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('alliance_id')->constrained()->cascadeOnDelete();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->date('week_start');
            $table->unsignedBigInteger('amount')->default(0);
            $table->timestamps();

            $table->unique(['alliance_id', 'city_id', 'week_start']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('alliance_donation_weeks');
    }
};
