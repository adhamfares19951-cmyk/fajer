<?php

use App\Game\Config\GameConfig;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        $now = now();
        $defaultCap = GameConfig::capacity(0);

        $cityIds = DB::table('cities')
            ->whereNotExists(function ($q) {
                $q->select(DB::raw(1))
                    ->from('city_resources')
                    ->whereColumn('city_resources.city_id', 'cities.id')
                    ->where('city_resources.resource', 'iron');
            })
            ->pluck('id');

        foreach ($cityIds as $cityId) {
            $existingCap = DB::table('city_resources')
                ->where('city_id', $cityId)
                ->where('resource', 'wheat')
                ->value('capacity');

            DB::table('city_resources')->insertOrIgnore([
                'city_id' => $cityId,
                'resource' => 'iron',
                'amount' => 0,
                'rate_per_hour' => 0,
                'capacity' => $existingCap !== null ? (int) $existingCap : $defaultCap,
                'settled_at' => $now,
                'created_at' => $now,
                'updated_at' => $now,
            ]);
        }
    }

    public function down(): void
    {
        // Non-destructive: do not delete player iron rows on rollback.
    }
};
