<?php

namespace Tests\Feature;

use App\Models\City;
use App\Models\Kingdom;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class BattleTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(): City
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh']);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'المقاتل',
            'email' => 'battle@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', 'battle@example.com')->firstOrFail();
        Sanctum::actingAs($user);

        return $user->currentCity();
    }

    public function test_free_simulate_and_practice_battle_wounds_troops_and_saves_report(): void
    {
        $city = $this->createPlayer();
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 800, 'wounded' => 0]);

        // 1. Free simulation does not touch troops.
        $sim = $this->postJson('/api/v1/city/battle/simulate', [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 800]],
            'formation' => 'shield_wall',
            'preset_key' => 'bandits_1',
            'seed' => 55,
        ])->assertOk();

        $this->assertSame('attacker', $sim->json('simulation.winner'));
        $this->assertSame(800, Troop::where('city_id', $city->id)->value('count'));

        // 2. Practice PvE battle applies wounded (0% dead), grants Emir XP, and saves a BattleReport.
        $battle = $this->postJson('/api/v1/city/battle/practice', [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 800]],
            'formation' => 'shield_wall',
            'preset_key' => 'bandits_1',
        ])->assertOk();

        $this->assertSame('attacker', $battle->json('report.winner'));
        $this->assertSame(0, $battle->json('report.attacker.dead_total'));
        $this->assertGreaterThan(0, $battle->json('report.xp_gained'));

        $troop = Troop::where('city_id', $city->id)->firstOrFail();
        $this->assertSame(800, $troop->count + $troop->wounded);

        // 3. Saved report appears in GET /api/v1/city/battle/reports.
        $reports = $this->getJson('/api/v1/city/battle/reports')->assertOk();
        $this->assertCount(1, $reports->json('reports'));
    }

    public function test_simulate_console_command_runs_cleanly(): void
    {
        $this->artisan('game:simulate', ['--battles' => 20, '--tier' => 1, '--size' => 120])
            ->assertSuccessful();
    }
}
