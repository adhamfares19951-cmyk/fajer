<?php

namespace Tests\Feature;

use App\Models\Kingdom;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class DatabaseSeederTest extends TestCase
{
    use RefreshDatabase;

    public function test_production_gets_the_kingdom_and_no_demo_player(): void
    {
        $this->app['env'] = 'production';

        $this->app->make(DatabaseSeeder::class)->setContainer($this->app)->run();

        $this->assertSame(1, Kingdom::query()->count());
        $this->assertSame(0, User::query()->count());
    }

    public function test_development_still_gets_the_demo_player(): void
    {
        $this->seed(DatabaseSeeder::class);

        $this->assertDatabaseHas('users', ['email' => 'test@example.com']);
    }
}
