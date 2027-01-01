<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Night 2 / stage 3: heroes now go to level 100. Every recruited hero keeps the
 * same stats (level_growth was rescaled), so the level is remapped:
 * new = min(100, ceil(1 + (old - 1) * 99 / 49)), xp reset to 0.
 * Never raises a hero above its own Hero Hall cap, never lowers its stats.
 */
return new class extends Migration
{
    private const MARKER = 'night2_rescale_hero_levels_to_100';

    public function up(): void
    {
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

            $caps = [];
            $halls = DB::table('buildings')
                ->where('type', 'hero_hall')
                ->pluck('level', 'city_id');
            foreach ($halls as $cityId => $hallLevel) {
                $caps[(int) $cityId] = $this->capForHall((int) $hallLevel);
            }

            $heroes = DB::table('player_heroes')->where('recruited', true)->get(['id', 'city_id', 'level']);
            foreach ($heroes as $hero) {
                $old = (int) $hero->level;
                $new = (int) min(100, (int) ceil(1 + ($old - 1) * 99 / 49));
                $cap = $caps[(int) $hero->city_id] ?? 1;
                $new = max(1, min($new, $cap));

                DB::table('player_heroes')->where('id', $hero->id)->update([
                    'level' => $new,
                    'xp' => 0,
                ]);
            }
        });
    }

    private function capForHall(int $hallLevel): int
    {
        if ($hallLevel <= 0) {
            return 1;
        }

        $table = [
            1 => 5, 2 => 10, 3 => 15, 4 => 20, 5 => 25, 6 => 30, 7 => 35, 8 => 40, 9 => 45, 10 => 50,
            11 => 53, 12 => 57, 13 => 60, 14 => 63, 15 => 67, 16 => 70, 17 => 73, 18 => 77, 19 => 80, 20 => 83,
            21 => 87, 22 => 90, 23 => 93, 24 => 97, 25 => 100,
        ];

        $cap = 1;
        foreach ($table as $minHall => $levelCap) {
            if ($hallLevel >= $minHall) {
                $cap = $levelCap;
            }
        }

        return $cap;
    }

    public function down(): void
    {
        // One-way data move: the old scale cannot be rebuilt exactly.
    }
};
