<?php

namespace Database\Seeders;

use App\Game\Config\GameConfig;
use App\Models\Kingdom;
use Illuminate\Database\Seeder;

class KingdomSeeder extends Seeder
{
    public function run(): void
    {
        Kingdom::firstOrCreate(
            ['slug' => 'cordoba-1'],
            [
                'name' => 'قرطبة',
                'map_size' => (int) GameConfig::map()['size'],
                'timezone' => GameConfig::map()['timezone'],
                'open_for_signup' => true,
                'opened_at' => now(),
            ],
        );
    }
}
