<?php

namespace Tests\Feature;

use App\Models\BattleReport;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 1 / stage 3: the Emir's own battle record. */
class CityRecordTest extends TestCase
{
    use RefreshDatabase;

    private function register(string $email): City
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

    private function report(City $attacker, ?City $defender, string $mode, string $winner): void
    {
        // Night 3 / stage 1: the counters are written by BattleRecordService, the same path the
        // game uses when it saves a report. The numbers asserted below are unchanged.
        $report = BattleReport::create([
            'attacker_city_id' => $attacker->id,
            'defender_city_id' => $defender?->id,
            'mode' => $mode,
            'target_label' => 'camp',
            'seed' => 1,
            'winner' => $winner,
            'input' => [],
            'result' => [],
            'round_log' => [],
        ]);

        app(\App\Game\Services\BattleRecordService::class)->record($report);
    }

    private function actAs(string $email): void
    {
        Sanctum::actingAs(User::where('email', $email)->firstOrFail());
    }

    /** @return array<string, int> */
    private function record(): array
    {
        return $this->getJson('/api/v1/city/record')->assertOk()->json('record');
    }

    public function test_every_battle_lands_in_its_own_counter(): void
    {
        $mine = $this->register('record-me@andalus.test');
        $other = $this->register('record-other@andalus.test');

        $this->report($mine, $other, 'pvp', 'attacker'); // attack win
        $this->report($mine, $other, 'pvp', 'attacker'); // attack win
        $this->report($mine, $other, 'pvp', 'defender'); // attack loss
        $this->report($other, $mine, 'pvp', 'defender'); // defense win
        $this->report($other, $mine, 'pvp', 'attacker'); // defense loss
        $this->report($mine, null, 'pve', 'attacker');   // pve win
        $this->report($mine, null, 'pve', 'defender');   // pve loss

        $this->actAs('record-me@andalus.test');

        $this->assertSame([
            'attack_wins' => 2,
            'attack_losses' => 1,
            'defense_wins' => 1,
            'defense_losses' => 1,
            'pve_wins' => 1,
            'pve_losses' => 1,
        ], $this->record());
    }

    public function test_a_new_player_has_an_empty_record(): void
    {
        $this->register('record-fresh@andalus.test');

        $this->assertSame([
            'attack_wins' => 0,
            'attack_losses' => 0,
            'defense_wins' => 0,
            'defense_losses' => 0,
            'pve_wins' => 0,
            'pve_losses' => 0,
        ], $this->record());
    }

    public function test_a_player_never_sees_someone_elses_numbers(): void
    {
        $mine = $this->register('record-a@andalus.test');
        $other = $this->register('record-b@andalus.test');

        $this->report($other, $mine, 'pvp', 'attacker');

        // Each player sees only their own side of the same battle.
        $this->actAs('record-a@andalus.test');
        $mineRecord = $this->record();
        $this->assertSame(1, $mineRecord['defense_losses']);
        $this->assertSame(0, $mineRecord['attack_wins']);

        $this->actAs('record-b@andalus.test');
        $otherRecord = $this->record();
        $this->assertSame(1, $otherRecord['attack_wins']);
        $this->assertSame(0, $otherRecord['defense_losses']);
    }

    public function test_it_needs_a_signed_in_player(): void
    {
        $this->getJson('/api/v1/city/record')->assertUnauthorized();
    }
}
