<?php

namespace Tests\Feature;

use App\Models\City;
use App\Models\CityResource;
use App\Models\GoldLedger;
use App\Models\User;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class TestCityCommandTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->freezeSecond();
        $this->seed(KingdomSeeder::class);
    }

    private function registerCity(string $email): array
    {
        $res = $this->postJson('/api/v1/auth/register', [
            'email' => $email,
            'password' => 'password123',
            'name' => 'TestEmir',
            'device_name' => 'pixel-7',
        ])->assertCreated();

        $city = City::query()->findOrFail((int) $res->json('city.id'));
        $user = User::query()->findOrFail($city->user_id);

        return [$city, $user];
    }

    public function test_refuses_outside_local_environment(): void
    {
        [$city, $user] = $this->registerCity('tc_blocked@andalus.test');
        $goldBefore = (int) $user->wallet->fresh()->gold;

        // Default PHPUnit env is 'testing', NOT 'local'.
        $this->artisan('game:test-city', ['email' => $user->email, 'palace' => 15])
            ->assertExitCode(1);

        $this->assertSame(1, (int) $city->fresh()->palace_level);
        $this->assertSame($goldBefore, (int) $user->wallet->fresh()->gold);

        // Also refuses in production.
        $prev = $this->app['env'];
        $this->app['env'] = 'production';
        try {
            $this->artisan('game:test-city', ['email' => $user->email, 'palace' => 15])
                ->assertExitCode(1);
        } finally {
            $this->app['env'] = $prev;
        }

        $this->assertSame(1, (int) $city->fresh()->palace_level);
    }

    public function test_upgrades_city_resources_and_gold_via_gold_service_in_local_env(): void
    {
        [$city, $user] = $this->registerCity('tc_local@andalus.test');
        $goldBefore = (int) $user->wallet->fresh()->gold;

        $prev = $this->app['env'];
        $this->app['env'] = 'local';
        try {
            $this->artisan('game:test-city', ['email' => $user->email, 'palace' => 16])
                ->assertExitCode(0);
        } finally {
            $this->app['env'] = $prev;
        }

        $city = $city->fresh();
        $this->assertSame(16, (int) $city->palace_level);
        $this->assertTrue($city->buildings()->where('type', 'iron_mine')->where('plot', 9)->where('level', 16)->exists());
        $this->assertTrue($city->buildings()->where('type', 'forge')->where('level', 16)->exists());

        $iron = CityResource::where('city_id', $city->id)->where('resource', 'iron')->firstOrFail();
        $this->assertGreaterThan(0, (int) $iron->capacity);
        $this->assertEqualsWithDelta((float) $iron->capacity, (float) $iron->amount, 1.0);

        $this->assertSame($goldBefore + 50_000, (int) $user->wallet->fresh()->gold);
        $this->assertTrue(GoldLedger::where('user_id', $user->id)->where('reason', 'test_city_grant')->exists());
        $this->artisan('game:audit-gold', ['--user' => $user->id])->assertExitCode(0);
    }

    public function test_rejects_invalid_palace_or_missing_email_in_local_env(): void
    {
        [, $user] = $this->registerCity('tc_invalid@andalus.test');
        $prev = $this->app['env'];
        $this->app['env'] = 'local';
        try {
            $this->artisan('game:test-city', ['email' => $user->email, 'palace' => 99])
                ->assertExitCode(1);
            $this->artisan('game:test-city', ['email' => 'missing@andalus.test', 'palace' => 10])
                ->assertExitCode(1);
        } finally {
            $this->app['env'] = $prev;
        }
    }
}
