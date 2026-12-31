<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Batch 23 (Four Parallel Camps): migrate every existing city's single `barracks` (level L)
 * into four separate camps (`infantry_camp`, `archery_camp`, `cavalry_camp`, `siege_workshop`)
 * all at level L, with zero troop loss, zero running timer loss, and zero city power jump
 * (base_power weights 3+3+2+2 = 10 == legacy barracks 10).
 */
return new class extends Migration
{
    private const MARKER = 'batch23_split_barracks_into_four_camps';

    private const NEW_CAMPS = ['archery_camp', 'cavalry_camp', 'siege_workshop'];

    public function up(): void
    {
        // Kept outside the transaction: MySQL commits implicitly on CREATE TABLE.
        if (! Schema::hasTable('data_migrations')) {
            Schema::create('data_migrations', function (Blueprint $table) {
                $table->string('key', 100)->primary();
                $table->timestamp('applied_at');
            });
        }

        DB::transaction(function () {
            $first = DB::table('data_migrations')->insertOrIgnore([
                'key' => self::MARKER,
                'applied_at' => now(),
            ]);
            if ($first === 0) {
                return;
            }

            $now = now();

            $barracksRows = DB::table('buildings')
                ->where('type', 'barracks')
                ->orderBy('id')
                ->get();

            foreach ($barracksRows as $row) {
                $cityId = (int) $row->city_id;
                $buildingId = (int) $row->id;
                $level = (int) $row->level;

                // Settle any already-due pending upgrade on this barracks before cloning level L.
                $pendingTimers = DB::table('timed_actions')
                    ->where('city_id', $cityId)
                    ->where('type', 'building_upgrade')
                    ->where('status', 'pending')
                    ->orderBy('id')
                    ->get();

                foreach ($pendingTimers as $timer) {
                    $payload = json_decode($timer->payload ?? '{}', true) ?: [];
                    $isThisBarracks = ((int) ($payload['building_id'] ?? 0) === $buildingId)
                        || (($payload['building_type'] ?? null) === 'barracks');
                    if (! $isThisBarracks) {
                        continue;
                    }

                    $payload['building_type'] = 'infantry_camp';
                    if ($timer->finishes_at !== null && $timer->finishes_at <= $now) {
                        $level = max($level, (int) ($payload['to_level'] ?? $level));
                        DB::table('timed_actions')
                            ->where('id', $timer->id)
                            ->update([
                                'status' => 'done',
                                'payload' => json_encode($payload, JSON_THROW_ON_ERROR),
                                'updated_at' => $now,
                            ]);
                    } else {
                        DB::table('timed_actions')
                            ->where('id', $timer->id)
                            ->update([
                                'payload' => json_encode($payload, JSON_THROW_ON_ERROR),
                                'updated_at' => $now,
                            ]);
                    }
                }

                // Rename barracks -> infantry_camp in place so its id and any running timer stay valid.
                $existingInfantry = DB::table('buildings')
                    ->where('city_id', $cityId)
                    ->where('type', 'infantry_camp')
                    ->first();

                if ($existingInfantry !== null) {
                    DB::table('buildings')
                        ->where('id', $existingInfantry->id)
                        ->update([
                            'level' => max((int) $existingInfantry->level, $level),
                            'updated_at' => $now,
                        ]);
                    DB::table('buildings')->where('id', $buildingId)->delete();
                } else {
                    DB::table('buildings')
                        ->where('id', $buildingId)
                        ->update([
                            'type' => 'infantry_camp',
                            'level' => $level,
                            'updated_at' => $now,
                        ]);
                }

                // Grant the other three camps at the exact same level L (zero tier loss for existing players).
                foreach (self::NEW_CAMPS as $campType) {
                    $exists = DB::table('buildings')
                        ->where('city_id', $cityId)
                        ->where('type', $campType)
                        ->exists();
                    if (! $exists) {
                        DB::table('buildings')->insert([
                            'city_id' => $cityId,
                            'type' => $campType,
                            'plot' => 0,
                            'level' => $level,
                            'created_at' => $now,
                            'updated_at' => $now,
                        ]);
                    }
                }
            }
        });
    }

    public function down(): void
    {
        // Irreversible once players upgrade individual camps independently.
    }
};
