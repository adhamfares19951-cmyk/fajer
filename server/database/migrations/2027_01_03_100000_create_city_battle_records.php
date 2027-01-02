<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Night 3 / stage 1: the battle log on the emir page must not shrink when old reports are pruned,
 * so each city keeps a permanent counter next to the reports. Filled once from the reports that
 * exist today, then kept up to date in the same transaction that saves a new report.
 */
return new class extends Migration
{
    private const MARKER = 'night3_city_battle_records_backfill';

    public function up(): void
    {
        if (! Schema::hasTable('city_battle_records')) {
            Schema::create('city_battle_records', function (Blueprint $table) {
                $table->id();
                $table->foreignId('city_id')->unique()->constrained('cities')->cascadeOnDelete();
                $table->unsignedBigInteger('reports')->default(0);
                $table->unsignedBigInteger('wins')->default(0);
                $table->unsignedBigInteger('losses')->default(0);
                $table->timestamps();
            });
        }

        if (! Schema::hasTable('data_migrations')) {
            return;
        }

        $first = DB::table('data_migrations')->insertOrIgnore([
            'key' => self::MARKER,
            'applied_at' => now(),
        ]);

        if ($first === 0) {
            return;
        }

        // Count every report for both sides, once.
        $rows = [];
        foreach (DB::table('battle_reports')->select('attacker_city_id', 'defender_city_id', 'winner')->get() as $report) {
            $attacker = (int) $report->attacker_city_id;
            $defender = $report->defender_city_id === null ? null : (int) $report->defender_city_id;
            $winner = (string) $report->winner;

            $rows[$attacker] ??= ['reports' => 0, 'wins' => 0, 'losses' => 0];
            $rows[$attacker]['reports']++;
            $rows[$attacker][$winner === 'attacker' ? 'wins' : 'losses']++;

            if ($defender !== null) {
                $rows[$defender] ??= ['reports' => 0, 'wins' => 0, 'losses' => 0];
                $rows[$defender]['reports']++;
                $rows[$defender][$winner === 'defender' ? 'wins' : 'losses']++;
            }
        }

        $now = now();
        foreach (array_chunk($rows, 500, true) as $chunk) {
            DB::table('city_battle_records')->insertOrIgnore(array_map(
                fn (int $cityId, array $counts) => [
                    'city_id' => $cityId,
                    'reports' => $counts['reports'],
                    'wins' => $counts['wins'],
                    'losses' => $counts['losses'],
                    'created_at' => $now,
                    'updated_at' => $now,
                ],
                array_keys($chunk),
                array_values($chunk),
            ));
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('city_battle_records');
    }
};
