<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('map_favorites', function (Blueprint $table) {
            $table->id();
            $table->foreignId('city_id')->constrained()->cascadeOnDelete();
            $table->unsignedInteger('x');
            $table->unsignedInteger('y');
            $table->string('label', 40)->nullable();
            $table->timestamps();

            $table->unique(['city_id', 'x', 'y']);
        });

        Schema::table('map_tiles', function (Blueprint $table) {
            $table->index(['kingdom_id', 'type', 'level'], 'map_tiles_kingdom_type_level_idx');
        });
    }

    public function down(): void
    {
        Schema::table('map_tiles', function (Blueprint $table) {
            $table->dropIndex('map_tiles_kingdom_type_level_idx');
        });

        Schema::dropIfExists('map_favorites');
    }
};
