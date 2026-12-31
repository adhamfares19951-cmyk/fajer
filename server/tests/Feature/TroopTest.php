<?php

namespace Tests\Feature;

use App\Models\Building;
use App\Models\CityResource;
use App\Models\Kingdom;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class TroopTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(): User
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh']);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'طارق',
            'email' => 'tariq@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', 'tariq@example.com')->firstOrFail();
        Sanctum::actingAs($user);

        return $user;
    }

    public function test_train_and_finish_troops_updates_counts_power_and_upkeep(): void
    {
        $user = $this->createPlayer();
        $city = $user->currentCity();

        $res = $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 1,
            'count' => 100,
        ])->assertOk();

        $this->assertCount(1, $res->json('army.train_actions'));
        $this->assertSame(4500, collect($res->json('resources'))->firstWhere('type', 'wheat')['amount']);
        $this->assertSame(4600, collect($res->json('resources'))->firstWhere('type', 'wood')['amount']);

        // Fast-forward past training duration (100 * 2.6s = 260s with +1% Lv1 camp speed = 258s).
        Carbon::setTestNow(now()->addSeconds(270));
        $after = $this->getJson('/api/v1/city')->assertOk();

        $this->assertCount(0, $after->json('army.train_actions'));
        $this->assertSame(100, collect($after->json('troops'))->firstWhere('type', 'infantry')['count']);
        $this->assertEquals(2.0, $after->json('army.upkeep_per_hour'));
        Carbon::setTestNow();
    }

    public function test_cannot_train_higher_tier_without_barracks_level(): void
    {
        $this->createPlayer();

        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 2,
            'count' => 5,
        ])->assertStatus(422)->assertJsonPath('code', 'barracks_too_low');
    }

    public function test_cannot_train_above_batch_cap(): void
    {
        $this->createPlayer();

        // Barracks level 1 => batch cap 1,000 + 400 = 1,400
        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 1,
            'count' => 1401,
        ])->assertStatus(422)->assertJsonPath('code', 'batch_too_large');
    }

    public function test_cannot_train_while_city_is_hungry(): void
    {
        $user = $this->createPlayer();
        $city = $user->currentCity();

        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 10, 'wounded' => 0]);
        CityResource::where('city_id', $city->id)->where('resource', 'wheat')->update(['amount' => 0, 'rate_per_hour' => -2]);

        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 1,
            'count' => 1,
        ])->assertStatus(422)->assertJsonPath('code', 'city_hungry');
    }

    public function test_heal_wounded_troops_at_hospital(): void
    {
        $user = $this->createPlayer();
        $city = $user->currentCity();

        Building::create(['city_id' => $city->id, 'type' => 'hospital', 'plot' => Building::INSIDE_WALL, 'level' => 1]);
        Troop::create(['city_id' => $city->id, 'type' => 'archer', 'tier' => 1, 'count' => 50, 'wounded' => 100]);

        $res = $this->postJson('/api/v1/city/troops/heal', [
            'type' => 'archer',
            'tier' => 1,
            'count' => 100,
        ])->assertOk();

        $this->assertCount(1, $res->json('army.heal_actions'));
        $this->assertSame(0, collect($res->json('troops'))->firstWhere('type', 'archer')['wounded']);

        // 100 * 2.6s * 0.2 = 52s
        Carbon::setTestNow(now()->addSeconds(60));
        $after = $this->getJson('/api/v1/city')->assertOk();

        $this->assertCount(0, $after->json('army.heal_actions'));
        $this->assertSame(150, collect($after->json('troops'))->firstWhere('type', 'archer')['count']);
        Carbon::setTestNow();
    }

    public function test_finish_actions_command_completes_due_troop_timers(): void
    {
        $user = $this->createPlayer();
        $city = $user->currentCity();

        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 1,
            'count' => 50,
        ])->assertOk();

        // 50 * 2.6s = 130s (129s with Lv1 camp speed).
        Carbon::setTestNow(now()->addSeconds(140));
        $this->artisan('game:finish-actions')->assertSuccessful();

        $this->assertSame(
            50,
            Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count'),
        );
        Carbon::setTestNow();
    }

    public function test_speedup_finishes_troop_training_early(): void
    {
        $this->createPlayer();

        // 60 * 2.6s = 156s (155s with Lv1 camp speed) <= 180s free finish window.
        $res = $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 1,
            'count' => 60,
        ])->assertOk();

        $actionId = $res->json('army.train_actions.0.id');

        $after = $this->postJson("/api/v1/city/actions/{$actionId}/speedup", [
            'mode' => 'free',
        ])->assertOk();

        $this->assertCount(0, $after->json('army.train_actions'));
        $this->assertSame(60, collect($after->json('troops'))->firstWhere('type', 'infantry')['count']);
    }
}
