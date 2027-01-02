<?php

namespace Tests\Feature;

use App\Models\BattleReport;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 4: who attacked me in the last three days, and why a button may be off. */
class RevengeTest extends TestCase
{
    use RefreshDatabase;

    private function city(string $email, int $palace = 10, bool $shield = true): City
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
        $city = $user->currentCity();
        DB::table('cities')->where('id', $city->id)->update([
            'palace_level' => $palace,
            // A new city starts under the newbie shield; a test about the button says which it wants.
            'shield_until' => $shield ? $city->shield_until : null,
        ]);

        return $city->fresh();
    }

    private function hit(City $attacker, City $defender, int $ageDays, array $loot = ['wheat' => 100]): void
    {
        $report = BattleReport::create([
            'attacker_city_id' => $attacker->id,
            'defender_city_id' => $defender->id,
            'mode' => 'pvp',
            'target_label' => $defender->name,
            'seed' => 1,
            'winner' => 'attacker',
            'input' => [],
            'result' => ['loot' => $loot],
            'round_log' => [],
        ]);
        $report->created_at = now()->subDays($ageDays);
        $report->updated_at = now()->subDays($ageDays);
        $report->save();
    }

    public function test_one_entry_per_attacker_with_the_loot_added_up(): void
    {
        $me = $this->city('rev-me@andalus.test');
        $raider = $this->city('rev-raider@andalus.test', 10, false);

        $this->hit($raider, $me, 1, ['wheat' => 100]);
        $this->hit($raider, $me, 2, ['wheat' => 50, 'wood' => 20]);

        Sanctum::actingAs(User::query()->findOrFail($me->user_id));
        $res = $this->getJson('/api/v1/city/revenge')->assertOk()->json('attackers');

        $this->assertCount(1, $res);
        $this->assertSame(2, $res[0]['attacks']);
        $this->assertSame(150, $res[0]['loot']['wheat']);
        $this->assertSame(20, $res[0]['loot']['wood']);
        $this->assertTrue($res[0]['can_attack']);
    }

    public function test_an_old_attack_is_out_of_the_window(): void
    {
        $me = $this->city('rev-old-me@andalus.test');
        $raider = $this->city('rev-old-raider@andalus.test');
        $this->hit($raider, $me, 10);

        Sanctum::actingAs(User::query()->findOrFail($me->user_id));
        $this->assertCount(0, $this->getJson('/api/v1/city/revenge')->assertOk()->json('attackers'));
    }

    public function test_a_shielded_attacker_gets_a_reason(): void
    {
        $me = $this->city('rev-shield-me@andalus.test', 10, false);
        $raider = $this->city('rev-shield-raider@andalus.test', 10);
        $this->hit($raider, $me, 1);

        Sanctum::actingAs(User::query()->findOrFail($me->user_id));
        $res = $this->getJson('/api/v1/city/revenge')->assertOk()->json('attackers');

        $this->assertFalse($res[0]['can_attack']);
        $this->assertSame('shielded', $res[0]['blocked_reason']);
    }

    public function test_an_attacker_five_levels_lower_gets_a_reason(): void
    {
        $me = $this->city('rev-gap-me@andalus.test', 10, false);
        $raider = $this->city('rev-gap-raider@andalus.test', 4, false);
        $this->hit($raider, $me, 1);

        Sanctum::actingAs(User::query()->findOrFail($me->user_id));
        $res = $this->getJson('/api/v1/city/revenge')->assertOk()->json('attackers');

        $this->assertFalse($res[0]['can_attack']);
        $this->assertSame('palace_gap', $res[0]['blocked_reason']);
    }

    public function test_a_stronger_attacker_is_not_blocked_by_the_gap(): void
    {
        // The game's rule only forbids hitting a Palace 5+ levels lower; a stronger city is fair game.
        $me = $this->city('rev-high-me@andalus.test', 10, false);
        $raider = $this->city('rev-high-raider@andalus.test', 25, false);
        $this->hit($raider, $me, 1);

        Sanctum::actingAs(User::query()->findOrFail($me->user_id));
        $res = $this->getJson('/api/v1/city/revenge')->assertOk()->json('attackers');

        $this->assertTrue($res[0]['can_attack']);
        $this->assertNull($res[0]['blocked_reason']);
    }

    public function test_it_needs_a_signed_in_player(): void
    {
        $this->app['auth']->forgetGuards();
        $this->getJson('/api/v1/city/revenge')->assertUnauthorized();
    }

    public function test_an_attacker_who_joined_my_alliance_is_blocked_with_the_reason(): void
    {
        $me = $this->city('rev-ally-me@andalus.test', 10, false);
        $raider = $this->city('rev-ally-raider@andalus.test', 10, false);
        $this->hit($raider, $me, 1);
        $alliance = \App\Models\Alliance::create([
            'kingdom_id' => $me->kingdom_id,
            'name' => 'حلف الصلح',
            'tag' => 'SLH',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'leader_city_id' => $me->id,
            'power' => 0,
        ]);
        foreach ([$me, $raider] as $member) {
            \App\Models\AllianceMember::create([
                'alliance_id' => $alliance->id, 'city_id' => $member->id, 'rank' => 1,
                'honor_points' => 0, 'joined_at' => now(), 'last_active_at' => now(),
            ]);
        }

        Sanctum::actingAs(User::query()->findOrFail($me->user_id));
        $res = $this->getJson('/api/v1/city/revenge')->assertOk()->json('attackers');

        $this->assertFalse($res[0]['can_attack']);
        $this->assertSame('same_alliance', $res[0]['blocked_reason']);
    }
}
