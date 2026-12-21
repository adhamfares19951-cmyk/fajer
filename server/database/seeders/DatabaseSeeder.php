<?php

namespace Database\Seeders;

use App\Game\Services\CityFoundingService;
use App\Models\User;
use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        $this->call(KingdomSeeder::class);

        // Demo player for trying the app: test@example.com / password
        if (! User::where('email', 'test@example.com')->exists()) {
            $user = User::factory()->create([
                'name' => 'ثائر',
                'email' => 'test@example.com',
            ]);

            app(CityFoundingService::class)->found($user, 'مدينة ثائر');
        }
    }
}
