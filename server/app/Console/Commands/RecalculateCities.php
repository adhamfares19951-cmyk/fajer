<?php

namespace App\Console\Commands;

use App\Game\Services\ResourceService;
use App\Models\City;
use Illuminate\Console\Command;

/**
 * Re-settles existing production at each city's stored (old) rate up to now, then
 * recomputes stored `city_resources` capacities and rates (e.g. after Batch 22a
 * warehouse capacity and T4/T5 wheat upkeep changes). Safe and idempotent to re-run.
 */
class RecalculateCities extends Command
{
    protected $signature = 'game:recalculate-cities {--chunk=100 : Number of cities to process per batch}';

    protected $description = 'Settle prior production and recalculate resource capacities and rates for all existing cities';

    public function handle(ResourceService $resources): int
    {
        $chunk = max(1, (int) $this->option('chunk'));
        $now = now();
        $count = 0;

        City::query()
            ->orderBy('id')
            ->chunkById($chunk, function ($cities) use ($resources, $now, &$count): void {
                foreach ($cities as $city) {
                    $resources->recalculate($city, $now);
                    $count++;
                }
            });

        $this->info("Recalculated resources and capacities for {$count} cities.");

        return self::SUCCESS;
    }
}
