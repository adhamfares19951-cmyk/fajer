<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Night 3 / stage 2: a favourite mail is never pruned and never deleted by "delete all".
 * Additive only: one nullable timestamp.
 */
return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('mails') || Schema::hasColumn('mails', 'starred_at')) {
            return;
        }

        Schema::table('mails', function (Blueprint $table) {
            $table->timestamp('starred_at')->nullable()->after('read_at');
        });
    }

    public function down(): void
    {
        if (! Schema::hasTable('mails') || ! Schema::hasColumn('mails', 'starred_at')) {
            return;
        }

        Schema::table('mails', function (Blueprint $table) {
            $table->dropColumn('starred_at');
        });
    }
};
