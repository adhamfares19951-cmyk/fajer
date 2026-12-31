<?php

namespace Tests\Feature;

use App\Game\Services\AllianceService;
use App\Game\Services\BonusResolver;
use App\Models\Alliance;
use App\Models\AllianceJoinRequest;
use App\Models\AllianceMember;
use App\Models\Kingdom;
use App\Models\TimedAction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class AllianceTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $name, string $email, int $dinar = 5000, int $gold = 500): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $user->wallet()->update(['gold' => $gold]);
        $city = $user->currentCity();
        $city->resources()->where('resource', 'dinar')->update(['amount' => $dinar, 'rate_per_hour' => 0]);
        $city->resources()->where('resource', 'wheat')->update(['amount' => 10000, 'rate_per_hour' => 0]);

        return [$user, $city];
    }

    public function test_create_alliance_costs_dinar_not_gold_and_supports_approval_ranks_and_kick(): void
    {
        [$u1, $c1] = $this->createPlayer('LeaderOne', 'leader@andalus.test', dinar: 1000, gold: 500);
        [$u2, $c2] = $this->createPlayer('MemberTwo', 'm2@andalus.test', dinar: 1000, gold: 500);
        [$u3, $c3] = $this->createPlayer('MemberThree', 'm3@andalus.test', dinar: 1000, gold: 500);

        Sanctum::actingAs($u1);
        // Invalid tag length rejected
        $this->postJson('/api/v1/alliances', [
            'name' => 'صقور الأندلس',
            'tag' => 'ABCD',
            'emblem' => 'falcon',
            'join_mode' => 'approval',
        ])->assertStatus(422)->assertJsonPath('code', 'invalid_tag');

        // Valid creation: costs 500 dinar, 0 gold
        $res = $this->postJson('/api/v1/alliances', [
            'name' => 'صقور الأندلس',
            'tag' => 'AND',
            'emblem' => 'falcon',
            'join_mode' => 'approval',
        ])->assertCreated();

        $this->assertSame(500, (int) $c1->resources()->where('resource', 'dinar')->value('amount'));
        $this->assertSame(500, (int) $u1->wallet->fresh()->gold);
        $this->assertSame('AND', $res->json('alliance.tag'));
        $this->assertSame(5, $res->json('alliance.rank'));

        $alliance = Alliance::firstOrFail();

        // Player 2 requests to join approval alliance
        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")
            ->assertOk()
            ->assertJsonPath('join_result.status', 'requested');

        // Leader approves Player 2 -> joins as R1
        Sanctum::actingAs($u1);
        $req = AllianceJoinRequest::firstOrFail();
        $this->postJson("/api/v1/alliance/requests/{$req->id}/respond", ['approve' => true])->assertOk();
        $m2 = AllianceMember::where('city_id', $c2->id)->firstOrFail();
        $this->assertSame(1, $m2->rank);

        // Player 3 requests; R1 Player 2 cannot approve
        Sanctum::actingAs($u3);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();
        $req3 = AllianceJoinRequest::where('city_id', $c3->id)->firstOrFail();

        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliance/requests/{$req3->id}/respond", ['approve' => true])
            ->assertStatus(422)
            ->assertJsonPath('code', 'insufficient_rank');

        // Leader promotes Player 2 to R4 -> Player 2 can now approve Player 3 and kick Player 3
        Sanctum::actingAs($u1);
        $this->postJson("/api/v1/alliance/members/{$m2->id}/rank", ['rank' => 4])->assertOk();

        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliance/requests/{$req3->id}/respond", ['approve' => true])->assertOk();
        $m3 = AllianceMember::where('city_id', $c3->id)->firstOrFail();
        $this->postJson("/api/v1/alliance/members/{$m3->id}/kick")->assertOk();
        $this->assertDatabaseMissing('alliance_members', ['city_id' => $c3->id]);

        // Manual leadership transfer from R5 to R4
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliance/transfer-leadership', ['member_id' => $m2->id])->assertOk();
        $this->assertSame(5, $m2->fresh()->rank);
        $this->assertSame(4, AllianceMember::where('city_id', $c1->id)->value('rank'));
    }

    public function test_inactive_leader_for_7_days_auto_transfers_to_most_active_r4(): void
    {
        [$u1, $c1] = $this->createPlayer('SleepyLeader', 'sleepy@andalus.test');
        [$u2, $c2] = $this->createPlayer('OfficerOld', 'r4old@andalus.test');
        [$u3, $c3] = $this->createPlayer('OfficerActive', 'r4active@andalus.test');

        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliances', [
            'name' => 'فرسان قرطبة',
            'tag' => 'QRT',
            'emblem' => 'crescent',
            'join_mode' => 'open',
        ])->assertCreated();
        $alliance = Alliance::firstOrFail();

        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();
        Sanctum::actingAs($u3);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();

        $m1 = AllianceMember::where('city_id', $c1->id)->firstOrFail();
        $m2 = AllianceMember::where('city_id', $c2->id)->firstOrFail();
        $m3 = AllianceMember::where('city_id', $c3->id)->firstOrFail();

        $m2->update(['rank' => 4, 'last_active_at' => now()->subDays(2)]);
        $m3->update(['rank' => 4, 'last_active_at' => now()->subMinutes(10)]);
        $m1->update(['last_active_at' => now()->subDays(8)]);

        app(AllianceService::class)->checkAllInactiveLeaders();

        $this->assertSame(5, $m3->fresh()->rank);
        $this->assertSame(4, $m1->fresh()->rank);
        $this->assertSame($c3->id, $alliance->fresh()->leader_city_id);
    }

    public function test_help_reduces_max_of_1_percent_or_60s_up_to_10_helps_and_grants_honor(): void
    {
        [$u1, $c1] = $this->createPlayer('BuilderOne', 'b1@andalus.test');
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliances', [
            'name' => 'بناؤو الزهراء',
            'tag' => 'ZHR',
            'emblem' => 'castle',
            'join_mode' => 'open',
        ])->assertCreated();
        $alliance = Alliance::firstOrFail();

        // Create a long 10,000-second pending building upgrade (1% = 100s > 60s -> reduces 100s).
        $started = now();
        $action = TimedAction::create([
            'city_id' => $c1->id,
            'type' => 'building_upgrade',
            'payload' => ['building_type' => 'palace', 'to_level' => 2],
            'started_at' => $started,
            'finishes_at' => $started->copy()->addSeconds(10000),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        // Cannot help own timer
        $this->postJson("/api/v1/alliance/help/{$action->id}")
            ->assertStatus(422)
            ->assertJsonPath('code', 'cannot_help_self');

        // 10 mates help -> each succeeds, reduces time, and grants 25 honor
        for ($i = 1; $i <= 10; $i++) {
            [$mate, $mateCity] = $this->createPlayer("Mate{$i}", "mate{$i}@andalus.test");
            Sanctum::actingAs($mate);
            $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();

            $before = $action->fresh()->finishes_at->copy();
            $res = $this->postJson("/api/v1/alliance/help/{$action->id}")->assertOk();
            $reduced = (int) $res->json('help.seconds_reduced');
            $this->assertGreaterThanOrEqual(60, $reduced);
            if ($i === 1) {
                $this->assertSame(100, $reduced); // 1% of 10,000s = 100s
            }
            $this->assertSame(25, $res->json('help.honor_gained'));
            $this->assertTrue($action->fresh()->finishes_at->lt($before));
            $this->assertSame(25, (int) AllianceMember::where('city_id', $mateCity->id)->value('honor_points'));
        }

        // 11th mate rejected because max 10 helps reached
        [$mate11] = $this->createPlayer('MateEleven', 'mate11@andalus.test');
        Sanctum::actingAs($mate11);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();
        $this->postJson("/api/v1/alliance/help/{$action->id}")
            ->assertStatus(422)
            ->assertJsonPath('code', 'help_limit_reached');
    }

    public function test_donations_level_alliance_tech_through_bonus_resolver_and_shop_uses_honor_only(): void
    {
        [$u1, $c1] = $this->createPlayer('ScholarOne', 'sch@andalus.test', dinar: 5000, gold: 500);
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliances', [
            'name' => 'علماء قرطبة',
            'tag' => 'CLM',
            'emblem' => 'star',
            'join_mode' => 'open',
        ])->assertCreated();

        // Donate 500 wheat x 5 = 500 XP -> collective_builders levels from 0 to 1 (+2% construction_speed)
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/v1/alliance/donate', [
                'tech_key' => 'collective_builders',
                'resource' => 'wheat',
            ])->assertOk();
        }

        $bonus = app(BonusResolver::class)->forStat($c1->fresh(), 'construction_speed');
        $this->assertEqualsWithDelta(0.02, $bonus, 0.0001);

        // Member now has 5 * 50 = 250 honor -> can buy dinar_pouch (250 honor), gold untouched!
        $dinarBefore = (int) $c1->resources()->where('resource', 'dinar')->value('amount');
        $goldBefore = (int) $u1->wallet->fresh()->gold;

        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'dinar_pouch'])->assertOk();

        $this->assertSame($dinarBefore + 1500, (int) $c1->resources()->where('resource', 'dinar')->value('amount'));
        $this->assertSame($goldBefore, (int) $u1->wallet->fresh()->gold);
        $this->assertSame(0, (int) AllianceMember::where('city_id', $c1->id)->value('honor_points'));

        // Buying again with 0 honor fails with not_enough_honor
        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'dinar_pouch'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'not_enough_honor');
    }

    public function test_shop_shows_each_capped_items_own_weekly_count(): void
    {
        [$user, $city] = $this->createPlayer('BuyerOne', 'buyer1@andalus.test', dinar: 5000);
        Sanctum::actingAs($user);
        $this->postJson('/api/v1/alliances', [
            'name' => 'تجار الأندلس',
            'tag' => 'TJR',
            'emblem' => 'star',
            'join_mode' => 'open',
        ])->assertCreated();
        AllianceMember::where('city_id', $city->id)->update(['honor_points' => 5000]);

        $bought = fn (): array => collect($this->getJson('/api/v1/alliance')->json('alliance.shop'))
            ->pluck('weekly_bought', 'key')->all();

        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'summon_seal'])->assertOk();
        $this->assertSame(1, $bought()['summon_seal']);
        $this->assertSame(0, $bought()['universal_shard']);
        $this->assertNull($bought()['dinar_pouch']);

        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'universal_shard'])->assertOk();
        $this->assertSame(1, $bought()['summon_seal']);
        $this->assertSame(1, $bought()['universal_shard']);

        $this->travel(8)->days();
        $this->assertSame(0, $bought()['summon_seal']);
        $this->assertSame(0, $bought()['universal_shard']);
    }

    public function test_daily_help_honor_is_capped_at_500_while_still_speeding_up_mate_timers(): void
    {
        [$u1, $c1] = $this->createPlayer('OwnerOne', 'owner1@andalus.test');
        [$u2, $c2] = $this->createPlayer('HelperOne', 'helper1@andalus.test');

        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliances', [
            'name' => 'أهل العون',
            'tag' => 'AWN',
            'emblem' => 'palm',
            'join_mode' => 'open',
        ])->assertCreated();
        $alliance = Alliance::firstOrFail();

        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();

        // Pre-seed helper near daily cap: 475 / 500 honor from help today.
        $m2 = AllianceMember::where('city_id', $c2->id)->firstOrFail();
        $today = now($c2->kingdom->timezone)->format('Y-m-d');
        $m2->update(['honor_points' => 475, 'help_honor_today' => 475, 'help_honor_day' => $today]);

        $a1 = TimedAction::create([
            'city_id' => $c1->id,
            'type' => 'building_upgrade',
            'payload' => ['building_type' => 'palace', 'to_level' => 2],
            'started_at' => now(),
            'finishes_at' => now()->addSeconds(3600),
            'status' => TimedAction::STATUS_PENDING,
        ]);
        $a2 = TimedAction::create([
            'city_id' => $c1->id,
            'type' => 'research',
            'payload' => ['tech_key' => 'agriculture', 'to_level' => 1],
            'started_at' => now(),
            'finishes_at' => now()->addSeconds(3600),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        // First help grants final 25 honor (reaches 500/500 cap).
        $this->postJson("/api/v1/alliance/help/{$a1->id}")
            ->assertOk()
            ->assertJsonPath('help.honor_gained', 25);

        // Second help still speeds up mate's timer by 60s, but grants 0 honor because daily cap (500) is reached.
        $before = $a2->fresh()->finishes_at->copy();
        $this->postJson("/api/v1/alliance/help/{$a2->id}")
            ->assertOk()
            ->assertJsonPath('help.honor_gained', 0);
        $this->assertTrue($a2->fresh()->finishes_at->lt($before));
        $this->assertSame(500, (int) $m2->fresh()->honor_points);
    }

    public function test_leave_or_kick_enforces_24_hour_rejoin_cooldown(): void
    {
        [$u1, $c1] = $this->createPlayer('LeaderA', 'la@andalus.test');
        [$u2, $c2] = $this->createPlayer('LeaderB', 'lb@andalus.test');
        [$u3, $c3] = $this->createPlayer('NomadPlayer', 'nomad@andalus.test');

        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliances', [
            'name' => 'تحالف الشرق',
            'tag' => 'EST',
            'emblem' => 'crescent',
            'join_mode' => 'open',
        ])->assertCreated();
        $a1 = Alliance::where('tag', 'EST')->firstOrFail();

        Sanctum::actingAs($u2);
        $this->postJson('/api/v1/alliances', [
            'name' => 'تحالف الغرب',
            'tag' => 'WST',
            'emblem' => 'sword',
            'join_mode' => 'open',
        ])->assertCreated();
        $a2 = Alliance::where('tag', 'WST')->firstOrFail();

        // Player 3 joins A1 then leaves -> blocked from joining A2 for 24 hours.
        Sanctum::actingAs($u3);
        $this->postJson("/api/v1/alliances/{$a1->id}/join")->assertOk();
        // The app names this wait before the player confirms leaving.
        $this->getJson('/api/v1/alliance')->assertOk()
            ->assertJsonFragment(['rejoin_cooldown_hours' => 24]);
        $this->postJson('/api/v1/alliance/leave')->assertOk();

        $this->postJson("/api/v1/alliances/{$a2->id}/join")
            ->assertStatus(422)
            ->assertJsonPath('code', 'alliance_cooldown');

        // After 24h + 1 min -> can join A2.
        Carbon::setTestNow(now()->addHours(24)->addMinute());
        $this->postJson("/api/v1/alliances/{$a2->id}/join")->assertOk();

        // Leader B kicks Player 3 -> blocked again for 24 hours.
        $m3 = AllianceMember::where('city_id', $c3->id)->firstOrFail();
        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliance/members/{$m3->id}/kick")->assertOk();

        Sanctum::actingAs($u3);
        $this->postJson("/api/v1/alliances/{$a1->id}/join")
            ->assertStatus(422)
            ->assertJsonPath('code', 'alliance_cooldown');

        Carbon::setTestNow();
    }

    public function test_inactive_leader_cascades_r4_to_r3_using_last_active_at_not_donations(): void
    {
        [$u1, $c1] = $this->createPlayer('GoneLeader', 'gone@andalus.test');
        [$u2, $c2] = $this->createPlayer('RichButStaleR3', 'stale@andalus.test');
        [$u3, $c3] = $this->createPlayer('ActiveR3', 'active@andalus.test');
        [$u4, $c4] = $this->createPlayer('SuperActiveR2', 'r2@andalus.test');

        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliances', [
            'name' => 'حرس الثغور',
            'tag' => 'THG',
            'emblem' => 'castle',
            'join_mode' => 'open',
        ])->assertCreated();
        $alliance = Alliance::firstOrFail();

        foreach ([$u2, $u3, $u4] as $u) {
            Sanctum::actingAs($u);
            $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();
        }

        // No R4 exists! Two R3s (one has huge donations but older login; the other has 0 donations but newer login) + one R2 who logged in 1s ago.
        AllianceMember::where('city_id', $c1->id)->update(['last_active_at' => now()->subDays(8)]);
        AllianceMember::where('city_id', $c2->id)->update(['rank' => 3, 'total_donated' => 99999, 'honor_points' => 9999, 'last_active_at' => now()->subHours(5)]);
        AllianceMember::where('city_id', $c3->id)->update(['rank' => 3, 'total_donated' => 0, 'honor_points' => 0, 'last_active_at' => now()->subMinutes(15)]);
        AllianceMember::where('city_id', $c4->id)->update(['rank' => 2, 'last_active_at' => now()]);

        app(AllianceService::class)->checkAllInactiveLeaders();

        // Must pick ActiveR3 (highest available rank R3, then most recent last_active_at — NOT donations, NOT lower-rank R2).
        $this->assertSame($c3->id, $alliance->fresh()->leader_city_id);
        $this->assertSame(5, (int) AllianceMember::where('city_id', $c3->id)->value('rank'));
    }
}
