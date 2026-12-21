<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('emirs', function (Blueprint $table) {
            $table->timestamp('energy_at')->nullable()->after('energy');
        });

        Schema::create('marches', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->foreignId('hero_id')->nullable()->constrained('player_heroes')->nullOnDelete();
            $table->foreignId('target_tile_id')->nullable()->constrained('map_tiles')->nullOnDelete();
            $table->foreignId('target_city_id')->nullable()->constrained('cities')->nullOnDelete();
            $table->string('purpose', 24); // gather | attack_pve | attack_city
            $table->string('formation', 24)->default('balanced');
            $table->unsignedSmallInteger('from_x');
            $table->unsignedSmallInteger('from_y');
            $table->unsignedSmallInteger('to_x');
            $table->unsignedSmallInteger('to_y');
            $table->json('troops');
            $table->json('loot')->nullable();
            $table->timestamp('departs_at');
            $table->timestamp('arrives_at');
            $table->timestamp('returns_at')->nullable();
            $table->string('status', 16)->default('marching'); // marching | returning | done
            $table->foreignId('battle_report_id')->nullable()->constrained('battle_reports')->nullOnDelete();
            $table->timestamps();

            $table->index(['city_id', 'status']);
            $table->index(['status', 'arrives_at']);
            $table->index(['status', 'returns_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('marches');
        Schema::table('emirs', function (Blueprint $table) {
            $table->dropColumn('energy_at');
        });
    }
};
