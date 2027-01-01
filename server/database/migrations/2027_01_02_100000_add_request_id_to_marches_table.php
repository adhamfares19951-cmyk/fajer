<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /** Additive only: old marches keep a null request_id (many nulls are allowed in a unique index). */
    public function up(): void
    {
        Schema::table('marches', function (Blueprint $table) {
            $table->string('request_id', 64)->nullable();
            $table->unique(['city_id', 'request_id'], 'marches_city_request_unique');
        });
    }

    public function down(): void
    {
        Schema::table('marches', function (Blueprint $table) {
            $table->dropUnique('marches_city_request_unique');
        });
        Schema::table('marches', function (Blueprint $table) {
            $table->dropColumn('request_id');
        });
    }
};
