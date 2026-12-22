<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->string('legendary_univ_week', 10)->nullable()->after('universal_shards');
            $table->unsignedInteger('legendary_univ_used')->default(0)->after('legendary_univ_week');
        });
    }

    public function down(): void
    {
        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->dropColumn(['legendary_univ_week', 'legendary_univ_used']);
        });
    }
};
