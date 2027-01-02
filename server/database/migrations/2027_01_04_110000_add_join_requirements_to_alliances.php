<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Night 3 / stage 7: an alliance can ask for a palace level and a power before it takes anyone. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('alliances', function (Blueprint $table): void {
            // Null means "no condition".
            $table->unsignedTinyInteger('min_palace_level')->nullable()->after('join_mode');
            $table->unsignedBigInteger('min_power')->nullable()->after('min_palace_level');
        });
    }

    public function down(): void
    {
        Schema::table('alliances', function (Blueprint $table): void {
            $table->dropColumn(['min_palace_level', 'min_power']);
        });
    }
};
