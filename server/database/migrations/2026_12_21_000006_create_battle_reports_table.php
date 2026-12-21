<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('battle_reports', function (Blueprint $table) {
            $table->id();
            $table->foreignId('attacker_city_id')->constrained('cities')->cascadeOnDelete();
            $table->foreignId('defender_city_id')->nullable()->constrained('cities')->nullOnDelete();
            $table->string('mode', 24)->default('pve');
            $table->string('target_label', 64)->nullable();
            $table->unsignedBigInteger('seed');
            $table->string('winner', 16); // attacker | defender
            $table->json('input');
            $table->json('result');
            $table->json('round_log');
            $table->timestamp('read_at')->nullable();
            $table->timestamps();

            $table->index(['attacker_city_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('battle_reports');
    }
};
