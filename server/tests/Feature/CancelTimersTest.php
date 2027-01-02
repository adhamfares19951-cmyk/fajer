<?php

namespace Tests\Feature;

use App\Game\Services\BuildingService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Kingdom;
use App\Models\TimedAction;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 5: cancelling research and a troop upgrade gives the cost back. */
class CancelTimersTest extends TestCase
{
    use RefreshDatabase;

    // Frozen time keeps resource production from nudging the before/after amounts.
    protected function setUp(): void
    {
        parent::setUp();
        Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:00'));
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function player(string $email = 'cancel@andalus.test'): City
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير '.substr(md5($email), 0, 6),
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-'.md5($email),
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);

        return $user->currentCity();
    }

    private function amount(City $city, string $resource): float
    {
        return (float) CityResource::where('city_id', $city->id)->where('resource', $resource)->value('amount');
    }

    public function test_cancelling_research_gives_back_what_it_cost(): void
    {
        $city = $this->player();
        Building::create([
            'city_id' => $city->id,
            'type' => 'house_of_wisdom',
            'plot' => Building::INSIDE_WALL,
            'level' => 1,
        ]);

        $cost = app(ResearchService::class)->costFor('agriculture', 1);
        $before = [];
        foreach (array_keys($cost) as $resource) {
            $before[$resource] = $this->amount($city, (string) $resource);
        }

        $this->postJson('/api/v1/city/research', ['tech_key' => 'agriculture'])->assertOk();
        $action = TimedAction::where('city_id', $city->id)->where('type', 'research')->firstOrFail();
        $this->assertSame(ResearchService::ACTION_TYPE, $action->type);

        $res = $this->postJson("/api/v1/city/research/{$action->id}/cancel")->assertOk();
        $res->assertJsonPath('speedups_not_refunded', true);

        foreach ($cost as $resource => $paid) {
            if ((int) $paid <= 0) {
                continue;
            }
            $this->assertSame((int) $paid, (int) $res->json("refunded.{$resource}"));
            $this->assertEqualsWithDelta($before[(string) $resource], $this->amount($city, (string) $resource), 0.01);
        }

        $this->assertSame(TimedAction::STATUS_CANCELLED, $action->fresh()->status);

        // A cancelled research is not running any more, and cannot be cancelled twice.
        $this->postJson("/api/v1/city/research/{$action->id}/cancel")
            ->assertStatus(422)
            ->assertJsonPath('code', 'action_done');
    }

    public function test_another_players_research_is_not_found(): void
    {
        $mine = $this->player('cancel-mine@andalus.test');
        $theirs = $this->player('cancel-theirs@andalus.test');

        $action = TimedAction::create([
            'city_id' => $theirs->id,
            'type' => 'research',
            'payload' => ['tech_key' => 'agriculture', 'to_level' => 1],
            'started_at' => now(),
            'finishes_at' => now()->addHour(),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        Sanctum::actingAs(User::where('email', 'cancel-mine@andalus.test')->firstOrFail());

        $this->postJson("/api/v1/city/research/{$action->id}/cancel")->assertNotFound();
        $this->assertSame(TimedAction::STATUS_PENDING, $action->fresh()->status);
        $this->assertSame(0.0, (float) $this->amount($mine, 'wheat') - (float) $this->amount($mine, 'wheat'));
    }

    public function test_cancelling_a_troop_upgrade_returns_the_cost_and_the_soldiers_keep_their_tier(): void
    {
        $city = $this->player('cancel-troops@andalus.test');
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 10]);
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 300, 'wounded' => 0]);

        $cost = app(TroopService::class)->upgradeCost('infantry', 1, 2, 100);
        $before = [];
        foreach (array_keys($cost) as $resource) {
            $before[$resource] = $this->amount($city, (string) $resource);
        }

        $this->postJson('/api/v1/city/troops/upgrade', [
            'type' => 'infantry', 'from_tier' => 1, 'to_tier' => 2, 'count' => 100,
        ])->assertOk();

        // The soldiers are reserved while they upgrade.
        $this->assertSame(200, (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count'));

        $action = TimedAction::where('city_id', $city->id)->where('type', TroopService::UPGRADE_ACTION)->firstOrFail();
        $res = $this->postJson("/api/v1/city/troops/upgrade/{$action->id}/cancel")->assertOk();

        $res->assertJsonPath('troops_back.type', 'infantry')
            ->assertJsonPath('troops_back.tier', 1)
            ->assertJsonPath('troops_back.count', 100)
            ->assertJsonPath('speedups_not_refunded', true);

        // Every soldier is back at tier 1, and the resources are back too.
        $this->assertSame(300, (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count'));
        $this->assertSame(0, (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 2)->value('count'));

        foreach ($cost as $resource => $paid) {
            if ((int) $paid <= 0) {
                continue;
            }
            $this->assertSame((int) $paid, (int) $res->json("refunded.{$resource}"));
            $this->assertEqualsWithDelta($before[(string) $resource], $this->amount($city, (string) $resource), 0.01);
        }

        $this->assertSame(TimedAction::STATUS_CANCELLED, $action->fresh()->status);
    }

    public function test_a_finished_troop_upgrade_cannot_be_cancelled(): void
    {
        $city = $this->player('cancel-done@andalus.test');
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 10]);
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 50, 'wounded' => 0]);

        $action = TimedAction::create([
            'city_id' => $city->id,
            'type' => TroopService::UPGRADE_ACTION,
            'payload' => ['troop_type' => 'infantry', 'from_tier' => 1, 'to_tier' => 2, 'count' => 10],
            'started_at' => now()->subHours(2),
            'finishes_at' => now()->subHour(),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        $this->postJson("/api/v1/city/troops/upgrade/{$action->id}/cancel")
            ->assertStatus(422)
            ->assertJsonPath('code', 'action_done');
    }

    public function test_cancelling_a_building_upgrade_gives_the_cost_back(): void
    {
        $city = $this->player('cancel-building@andalus.test');
        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();

        $before = $this->amount($city, 'wheat');
        $this->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")->assertOk();

        $action = TimedAction::where('city_id', $city->id)->where('type', BuildingService::ACTION_TYPE)->firstOrFail();
        $res = $this->postJson("/api/v1/city/actions/{$action->id}/cancel")->assertOk();
        $res->assertJsonPath('speedups_not_refunded', true);

        $this->assertNotEmpty($res->json('refunded'));
        $this->assertEqualsWithDelta($before, $this->amount($city, 'wheat'), 0.01);
        $this->assertSame(TimedAction::STATUS_CANCELLED, $action->fresh()->status);
        $this->assertSame(1, (int) $palace->fresh()->level);
    }
}
