<?php

namespace App\Console\Commands;

use App\Game\Services\AllianceService;
use App\Game\Services\CityPowerService;
use App\Models\Alliance;
use App\Models\City;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/**
 * Recomputes the stored power of every city and alliance after the power numbers change
 * (config/game/power.php). Touches nothing else. Safe and idempotent to re-run.
 */
class RecalculatePower extends Command
{
    protected $signature = 'game:recalc-power
        {--chunk=100 : Number of cities to process per batch}
        {--dry-run : Only count what would change}';

    protected $description = 'Recalculate the stored displayed power of all cities and alliances';

    public function handle(CityPowerService $power, AllianceService $alliances): int
    {
        $chunk = max(1, (int) $this->option('chunk'));
        $dryRun = (bool) $this->option('dry-run');
        $seen = 0;
        $changed = 0;

        City::query()->select('id')->chunkById($chunk, function ($cities) use ($power, $dryRun, &$seen, &$changed): void {
            foreach ($cities as $row) {
                $changed += DB::transaction(function () use ($row, $power, $dryRun): int {
                    $city = City::query()->lockForUpdate()->find($row->id);
                    if ($city === null || $power->totalPower($city) === (int) $city->power) {
                        return 0;
                    }
                    if (! $dryRun) {
                        $power->sync($city);
                    }

                    return 1;
                });
                $seen++;
            }
        });

        if ($dryRun) {
            $this->info("{$changed} of {$seen} cities would change. Nothing was saved.");

            return self::SUCCESS;
        }

        Alliance::query()->chunkById($chunk, function ($rows) use ($alliances): void {
            foreach ($rows as $alliance) {
                $alliances->syncAlliancePower($alliance);
            }
        });

        $this->info("Recalculated power: {$changed} of {$seen} cities changed. Alliances updated.");

        return self::SUCCESS;
    }
}
