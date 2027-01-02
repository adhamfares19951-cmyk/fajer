<?php

namespace Tests\Feature;

use App\Models\Alliance;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 7: donations ranked for this week and for all time. */
class AllianceDonationRankingTest extends TestCase
{
    use RefreshDatabase;

    private function player(string $email): City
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

        return User::where('email', $email)->firstOrFail()->currentCity();
    }

    private function join(City $leader, City $member, ?int $rank = 1): Alliance
    {
        $alliance = Alliance::query()->where('leader_city_id', $leader->id)->first();
        if ($alliance === null) {
            $alliance = Alliance::create([
                'kingdom_id' => $leader->kingdom_id,
                'name' => 'حلف '.substr(md5((string) $leader->id), 0, 4),
                'tag' => 'T'.substr(md5((string) $leader->id), 0, 2),
                'emblem' => 'crescent',
                'join_mode' => Alliance::JOIN_OPEN,
                'leader_city_id' => $leader->id,
                'power' => 0,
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
        }

        DB::table('alliance_members')->insert([
            'alliance_id' => $alliance->id,
            'city_id' => $member->id,
            'rank' => $rank,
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

    public function test_a_donation_shows_in_the_week_and_in_the_total(): void
    {
        $leader = $this->player('don-leader@andalus.test');
        $member = $this->player('don-member@andalus.test');
        $this->join($leader, $member);

        Sanctum::actingAs(User::where('email', 'don-member@andalus.test')->firstOrFail());

        $res = $this->getJson('/api/v1/alliance/donations')->assertOk();
        $this->assertSame(now('Asia/Riyadh')->startOfWeek()->toDateString(), $res->json('week_start'));
        $this->assertNull($res->json('recorded_from'));

        // Donate once with whatever the config allows first.
        $rules = $this->getJson('/api/v1/alliance')->assertOk()->json();
        $tech = array_key_first((array) (($rules['rules']['techs'] ?? []) ?: ['farming' => true]));
        $resource = array_key_first((array) (($rules['rules']['donations'] ?? []) ?: ['wheat' => true]));

        $donation = $this->postJson('/api/v1/alliance/donate', [
            'tech_key' => $tech,
            'resource' => $resource,
        ]);
        $donation->assertOk();

        $after = $this->getJson('/api/v1/alliance/donations')->assertOk();
        $meWeek = collect($after->json('week'))->firstWhere('city_id', $member->id);
        $meTotal = collect($after->json('total'))->firstWhere('city_id', $member->id);

        $this->assertGreaterThan(0, $meWeek['amount']);
        $this->assertSame($meWeek['amount'], $meTotal['amount']);
        $this->assertSame($meWeek['amount'], $after->json('me.week'));
        $this->assertNotNull($after->json('recorded_from'));
    }

    public function test_a_player_without_an_alliance_is_refused(): void
    {
        $this->player('don-alone@andalus.test');
        Sanctum::actingAs(User::where('email', 'don-alone@andalus.test')->firstOrFail());

        $this->getJson('/api/v1/alliance/donations')
            ->assertStatus(422)
            ->assertJsonPath('code', 'not_in_alliance');
    }
}
