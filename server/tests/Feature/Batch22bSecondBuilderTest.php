<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Services\AllianceService;
use App\Game\Services\BuildingService;
use App\Game\Services\TutorialService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\TimedAction;
use App\Models\User;
use App\Models\UserWallet;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class Batch22bSecondBuilderTest extends TestCase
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
            'name' => 'Emir'.substr(md5($email), 0, 5),
            'device_name' => 'pixel-7',
        ])->assertCreated();

        $token = (string) $res->json('token');
        $city = City::query()->findOrFail((int) $res->json('city.id'));

        return [$token, $city];
    }

    private function prepareResources(City $city, int $amount = 20_000_000): void
    {
        CityResource::where('city_id', $city->id)->update([
            'amount' => $amount,
            'capacity' => $amount,
            'rate_per_hour' => 0,
        ]);
        UserWallet::where('user_id', $city->user_id)->update(['gold' => 50_000]);
    }

    public function test_builder_queues_unlock_permanently_at_palace_10(): void
    {
        [$token, $city] = $this->registerCity('b22b_unlock@andalus.test');
        $this->prepareResources($city);

        $cityRes = $this->withToken($token)->getJson('/api/v1/city')->assertOk()->json();
        $this->assertSame(1, $cityRes['rules']['builder_queues']);
        $this->assertSame(10, $cityRes['rules']['second_builder_palace_level']);

        // At Palace 9: still only 1 builder.
        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();
        $palace->update(['level' => 9]);
        $city->update(['palace_level' => 9]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'wall', 'plot' => 0], ['level' => 9]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 9]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0], ['level' => 9]);

        // Start upgrading Palace 9 -> 10: while running, player STILL has only 1 builder.
        $this->withToken($token)
            ->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")
            ->assertOk();

        $midUpgrade = $this->withToken($token)->getJson('/api/v1/city')->assertOk()->json();
        $this->assertSame(1, $midUpgrade['rules']['builder_queues']);

        $farm = Building::where('city_id', $city->id)->where('type', 'farm')->firstOrFail();
        $this->withToken($token)
            ->postJson("/api/v1/city/buildings/{$farm->id}/upgrade")
            ->assertStatus(422)
            ->assertJson(['code' => 'builder_busy']);

        // Complete Palace 10 timer -> 2nd builder unlocks immediately & permanently!
        $action = TimedAction::where('city_id', $city->id)->where('type', BuildingService::ACTION_TYPE)->firstOrFail();
        $this->travelTo($action->finishes_at->copy()->addSecond());
        $afterTen = $this->withToken($token)->getJson('/api/v1/city')->assertOk()->json();
        $this->assertSame(10, $afterTen['palace_level']);
        $this->assertSame(2, $afterTen['rules']['builder_queues']);
        $this->assertSame(2, GameConfig::builderQueues(10));
    }

    public function test_existing_city_at_palace_10_gets_two_builders_immediately_and_blocks_same_building_or_third(): void
    {
        [$token, $city] = $this->registerCity('b22b_two@andalus.test');
        $this->prepareResources($city);
        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();
        $palace->update(['level' => 10]);
        $city->update(['palace_level' => 10]);
        $farm = Building::where('city_id', $city->id)->where('type', 'farm')->firstOrFail();
        $sawmill = Building::where('city_id', $city->id)->where('type', 'sawmill')->firstOrFail();
        $barracks = Building::where('city_id', $city->id)->where('type', 'infantry_camp')->firstOrFail();

        // Start 1st upgrade (farm)
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$farm->id}/upgrade")->assertOk();

        // Two builders CANNOT work on the same building.
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$farm->id}/upgrade")
            ->assertStatus(422)
            ->assertJson(['code' => 'already_upgrading']);

        // Start 2nd upgrade (sawmill) — allowed!
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$sawmill->id}/upgrade")->assertOk();

        // 3rd simultaneous upgrade (barracks) — blocked!
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$barracks->id}/upgrade")
            ->assertStatus(422)
            ->assertJson(['code' => 'builder_busy']);

        $this->assertSame(
            2,
            TimedAction::where('city_id', $city->id)
                ->where('type', BuildingService::ACTION_TYPE)
                ->where('status', TimedAction::STATUS_PENDING)
                ->count(),
        );
    }

    public function test_concurrent_locked_upgrades_never_exceed_builder_count(): void
    {
        [, $city] = $this->registerCity('b22b_lock@andalus.test');
        $this->prepareResources($city);
        Building::where('city_id', $city->id)->where('type', 'palace')->update(['level' => 10]);
        $city->update(['palace_level' => 10]);
        $farm = Building::where('city_id', $city->id)->where('type', 'farm')->firstOrFail();
        $sawmill = Building::where('city_id', $city->id)->where('type', 'sawmill')->firstOrFail();
        $barracks = Building::where('city_id', $city->id)->where('type', 'infantry_camp')->firstOrFail();

        $service = app(BuildingService::class);
        DB::transaction(function () use ($service, $city, $farm, $sawmill, $barracks) {
            $service->upgrade($city, $farm);
            $service->upgrade($city, $sawmill);
            try {
                $service->upgrade($city, $barracks);
                $this->fail('Third upgrade must fail under lock.');
            } catch (\App\Game\Exceptions\GameRuleViolation $e) {
                $this->assertSame('builder_busy', $e->errorCode);
            }
        });

        $this->assertSame(2, $service->pendingActions($city)->count());
    }

    public function test_speedup_free_finish_beginner_help_and_cancel_affect_only_selected_upgrade(): void
    {
        [$tokenA, $cityA] = $this->registerCity('b22b_ops_a@andalus.test');
        [, $cityB] = $this->registerCity('b22b_ops_b@andalus.test');
        $this->prepareResources($cityA);
        $this->prepareResources($cityB);

        Building::where('city_id', $cityA->id)->where('type', 'palace')->update(['level' => 10]);
        $cityA->update(['palace_level' => 10]);
        $farm = Building::where('city_id', $cityA->id)->where('type', 'farm')->firstOrFail();
        $sawmill = Building::where('city_id', $cityA->id)->where('type', 'sawmill')->firstOrFail();
        $barracks = Building::where('city_id', $cityA->id)->where('type', 'infantry_camp')->firstOrFail();

        // Put both players in the same alliance for alliance help test.
        $alliance = Alliance::create([
            'kingdom_id' => $cityA->kingdom_id,
            'name' => 'BuildersGuild',
            'tag' => 'BLD',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'leader_city_id' => $cityA->id,
        ]);
        AllianceMember::create(['alliance_id' => $alliance->id, 'city_id' => $cityA->id, 'rank' => 5, 'joined_at' => now()]);
        AllianceMember::create(['alliance_id' => $alliance->id, 'city_id' => $cityB->id, 'rank' => 1, 'joined_at' => now()]);

        $buildings = app(BuildingService::class);
        $alliances = app(AllianceService::class);

        // 1) Alliance help reduces ONLY actionA, never actionB.
        $actionA = $buildings->upgrade($cityA, $farm);
        $actionB = $buildings->upgrade($cityA, $sawmill);
        $finishBBefore = $actionB->finishes_at->copy();

        $actionA->update(['finishes_at' => now()->addHours(2), 'started_at' => now()]);
        $actionB->update(['finishes_at' => now()->addHours(2), 'started_at' => now()]);
        $finishBBefore = $actionB->fresh()->finishes_at->copy();

        $alliances->helpAction($cityB, $actionA);
        $this->assertTrue($actionA->fresh()->finishes_at->lt($finishBBefore));
        $this->assertSame($finishBBefore->timestamp, $actionB->fresh()->finishes_at->timestamp);

        // 2) Gold speedup finishes ONLY actionA; actionB remains pending untouched.
        $buildings->speedup($cityA, $actionA, 'gold');
        $this->assertSame(TimedAction::STATUS_DONE, $actionA->fresh()->status);
        $this->assertSame(TimedAction::STATUS_PENDING, $actionB->fresh()->status);
        $this->assertSame($finishBBefore->timestamp, $actionB->fresh()->finishes_at->timestamp);

        // 3) Free finish finishes ONLY the new actionC; actionB remains pending.
        $actionC = $buildings->upgrade($cityA, $barracks);
        $actionC->update(['finishes_at' => now()->addSeconds(60)]);
        $buildings->speedup($cityA, $actionC, 'free');
        $this->assertSame(TimedAction::STATUS_DONE, $actionC->fresh()->status);
        $this->assertSame(TimedAction::STATUS_PENDING, $actionB->fresh()->status);

        // 4) Beginner free speedup finishes ONLY actionD; actionB remains pending.
        $farm->refresh();
        $actionD = $buildings->upgrade($cityA, $farm);
        $actionD->update(['finishes_at' => now()->addMinutes(5)]);
        $this->assertGreaterThan(0, (int) app(TutorialService::class)->present($cityA)['free_speedups_remaining']);
        $buildings->speedup($cityA, $actionD, 'beginner_free');
        $this->assertSame(TimedAction::STATUS_DONE, $actionD->fresh()->status);
        $this->assertSame(TimedAction::STATUS_PENDING, $actionB->fresh()->status);

        // 5) Cancel cancels ONLY actionE; actionB remains pending.
        $farm->refresh();
        $actionE = $buildings->upgrade($cityA, $farm);
        $buildings->cancel($cityA, $actionE);
        $this->assertSame(TimedAction::STATUS_CANCELLED, $actionE->fresh()->status);
        $this->assertSame(TimedAction::STATUS_PENDING, $actionB->fresh()->status);
        $this->assertSame($finishBBefore->timestamp, $actionB->fresh()->finishes_at->timestamp);
    }
}
