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
                $table->unsignedBigInteger('attack_wins')->default(0);
                $table->unsignedBigInteger('attack_losses')->default(0);
                $table->unsignedBigInteger('defense_wins')->default(0);
                $table->unsignedBigInteger('defense_losses')->default(0);
                $table->unsignedBigInteger('pve_wins')->default(0);
                $table->unsignedBigInteger('pve_losses')->default(0);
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

        // The same six numbers CityRecordService counted from the reports, frozen once.
        $empty = [
            'attack_wins' => 0, 'attack_losses' => 0,
            'defense_wins' => 0, 'defense_losses' => 0,
            'pve_wins' => 0, 'pve_losses' => 0,
        ];
        $rows = [];
        foreach (DB::table('battle_reports')->select('attacker_city_id', 'defender_city_id', 'mode', 'winner')->get() as $report) {
            $attacker = (int) $report->attacker_city_id;
            $defender = $report->defender_city_id === null ? null : (int) $report->defender_city_id;
            $mode = (string) $report->mode;
            $winner = (string) $report->winner;

            $rows[$attacker] ??= $empty;
            if ($mode === 'pve') {
                $rows[$attacker][$winner === 'attacker' ? 'pve_wins' : 'pve_losses']++;
            } else {
                $rows[$attacker][$winner === 'attacker' ? 'attack_wins' : 'attack_losses']++;
            }

            if ($defender !== null) {
                $rows[$defender] ??= $empty;
                if ($mode === 'pve') {
                    $rows[$defender][$winner === 'defender' ? 'pve_wins' : 'pve_losses']++;
                } else {
                    $rows[$defender][$winner === 'defender' ? 'defense_wins' : 'defense_losses']++;
                }
            }
        }

        $now = now();
        foreach (array_chunk($rows, 500, true) as $chunk) {
            DB::table('city_battle_records')->insertOrIgnore(array_map(
                fn (int $cityId, array $counts) => [
                    'city_id' => $cityId,
                ] + $counts + ['created_at' => $now, 'updated_at' => $now],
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
