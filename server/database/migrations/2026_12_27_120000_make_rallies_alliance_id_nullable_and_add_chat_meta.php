<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('rallies', function (Blueprint $table) {
            $table->dropForeign(['alliance_id']);
            $table->unsignedBigInteger('alliance_id')->nullable()->change();
            $table->foreign('alliance_id')->references('id')->on('alliances')->nullOnDelete();
        });

        Schema::table('alliance_messages', function (Blueprint $table) {
            $table->string('type', 32)->default('text')->after('sender_rank');
            $table->json('meta')->nullable()->after('body');
        });
    }

    public function down(): void
    {
        Schema::table('alliance_messages', function (Blueprint $table) {
            $table->dropColumn(['type', 'meta']);
        });

        Schema::table('rallies', function (Blueprint $table) {
            $table->dropForeign(['alliance_id']);
            $table->unsignedBigInteger('alliance_id')->nullable(false)->change();
            $table->foreign('alliance_id')->references('id')->on('alliances')->cascadeOnDelete();
        });
    }
};
