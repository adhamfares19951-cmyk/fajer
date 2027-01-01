<?php

namespace Tests\Feature;

use App\Game\Services\ResourceService;
use App\Models\Building;
use App\Models\City;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/**
 * Milestone 2: building and upgrading with timers.
 * A new city has palace 1, barracks 1, farm (plot 1) and sawmill (plot 2); power 70.
 */
class BuildingTest extends TestCase
{
    use RefreshDatabase;

    private string $token;

    protected function setUp(): void
    {
        parent::setUp();
        $this->freezeSecond();
        $this->seed(KingdomSeeder::class);

        $this->token = $this->postJson('/api/v1/auth/register', [
            'name' => 'ثائر',
            'email' => 'thaer@example.com',
            'password' => 'secret-pass-1',
            'device_name' => 'pixel-7',
        ])->json('token');
    }

    private function city(): array
    {
        return $this->withToken($this->token)->getJson('/api/v1/city')->assertOk()->json();
    }

    private function act(string $path, array $body = []): TestResponse
    {
        return $this->withToken($this->token)->postJson("/api/v1/{$path}", $body);
    }

    private function buildingId(string $type): int
    {
        return Building::query()->where('type', $type)->firstOrFail()->id;
    }

    private function amount(array $city, string $resource): int
    {
        return collect($city['resources'])->firstWhere('type', $resource)['amount'];
    }

    public function test_city_shows_next_level_cost_plots_and_catalog(): void
    {
        $city = $this->city();
        $palace = collect($city['buildings'])->firstWhere('type', 'palace');

        $this->assertSame(['level' => 2, 'cost' => ['wheat' => 810, 'wood' => 810, 'stone' => 405, 'dinar' => 0],
            'base_seconds' => 174, 'seconds' => 174, 'power_gain' => 150, 'requires_palace' => null, 'requires_buildings' => []], $palace['next']);
        $this->assertSame(2, collect($city['buildings'])->firstWhere('type', 'farm')['next']['requires_palace']);
        $this->assertCount(9, $city['plots']);
        $this->assertNull($city['plots'][2]['building_id']);
        $this->assertSame('iron_mine', $city['plots'][8]['only_type']);
        $this->assertCount(20, $city['catalog']);
        $this->assertSame(500, $city['gold']);
        $this->assertSame([], $city['actions']);
    }

    public function test_palace_upgrade_pays_up_front_and_finishes_when_the_timer_ends(): void
    {
        $city = $this->act('city/buildings/'.$this->buildingId('palace').'/upgrade')->assertOk()->json();

        $this->assertSame(4190, $this->amount($city, 'wheat'));
        $this->assertSame(1595, $this->amount($city, 'stone'));
        $this->assertCount(1, $city['actions']);
        $this->assertSame(1, $city['palace_level']);

        $this->travel(174)->seconds();
        $city = $this->city();

        $this->assertSame(2, $city['palace_level']);
        $this->assertSame(216, $city['power']);
        $this->assertSame([], $city['actions']);
        $this->assertDatabaseHas('timed_actions', ['type' => 'building_upgrade', 'status' => 'done']);
    }

    /** `cities.palace_level` is a stored copy of the palace building level: it must follow every upgrade. */
    public function test_stored_palace_level_follows_the_palace_building_and_opens_the_next_level(): void
    {
        foreach ([2, 3] as $level) {
            $this->act('city/buildings/'.$this->buildingId('palace').'/upgrade')->assertOk();
            $this->assertDatabaseHas('cities', ['palace_level' => $level - 1]); // not before the timer ends

            $this->travel(1)->hours();
            $city = $this->city();

            $this->assertSame($level, $city['palace_level']);
            $this->assertDatabaseHas('buildings', ['type' => 'palace', 'level' => $level]);
            $this->assertDatabaseHas('cities', ['palace_level' => $level]);
        }

        // The farm was refused at palace 1; the stored level now lets it through.
        $this->act('city/buildings/'.$this->buildingId('farm').'/upgrade')->assertOk();
    }

    public function test_only_one_building_at_a_time(): void
    {
        $this->act('city/buildings/'.$this->buildingId('palace').'/upgrade')->assertOk();

        $this->act('city/buildings/'.$this->buildingId('infantry_camp').'/upgrade')
            ->assertStatus(422)->assertJson(['code' => 'builder_busy']);
        $this->act('city/buildings/'.$this->buildingId('palace').'/upgrade')
            ->assertStatus(422)->assertJson(['code' => 'already_upgrading']);
    }

