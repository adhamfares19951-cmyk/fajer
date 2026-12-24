<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('tutorial_states', function (Blueprint $table) {
            $table->unsignedSmallInteger('free_speedups_remaining')->default(5)->after('claimed_steps');
            $table->timestamp('free_speedups_expires_at')->nullable()->after('free_speedups_remaining');
            $table->json('starter_claimed')->nullable()->after('free_speedups_expires_at');
        });

        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->boolean('first_pull_done')->default(false)->after('advanced_pity');
        });

        // Cities that already pulled or own a hero are past their first pull.
        DB::table('hero_recruit_states')
            ->where(fn ($q) => $q
                ->whereNotNull('free_basic_at')
                ->orWhereNotNull('free_advanced_at')
                ->orWhereIn('city_id', DB::table('player_heroes')->where('recruited', true)->select('city_id')))
            ->update(['first_pull_done' => true]);

        // Existing cities keep the same 7 days counted from their own founding.
        DB::table('tutorial_states')
            ->join('cities', 'cities.id', '=', 'tutorial_states.city_id')
            ->select('tutorial_states.id', 'cities.created_at')
            ->orderBy('tutorial_states.id')
            ->each(fn ($row) => DB::table('tutorial_states')->where('id', $row->id)->update([
                'free_speedups_expires_at' => Carbon::parse($row->created_at ?? now())->addDays(7),
            ]));
    }

    public function down(): void
    {
        Schema::table('tutorial_states', function (Blueprint $table) {
            $table->dropColumn(['free_speedups_remaining', 'free_speedups_expires_at', 'starter_claimed']);
        });

        Schema::table('hero_recruit_states', function (Blueprint $table) {
            $table->dropColumn('first_pull_done');
        });
    }
};
