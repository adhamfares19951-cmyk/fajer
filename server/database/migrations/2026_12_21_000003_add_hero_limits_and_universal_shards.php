<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->unsignedSmallInteger('monthly_gold_pulls')->default(0)->after('advanced_pity');
            $table->string('monthly_gold_month', 7)->nullable()->after('monthly_gold_pulls');
            $table->unsignedInteger('universal_shards')->default(10)->after('monthly_gold_month');
        });
    }

    public function down(): void
    {
        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->dropColumn(['monthly_gold_pulls', 'monthly_gold_month', 'universal_shards']);
        });
    }
};
