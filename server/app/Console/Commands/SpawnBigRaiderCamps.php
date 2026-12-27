<?php

namespace App\Console\Commands;

use App\Game\Services\BigRaiderCampService;
use Illuminate\Console\Command;

/** Periodic spawner & pruner for Big Raider Camps across all kingdoms (Batch 20b). */
class SpawnBigRaiderCamps extends Command
{
    protected $signature = 'game:spawn-big-raider-camps';

    protected $description = 'Prune expired Big Raider Camps and spawn new ones up to each kingdom target';

    public function handle(BigRaiderCampService $camps): int
    {
        $res = $camps->syncAllKingdoms();
        $this->info("Kingdoms: {$res['kingdoms']}, spawned: {$res['spawned']}, expired: {$res['expired']}.");

        return self::SUCCESS;
    }
}
