<?php

namespace Tests\Feature;

use App\Game\Services\BonusResolver;
use App\Game\Services\BuildingService;
use App\Models\Building;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\Research;
use App\Models\TimedAction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ResearchTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(int $houseLevel = 1): City
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh']);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'ابن رشد',
            'email' => 'averroes@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', 'averroes@example.com')->firstOrFail();
        Sanctum::actingAs($user);
        $city = $user->currentCity();

        if ($houseLevel > 0) {
            Building::create([
                'city_id' => $city->id,
                'type' => 'house_of_wisdom',
                'plot' => Building::INSIDE_WALL,
                'level' => $houseLevel,
            ]);
        }

        return $city;
    }

    public function test_requires_house_of_wisdom_and_enforces_single_queue_and_house_level(): void
    {
        $city = $this->createPlayer(houseLevel: 0);

        $this->postJson('/api/v1/city/research', ['tech_key' => 'agriculture'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'no_house_of_wisdom');

        Building::create([
            'city_id' => $city->id,
            'type' => 'house_of_wisdom',
            'plot' => Building::INSIDE_WALL,
            'level' => 1,
        ]);

        // Tech requiring HoW level 2 cannot start at HoW level 1.
        $this->postJson('/api/v1/city/research', ['tech_key' => 'storage'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'house_too_low');

        // Start agriculture level 1.
        $res = $this->postJson('/api/v1/city/research', ['tech_key' => 'agriculture'])
            ->assertOk();

        $this->assertCount(1, $res->json('research.actions'));

        // Only one research at a time.
        $this->postJson('/api/v1/city/research', ['tech_key' => 'forestry'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'research_busy');

        // Finish agriculture level 1.
        Carbon::setTestNow(now()->addSeconds(70));
        $after = $this->getJson('/api/v1/city')->assertOk();
        $this->assertCount(0, $after->json('research.actions'));
        $this->assertSame(1, collect($after->json('research.techs'))->firstWhere('key', 'agriculture')['level']);
        $this->assertEqualsWithDelta(0.05, $after->json('bonuses.wheat_production'), 0.0001);

        // Researching level 2 of agriculture requires HoW level 2.
        $this->postJson('/api/v1/city/research', ['tech_key' => 'agriculture'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'house_too_low');

        Carbon::setTestNow();
    }

    public function test_enforces_prerequisites(): void
    {
        $this->createPlayer(houseLevel: 3);

        // `storage` requires `agriculture` level 1.
        $this->postJson('/api/v1/city/research', ['tech_key' => 'storage'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'research_prereq_missing');
    }

    public function test_bonus_change_after_timer_start_does_not_change_running_timer_and_applies_only_to_new_timers(): void
    {
        $city = $this->createPlayer(houseLevel: 6);
        $palace = $city->buildings()->where('type', 'palace')->firstOrFail();
        $farm = $city->buildings()->where('type', 'farm')->firstOrFail();

        // Raise palace so farm can upgrade, and give ample resources.
        $palace->update(['level' => 5]);
        $city->update(['palace_level' => 5]);

        $baseFarmSeconds = app(BuildingService::class)->secondsFor('farm', 2);

        // 1. Start upgrading farm BEFORE any construction_speed research exists.
        $this->postJson("/api/v1/city/buildings/{$farm->id}/upgrade")->assertOk();

        $runningBuild = TimedAction::query()
            ->where('city_id', $city->id)
            ->where('type', BuildingService::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->firstOrFail();

        $originalFinishesAt = $runningBuild->finishes_at->copy();
        $this->assertEqualsWithDelta(0.0, $runningBuild->bonus_snapshot['construction_speed'] ?? -1, 0.0001);
        $this->assertSame($baseFarmSeconds, (int) $runningBuild->started_at->diffInSeconds($runningBuild->finishes_at));

        // 2. Complete `architecture` research (+5% construction_speed) while the build timer is still running.
        $researchRes = $this->postJson('/api/v1/city/research', ['tech_key' => 'architecture'])->assertOk();
        $researchActionId = $researchRes->json('research.actions.0.id');
        $this->postJson("/api/v1/city/actions/{$researchActionId}/speedup", ['mode' => 'free'])->assertOk();

        // Also bump architecture to level 4 (+20% construction_speed) to make the difference unmistakable.
        Research::where('city_id', $city->id)->where('tech_key', 'architecture')->update(['level' => 4]);
        $this->assertEqualsWithDelta(0.20, app(BonusResolver::class)->forStat($city, 'construction_speed'), 0.0001);

        // Verify the ALREADY RUNNING build timer kept its exact original finishes_at and snapshot.
        $runningBuild->refresh();
        $this->assertTrue($runningBuild->finishes_at->equalTo($originalFinishesAt));
        $this->assertEqualsWithDelta(0.0, $runningBuild->bonus_snapshot['construction_speed'], 0.0001);

        // Finish the old build timer.
        $this->postJson("/api/v1/city/actions/{$runningBuild->id}/speedup", ['mode' => 'free'])->assertOk();

        // 3. Start a NEW build timer (sawmill to level 2) AFTER research finished.
        $sawmill = $city->buildings()->where('type', 'sawmill')->firstOrFail();
        $baseSawmillSeconds = app(BuildingService::class)->secondsFor('sawmill', 2);
        $expectedBoostedSeconds = app(BonusResolver::class)->applySpeed($baseSawmillSeconds, 0.20);

        $this->postJson("/api/v1/city/buildings/{$sawmill->id}/upgrade")->assertOk();

        $newBuild = TimedAction::query()
            ->where('city_id', $city->id)
            ->where('type', BuildingService::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->firstOrFail();

        $this->assertEqualsWithDelta(0.20, $newBuild->bonus_snapshot['construction_speed'], 0.0001);
        $this->assertSame($expectedBoostedSeconds, (int) $newBuild->started_at->diffInSeconds($newBuild->finishes_at));
        $this->assertLessThan($baseSawmillSeconds, (int) $newBuild->started_at->diffInSeconds($newBuild->finishes_at));
    }

    public function test_finish_actions_command_completes_due_research(): void
    {
        $city = $this->createPlayer(houseLevel: 1);

        $this->postJson('/api/v1/city/research', ['tech_key' => 'forestry'])->assertOk();

        Carbon::setTestNow(now()->addSeconds(70));
        $this->artisan('game:finish-actions')->assertSuccessful();

        $this->assertSame(
            1,
            Research::where('city_id', $city->id)->where('tech_key', 'forestry')->value('level'),
        );
        Carbon::setTestNow();
    }

    public function test_research_production_boost_starts_at_finishes_at_even_if_opened_hours_later(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-21T10:00:00Z'));
        $this->createPlayer(houseLevel: 1);

        // Starting wheat = 5000, farm level 1 = 100/hr.
        // Agriculture Lv 1 costs 300 wheat, takes 60s, gives +5% wheat_production (100 -> 105/hr).
        $this->postJson('/api/v1/city/research', ['tech_key' => 'agriculture'])->assertOk();

        // Player comes back 2 hours AFTER the 60s timer ended.
        Carbon::setTestNow(Carbon::parse('2026-12-21T12:01:00Z'));
        $after = $this->getJson('/api/v1/city')->assertOk();

        $wheat = collect($after->json('resources'))->firstWhere('type', 'wheat');
        // 4700 + (100 * 60 / 3600 = 1.6667) + (105 * 2 = 210) = 4911.6667 -> floor = 4911.
        // Without finishes_at backdating, it would only be 4700 + 201.67 = 4901.
        $this->assertSame(4911, $wheat['amount']);
        $this->assertEqualsWithDelta(105.0, $wheat['rate_per_hour'], 0.01);
        Carbon::setTestNow();
    }
}
