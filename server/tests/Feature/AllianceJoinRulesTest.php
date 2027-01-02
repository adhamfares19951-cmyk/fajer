<?php

namespace Tests\Feature;

use App\Game\Services\AllianceService;
use App\Models\Alliance;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 7: an alliance's own floor on palace and power, and who may change it. */
class AllianceJoinRulesTest extends TestCase
{
    use RefreshDatabase;

    private function player(string $email, int $palace = 5, int $power = 1000): City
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
        $city = $user->currentCity();
        DB::table('cities')->where('id', $city->id)->update(['palace_level' => $palace, 'power' => $power]);

        return $city->fresh();
    }

    private function allianceWithLeader(City $leader, ?int $minPalace = null, ?int $minPower = null): Alliance
    {
        $alliance = Alliance::create([
            'kingdom_id' => $leader->kingdom_id,
            'name' => 'حلف '.substr(md5((string) $leader->id), 0, 4),
            'tag' => 'T'.substr(md5((string) $leader->id), 0, 2),
            'emblem' => 'crescent',
            'join_mode' => Alliance::JOIN_OPEN,
            'leader_city_id' => $leader->id,
            'description' => null,
            'power' => 0,
            'min_palace_level' => $minPalace,
            'min_power' => $minPower,
        ]);

        DB::table('alliance_members')->insert([
            'alliance_id' => $alliance->id,
            'city_id' => $leader->id,
            'rank' => 5,
            'honor_points' => 0,
            'total_donated' => 0,
            'donations_today' => 0,
            'weekly_shard_buys' => 0,
            'last_active_at' => now(),
            'joined_at' => now(),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return $alliance;
    }

    public function test_a_palace_floor_keeps_a_smaller_city_out(): void
    {
        $leader = $this->player('rules-leader@andalus.test', 12, 5000);
        $alliance = $this->allianceWithLeader($leader, 10, null);

        $small = $this->player('rules-small@andalus.test', 6, 1000);
        Sanctum::actingAs(User::where('email', 'rules-small@andalus.test')->firstOrFail());

        $this->postJson("/api/v1/alliances/{$alliance->id}/join")
            ->assertStatus(422)
            ->assertJsonPath('code', 'alliance_palace_too_low');

        $this->assertSame(1, DB::table('alliance_members')->where('alliance_id', $alliance->id)->count());
    }

    public function test_a_power_floor_keeps_a_weaker_city_out(): void
    {
        $leader = $this->player('rules-leader2@andalus.test', 12, 9000);
        $alliance = $this->allianceWithLeader($leader, null, 4000);

        $this->player('rules-weak@andalus.test', 12, 1500);
        Sanctum::actingAs(User::where('email', 'rules-weak@andalus.test')->firstOrFail());

        $this->postJson("/api/v1/alliances/{$alliance->id}/join")
            ->assertStatus(422)
            ->assertJsonPath('code', 'alliance_power_too_low');
    }

    public function test_a_city_that_meets_the_floor_joins(): void
    {
        $leader = $this->player('rules-leader3@andalus.test', 12, 9000);
        $alliance = $this->allianceWithLeader($leader, 8, 2000);

        $this->player('rules-ok@andalus.test', 9, 3000);
        Sanctum::actingAs(User::where('email', 'rules-ok@andalus.test')->firstOrFail());

        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();

        $this->assertSame(2, DB::table('alliance_members')->where('alliance_id', $alliance->id)->count());
    }

    public function test_the_search_card_says_what_the_player_still_lacks(): void
    {
        $leader = $this->player('rules-leader4@andalus.test', 12, 9000);
        $this->allianceWithLeader($leader, 10, 5000);

        $this->player('rules-viewer@andalus.test', 7, 1500);
        Sanctum::actingAs(User::where('email', 'rules-viewer@andalus.test')->firstOrFail());

        $res = $this->getJson('/api/v1/alliances')->assertOk()->json('alliances');
        $card = collect($res)->firstWhere('min_palace_level', 10);

        $this->assertNotNull($card);
        $this->assertSame(3, $card['lacks']['palace_level']);
        $this->assertSame(3500, $card['lacks']['power']);
    }

    public function test_only_r4_and_above_may_change_the_settings(): void
    {
        $leader = $this->player('rules-leader5@andalus.test', 12, 9000);
        $alliance = $this->allianceWithLeader($leader);

        $member = $this->player('rules-member@andalus.test', 12, 5000);
        DB::table('alliance_members')->insert([
            'alliance_id' => $alliance->id,
            'city_id' => $member->id,
            'rank' => 2,
            'honor_points' => 0,
            'total_donated' => 0,
            'donations_today' => 0,
            'weekly_shard_buys' => 0,
            'last_active_at' => now(),
            'joined_at' => now(),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        Sanctum::actingAs(User::where('email', 'rules-member@andalus.test')->firstOrFail());
        $this->patchJson("/api/v1/alliances/{$alliance->id}/settings", ['min_palace_level' => 9])
            ->assertStatus(422)
            ->assertJsonPath('code', 'insufficient_rank');

        Sanctum::actingAs(User::where('email', 'rules-leader5@andalus.test')->firstOrFail());
        $this->patchJson("/api/v1/alliances/{$alliance->id}/settings", [
            'min_palace_level' => 9,
            'min_power' => 2500,
            'join_mode' => Alliance::JOIN_APPROVAL,
            'description' => 'حلف جدّي',
        ])->assertOk();

        $fresh = $alliance->fresh();
        $this->assertSame(9, (int) $fresh->min_palace_level);
        $this->assertSame(2500, (int) $fresh->min_power);
        $this->assertSame(Alliance::JOIN_APPROVAL, $fresh->join_mode);
        $this->assertSame('حلف جدّي', $fresh->description);

        $this->assertSame(1, DB::table('alliance_events')->where('alliance_id', $alliance->id)->where('type', 'settings_changed')->count());
    }

    public function test_my_alliance_carries_the_floor_so_saving_does_not_clear_it(): void
    {
        $leader = $this->player('floor-leader@andalus.test', 10, 50000);
        $alliance = $this->allianceWithLeader($leader, 7, 20000);
        Sanctum::actingAs(User::query()->findOrFail($leader->user_id));

        $mine = $this->getJson('/api/v1/alliance')->assertOk()->json('alliance');
        $this->assertSame(7, $mine['min_palace_level']);
        $this->assertSame(20000, $mine['min_power']);

        // What the app sends back when only the description changed.
        $this->patchJson("/api/v1/alliances/{$alliance->id}/settings", [
            'description' => 'أهلا وسهلا',
            'join_mode' => $mine['join_mode'],
            'min_palace_level' => $mine['min_palace_level'],
            'min_power' => $mine['min_power'],
        ])->assertOk();

        $fresh = $alliance->fresh();
        $this->assertSame(7, (int) $fresh->min_palace_level);
        $this->assertSame(20000, (int) $fresh->min_power);
    }
}