    public function test_buildings_cannot_pass_the_palace_level(): void
    {
        $this->act('city/buildings/'.$this->buildingId('farm').'/upgrade')
            ->assertStatus(422)->assertJson(['code' => 'palace_too_low']);
    }

    public function test_not_enough_resources_takes_nothing(): void
    {
        app(ResourceService::class)->change(City::firstOrFail(), 'wheat', -4500, 'test_spend');

        $this->act('city/buildings/'.$this->buildingId('palace').'/upgrade')
            ->assertStatus(422)->assertJson(['code' => 'not_enough_resources']);

        $city = $this->city();
        $this->assertSame(5000, $this->amount($city, 'wood'));
        $this->assertSame([], $city['actions']);
    }

    public function test_build_a_farm_on_a_free_plot_and_finish_it_for_free(): void
    {
        $city = $this->act('city/buildings', ['type' => 'farm', 'plot' => 3])->assertOk()->json();
        $action = $city['actions'][0];

        $this->assertSame(0, collect($city['buildings'])->firstWhere('plot', 3)['level']);

        $city = $this->act("city/actions/{$action['id']}/speedup", ['mode' => 'free'])->assertOk()->json();

        $this->assertSame(1, collect($city['buildings'])->firstWhere('plot', 3)['level']);
        $this->assertEquals(200, collect($city['resources'])->firstWhere('type', 'wheat')['rate_per_hour']);
        $this->assertSame(500, $city['gold']);
    }

    public function test_place_rules(): void
    {
        $this->act('city/buildings', ['type' => 'farm', 'plot' => 1])->assertStatus(422)->assertJson(['code' => 'plot_taken']);
        $this->act('city/buildings', ['type' => 'farm', 'plot' => 5])->assertStatus(422)->assertJson(['code' => 'plot_locked']);
        $this->act('city/buildings', ['type' => 'farm'])->assertStatus(422)->assertJson(['code' => 'plot_required']);
        $this->act('city/buildings', ['type' => 'market'])->assertStatus(422)->assertJson(['code' => 'locked']);
        $this->act('city/buildings', ['type' => 'infantry_camp'])->assertStatus(422)->assertJson(['code' => 'already_built']);
        $this->act('city/buildings', ['type' => 'castle'])->assertStatus(422);
    }

    public function test_new_production_starts_when_the_timer_ends_not_when_someone_looks(): void
    {
        $this->act('city/buildings', ['type' => 'farm', 'plot' => 3])->assertOk();

        $this->travel(30 + 3600)->seconds();

        // 5000 − 50 paid, +100/h × (30 s + 1 h) from farm 1, +100/h × 1 h from the new farm.
        $this->assertSame(5150, $this->amount($this->city(), 'wheat'));
    }

    public function test_gold_buys_time_only(): void
    {
        config(['game.buildings.free_finish_seconds' => 0]);
        $action = $this->act('city/buildings/'.$this->buildingId('palace').'/upgrade')->json('actions.0');

        $this->act("city/actions/{$action['id']}/speedup", ['mode' => 'free'])
            ->assertStatus(422)->assertJson(['code' => 'not_free_yet']);

        $city = $this->act("city/actions/{$action['id']}/speedup", ['mode' => 'gold'])->assertOk()->json();

        $this->assertSame(497, $city['gold']); // 174 s left → 3 started minutes × 1 gold
        $this->assertSame(2, $city['palace_level']);
    }

    public function test_offline_timers_finish_from_the_scheduled_command(): void
    {
        $this->act('city/buildings/'.$this->buildingId('palace').'/upgrade')->assertOk();
        $this->travel(10)->minutes();

        $this->artisan('game:finish-actions')->assertSuccessful();

        $this->assertDatabaseHas('buildings', ['type' => 'palace', 'level' => 2]);
        $this->assertDatabaseHas('cities', ['palace_level' => 2]);
    }

    public function test_cannot_touch_another_players_building(): void
    {
        $other = $this->postJson('/api/v1/auth/register', [
            'name' => 'غريب',
            'email' => 'other@example.com',
            'password' => 'secret-pass-1',
            'device_name' => 'pixel-8',
        ])->json('token');

        $this->withToken($other)
            ->postJson('/api/v1/city/buildings/'.$this->buildingId('palace').'/upgrade')
            ->assertNotFound();
    }
}
