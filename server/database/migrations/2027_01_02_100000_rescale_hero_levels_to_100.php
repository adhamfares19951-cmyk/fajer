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

            // No hall cap here on purpose: a hero keeps its level even when its hall was
            // demolished or lowered. It simply cannot rise again until the hall catches up.
            $heroes = DB::table('player_heroes')->where('recruited', true)->get(['id', 'level']);
            foreach ($heroes as $hero) {
                $old = (int) $hero->level;
                $new = (int) min(100, (int) ceil(1 + ($old - 1) * 99 / 49));

                DB::table('player_heroes')->where('id', $hero->id)->update([
                    'level' => max(1, $new),
                    'xp' => 0,
                ]);
            }
        });
    }


    public function down(): void
    {
        // One-way data move: the old scale cannot be rebuilt exactly.
    }
};
