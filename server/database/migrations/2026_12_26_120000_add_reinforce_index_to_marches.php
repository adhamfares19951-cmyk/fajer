<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('marches', function (Blueprint $table) {
            $table->index(['target_city_id', 'purpose', 'status'], 'marches_target_purpose_status_idx');
        });
    }

    public function down(): void
    {
        Schema::table('marches', function (Blueprint $table) {
            $table->dropIndex('marches_target_purpose_status_idx');
        });
    }
};
