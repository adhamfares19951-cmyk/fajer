<?php

namespace Tests\Feature;

use App\Game\Services\ResourceService;
use App\Models\City;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CityTest extends TestCase
{
    use RefreshDatabase;

    private string $token;

    protected function setUp(): void
    {
        parent::setUp();
        // Whole seconds, so stored timestamps and "now" line up exactly.
        $this->freezeSecond();
        $this->seed(KingdomSeeder::class);

        $this->token = $this->postJson('/api/v1/auth/register', [
            'name' => 'ثائر',
            'email' => 'thaer@example.com',
            'password' => 'secret-pass-1',
            'device_name' => 'pixel-7',
        ])->json('token');
    }

    private function wheat(array $city): array
    {
        return collect($city['resources'])->firstWhere('type', 'wheat');
    }

    public function test_city_endpoint_needs_a_token(): void
    {
        $this->getJson('/api/v1/city')->assertUnauthorized();
    }

    public function test_city_shows_buildings_and_starting_resources(): void
    {
        $city = $this->withToken($this->token)->getJson('/api/v1/city')->assertOk()->json();

        $this->assertSame(5000, $this->wheat($city)['amount']);
        $this->assertEquals(100, $this->wheat($city)['rate_per_hour']);
        $this->assertSame(100000, $this->wheat($city)['capacity']);
        $this->assertSame(['infantry_camp', 'palace', 'farm', 'sawmill'], array_column($city['buildings'], 'type'));
        $this->assertNull($city['buildings'][0]['plot']);
        $this->assertSame(1, $city['buildings'][2]['plot']);
    }

    public function test_resources_grow_with_time_without_any_writes(): void
    {
        $this->travel(3)->hours();

        $city = $this->withToken($this->token)->getJson('/api/v1/city')->json();

        $this->assertSame(5300, $this->wheat($city)['amount']);   // 5000 + 3 h × 100/h
        $this->assertSame(2000, collect($city['resources'])->firstWhere('type', 'stone')['amount']); // no quarry yet
    }

    public function test_settle_writes_the_live_value_and_spending_logs_to_the_ledger(): void
    {
        $city = City::firstOrFail();
        $service = app(ResourceService::class);

        $this->travel(1)->hours();
        $service->change($city, 'wheat', -1000, 'test_spend');

        $this->assertDatabaseHas('city_resources', ['city_id' => $city->id, 'resource' => 'wheat', 'amount' => 4100]);
        $this->assertDatabaseHas('resource_ledger', ['city_id' => $city->id, 'reason' => 'test_spend', 'delta' => -1000]);
    }

    public function test_spending_more_than_you_have_is_refused(): void
    {
        $this->expectException(\DomainException::class);

        app(ResourceService::class)->change(City::firstOrFail(), 'dinar', -5000, 'test_spend');
    }

    public function test_time_endpoint_returns_server_time(): void
    {
        $this->getJson('/api/v1/time')->assertOk()->assertJsonStructure(['server_time', 'unix_ms']);
    }
}
