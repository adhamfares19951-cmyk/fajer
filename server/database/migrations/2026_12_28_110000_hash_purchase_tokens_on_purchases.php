<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('purchases', function (Blueprint $table) {
            $table->string('purchase_token_hash', 64)->nullable()->after('purchase_token');
        });

        DB::table('purchases')
            ->select(['id', 'purchase_token'])
            ->orderBy('id')
            ->chunkById(500, function ($rows): void {
                foreach ($rows as $row) {
                    DB::table('purchases')
                        ->where('id', $row->id)
                        ->update([
                            'purchase_token_hash' => hash('sha256', (string) $row->purchase_token),
                        ]);
                }
            });

        Schema::table('purchases', function (Blueprint $table) {
            $table->dropUnique(['purchase_token']);
            $table->text('purchase_token')->change();
            $table->string('purchase_token_hash', 64)->nullable(false)->unique()->change();
        });
    }

    public function down(): void
    {
        Schema::table('purchases', function (Blueprint $table) {
            $table->dropUnique(['purchase_token_hash']);
            $table->dropColumn('purchase_token_hash');
            $table->string('purchase_token', 191)->unique()->change();
        });
    }
};
