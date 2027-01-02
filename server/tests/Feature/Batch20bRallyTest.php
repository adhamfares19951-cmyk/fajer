<?php

namespace Tests\Feature;

use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\AccountDeletionService;
use App\Game\Services\AllianceService;
use App\Game\Services\MarchService;
use App\Game\Services\RallyService;
use App\Game\Services\TroopService;
use App\Models\Alliance;
use App\Models\AllianceMessage;
use App\Models\BattleReport;
use App\Models\Building;
use App\Models\City;
use App\Models\CityBattleRecord;
use App\Models\CityResource;
use App\Models\Emir;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\MapTile;
use App\Models\March;
use App\Models\Rally;
use App\Models\RallyDailyReward;
use App\Models\RallyParticipant;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Tests\TestCase;

class Batch20bRallyTest extends TestCase
{
    use RefreshDatabase;

    private function registerPlayer(string $email, string $name, int $palaceLevel = 6): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba-1',
            'name' => 'قرطبة 1',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $res = $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'email' => $email,
            'password' => 'secret123',
            'password_confirmation' => 'secret123',
            'city_name' => "{$name} City",
            'device_name' => 'phpunit',
        ])->assertCreated();

        $token = $res->json('token');
        $user = User::where('email', $email)->firstOrFail();
        $city = $user->currentCity();
        $city->palace_level = $palaceLevel;
        $city->shield_until = null;
        $city->newbie_shield = false;
        $city->save();

        CityResource::where('city_id', $city->id)->update(['amount' => 200000, 'capacity' => 500000]);

        return ['user' => $user, 'city' => $city->fresh(), 'token' => $token];
    }

    private function setBuilding(City $city, string $type, int $level): void
    {
        Building::updateOrCreate(
            ['city_id' => $city->id, 'type' => $type, 'plot' => 0],
            ['level' => $level],
        );
    }

    private function grantTroops(City $city, string $type, int $tier, int $count): void
    {
        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => $type, 'tier' => $tier],
            ['count' => $count, 'wounded' => 0],
        );
    }

    private function putInAlliance(City $leader, array $members, string $tag = 'RAL'): Alliance
    {
        $alliance = app(AllianceService::class)->create($leader, "Alliance {$tag}", $tag, 'falcon');
        foreach ($members as $m) {
            app(AllianceService::class)->join($m, $alliance);
        }

        return $alliance->fresh();
    }

    private function placeCityAt(City $city, int $x, int $y): void
    {
        MapTile::where('owner_city_id', $city->id)->delete();
        MapTile::where('kingdom_id', $city->kingdom_id)->where('x', $x)->where('y', $y)->delete();
        $city->x = $x;
        $city->y = $y;
        $city->save();
        MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => $x,
            'y' => $y,
            'type' => MapTile::TYPE_CITY,
            'level' => $city->palace_level,
            'owner_city_id' => $city->id,
        ]);
    }

    private function spawnBigRaiderCamp(City $refCity, int $x, int $y, int $level = 1): MapTile
    {
        MapTile::where('kingdom_id', $refCity->kingdom_id)->where('x', $x)->where('y', $y)->delete();

        return MapTile::create([
            'kingdom_id' => $refCity->kingdom_id,
            'x' => $x,
            'y' => $y,
            'type' => MapTile::TYPE_BIG_RAIDER_CAMP,
            'level' => $level,
            'remaining' => null,
            'data' => ['camp_key' => 'big_raider_camp'],
        ]);
    }

    private function totalOwnedTroops(City $city): int
    {
        $inCity = (int) Troop::where('city_id', $city->id)->sum('count')
            + (int) Troop::where('city_id', $city->id)->sum('wounded');

        $onMarches = 0;
        foreach (March::where('city_id', $city->id)->whereIn('status', March::ACTIVE_STATUSES)->get() as $m) {
            foreach ($m->troops ?? [] as $st) {
                $onMarches += (int) ($st['count'] ?? 0) + (int) ($st['wounded'] ?? 0);
            }
        }

        return $inCity + $onMarches;
    }

    public function test_rule1_march_cap_from_drill_ground_and_exposed_in_preview_and_city(): void
    {
        $p1 = $this->registerPlayer('cap1@example.com', 'Cap1', 6);
        $p2 = $this->registerPlayer('cap2@example.com', 'Cap2', 6);
        $this->placeCityAt($p1['city'], 100, 100);
        $this->placeCityAt($p2['city'], 102, 100);
        $this->grantTroops($p1['city'], 'infantry', 1, 30000);

        // Without drill_ground => level 0 => cap 5,000.
        $cityPayload = $this->actingAs($p1['user'], 'sanctum')->getJson('/api/v1/city')->assertOk();
        $this->assertSame(0, $cityPayload->json('army.drill_ground_level'));
        $this->assertSame(5000, $cityPayload->json('army.march_cap'));

        $preview = $this->actingAs($p1['user'], 'sanctum')->postJson('/api/v1/map/march/preview', [
            'to_x' => 102,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 5000]],
        ])->assertOk();
        $this->assertSame(5000, $preview->json('march_cap'));

        // Sending 5,001 fails with march_cap_exceeded.
        $this->actingAs($p1['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 102,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 5001]],
        ])->assertStatus(422)->assertJsonPath('code', 'march_cap_exceeded');

        // Build drill_ground level 5 => cap = 5,000 + 3,000*5 = 20,000.
        $this->setBuilding($p1['city'], 'drill_ground', 5);
        $this->actingAs($p1['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 102,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 20000]],
        ])->assertOk();
    }

    public function test_rule2_palace_gap_rejects_solo_attack_and_pvp_rally(): void
    {
        $big = $this->registerPlayer('big@example.com', 'Big', 12);
        $ally = $this->registerPlayer('bigally@example.com', 'BigAlly', 10);
        $small = $this->registerPlayer('small@example.com', 'Small', 7); // gap = 5 => blocked
        $okTarget = $this->registerPlayer('oktarget@example.com', 'OkTarget', 8); // gap = 4 => allowed

        $this->placeCityAt($big['city'], 110, 110);
        $this->placeCityAt($ally['city'], 111, 110);
        $this->placeCityAt($small['city'], 112, 110);
        $this->placeCityAt($okTarget['city'], 113, 110);
        $this->putInAlliance($big['city'], [$ally['city']], 'GAP');
        $this->grantTroops($big['city'], 'infantry', 1, 400);

        // Solo attack on gap 5 rejected.
        $this->actingAs($big['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 112,
            'to_y' => 110,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertStatus(422)->assertJsonPath('code', 'target_palace_too_low');

        // PvP rally on gap 5 rejected.
        $this->actingAs($big['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => 112,
            'to_y' => 110,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertStatus(422)->assertJsonPath('code', 'target_palace_too_low');

        // PvP rally on gap 4 allowed.
        $this->actingAs($big['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => 113,
            'to_y' => 110,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated();
    }

    public function test_rule3_finish_due_settles_due_incoming_attacks_before_defender_moves_troops(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $atk = $this->registerPlayer('atk3@example.com', 'Atk3', 8);
        $def = $this->registerPlayer('def3@example.com', 'Def3', 8);
        $other = $this->registerPlayer('oth3@example.com', 'Oth3', 8);
        $this->placeCityAt($atk['city'], 120, 120);
        $this->placeCityAt($def['city'], 121, 120);
        $this->placeCityAt($other['city'], 122, 120);
        $this->grantTroops($atk['city'], 'infantry', 2, 400);
        $this->grantTroops($def['city'], 'infantry', 1, 200);

        $marchRes = $this->actingAs($atk['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 121,
            'to_y' => 120,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 2, 'count' => 400]],
        ])->assertOk();

        // Advance past attack arrival time.
        Carbon::setTestNow(Carbon::parse($marchRes->json('march.arrives_at'))->addSeconds(5));

        // Defender tries to dodge by sending all 200 troops out -> finishDue MUST settle incoming attack first!
        $dodgeRes = $this->actingAs($def['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 122,
            'to_y' => 120,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ]);
        // Attack already settled -> defender lost troops so 200 are no longer available.
        $dodgeRes->assertStatus(422)->assertJsonPath('code', 'not_enough_troops');
        $this->assertGreaterThan(0, Mail::where('city_id', $def['city']->id)->where('category', Mail::CATEGORY_BATTLE)->count());

        Carbon::setTestNow();
    }

    public function test_rules4_5_defense_line_reserve_report_privacy_and_two_consecutive_attacks(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        app(MarchService::class)->setBattleSeed(42);

        $atk1 = $this->registerPlayer('dl_atk1@example.com', 'DlAtk1', 15);
        $atk2 = $this->registerPlayer('dl_atk2@example.com', 'DlAtk2', 15);
        $def = $this->registerPlayer('dl_def@example.com', 'DlDef', 15);
        $this->placeCityAt($atk1['city'], 130, 130);
        $this->placeCityAt($atk2['city'], 130, 131);
        $this->placeCityAt($def['city'], 131, 130);

        // Wall level 0 => defense line cap = 150,000.
        // Give defender 150,000 T2 infantry + 100,000 T1 infantry (reserve) + 50,000 T2 siege (parked, no slots).
        $this->setBuilding($def['city'], 'hospital', 25);
        $this->grantTroops($def['city'], 'infantry', 2, 150000);
        $this->grantTroops($def['city'], 'infantry', 1, 100000);
        $this->grantTroops($def['city'], 'siege', 2, 50000);
        $defInitialTotal = $this->totalOwnedTroops($def['city']); // 300,000

        // Give both attackers drill_ground 25 (cap 80,000).
        $this->setBuilding($atk1['city'], 'drill_ground', 25);
        $this->setBuilding($atk2['city'], 'drill_ground', 25);
        $this->grantTroops($atk1['city'], 'archer', 3, 50000);
        $this->grantTroops($atk2['city'], 'archer', 3, 50000);

        // Attack 1
        $m1 = $this->actingAs($atk1['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 131,
            'to_y' => 130,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'archer', 'tier' => 3, 'count' => 50000]],
        ])->assertOk();

        Carbon::setTestNow(Carbon::parse($m1->json('march.arrives_at'))->addSeconds(2));
        app(MarchService::class)->finishDue($def['city']);

        // Defender's T1 reserve (100,000) and siege (50,000) MUST be completely untouched!
        $this->assertSame(100000, (int) Troop::where('city_id', $def['city']->id)->where('type', 'infantry')->where('tier', 1)->value('count'));
        $this->assertSame(0, (int) Troop::where('city_id', $def['city']->id)->where('type', 'infantry')->where('tier', 1)->value('wounded'));
        $this->assertSame(50000, (int) Troop::where('city_id', $def['city']->id)->where('type', 'siege')->where('tier', 2)->value('count'));

        // Check report privacy: defender mail has defense_line {fighting_total: 150000, reserve_total: 100000};
        // attacker mail MUST NOT contain defense_line or reserve_total!
        $defMail = Mail::where('city_id', $def['city']->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
        $atkMail = Mail::where('city_id', $atk1['city']->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
        $this->assertSame(150000, $defMail->data['defense_line']['fighting_total']);
        $this->assertSame(100000, $defMail->data['defense_line']['reserve_total']);
        $this->assertArrayNotHasKey('defense_line', $atkMail->data);

        // Clear any auto-shield before 2nd consecutive attack.
        $def['city']->shield_until = null;
        $def['city']->save();

        // Attack 2: now T2 infantry < 150,000, so reserve T1 infantry MUST enter the defense line!
        $m2 = $this->actingAs($atk2['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 131,
            'to_y' => 130,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'archer', 'tier' => 3, 'count' => 50000]],
        ])->assertOk();

        Carbon::setTestNow(Carbon::parse($m2->json('march.arrives_at'))->addSeconds(2));
        app(MarchService::class)->finishDue($def['city']);

        $t1After2 = Troop::where('city_id', $def['city']->id)->where('type', 'infantry')->where('tier', 1)->firstOrFail();
        $this->assertLessThan(100000, (int) $t1After2->count, 'Reserve troops must enter the second battle.');

        // Conservation check: remaining + wounded + dead across both battles === initial 300,000.
        $defMails = Mail::where('city_id', $def['city']->id)->where('category', Mail::CATEGORY_BATTLE)->get();
        $totalDefDead = 0;
        foreach ($defMails as $dm) {
            $totalDefDead += (int) ($dm->data['defender']['dead_total'] ?? 0);
        }
        $this->assertSame($defInitialTotal, $this->totalOwnedTroops($def['city']) + $totalDefDead);

        app(MarchService::class)->setBattleSeed(null);
        Carbon::setTestNow();
    }

    public function test_too_far_for_rally_checked_before_shield_energy_and_troops_and_exact_launch_allowed(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $leader = $this->registerPlayer('tf_l@example.com', 'TfLeader', 8);
        $far = $this->registerPlayer('tf_f@example.com', 'TfFar', 8);
        $exact = $this->registerPlayer('tf_e@example.com', 'TfExact', 8);
        $this->placeCityAt($leader['city'], 100, 100);
        // 5 min = 300s. base_seconds_per_tile = 4s. Distance 76 => 304s (too far). Distance 75 => 300s (exact!).
        $this->placeCityAt($far['city'], 176, 100);
        $this->placeCityAt($exact['city'], 175, 100);
        $this->putInAlliance($leader['city'], [$far['city'], $exact['city']], 'FAR');

        $camp = $this->spawnBigRaiderCamp($leader['city'], 102, 100, 1);
        $this->grantTroops($leader['city'], 'infantry', 1, 300);
        $this->grantTroops($far['city'], 'infantry', 1, 300);
        $this->grantTroops($exact['city'], 'infantry', 1, 300);

        // Give $far a shield and 100 energy to verify neither is touched when too_far_for_rally fires.
        $far['city']->shield_until = now()->addHours(8);
        $far['city']->save();

        $openRes = $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertCreated();
        $rallyId = (int) $openRes->json('rally.id');

        // Preview shows too_far = true for $far.
        $this->actingAs($far['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/preview", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk()->assertJsonPath('too_far', true);

        // Join fails with too_far_for_rally; shield, energy, and troops remain untouched!
        $this->actingAs($far['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertStatus(422)->assertJsonPath('code', 'too_far_for_rally');

        $far['city']->refresh();
        $this->assertTrue($far['city']->hasShield());
        $this->assertSame(100, (int) Emir::where('city_id', $far['city']->id)->value('energy'));
        $this->assertSame(300, (int) Troop::where('city_id', $far['city']->id)->where('type', 'infantry')->value('count'));

        // Exact launch-second arrival (300s == 5m) IS accepted!
        $this->actingAs($exact['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();

        Carbon::setTestNow();
    }

    public function test_big_raider_camp_rally_only_energy_refund_once_all_wounded_and_daily_cap(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l = $this->registerPlayer('brc_l@example.com', 'BrcL', 10);
        $p = $this->registerPlayer('brc_p@example.com', 'BrcP', 10);
        $this->placeCityAt($l['city'], 200, 200);
        $this->placeCityAt($p['city'], 201, 200);
        $this->putInAlliance($l['city'], [$p['city']], 'BRC');
        $this->setBuilding($l['city'], 'drill_ground', 10);
        $this->setBuilding($p['city'], 'drill_ground', 10);
        $this->grantTroops($l['city'], 'infantry', 3, 25000);
        $this->grantTroops($p['city'], 'archer', 3, 25000);

        $camp = $this->spawnBigRaiderCamp($l['city'], 203, 200, 1);

        // Solo attack_pve on Big Raider Camp is rejected.
        $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'purpose' => 'attack_pve',
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 2000]],
        ])->assertStatus(422)->assertJsonPath('code', 'rally_only_target');

        // Open rally -> deducts 10 energy (100 -> 90).
        $open = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 15000]],
        ])->assertCreated();
        $rallyId = (int) $open->json('rally.id');

        $this->assertSame(90, (int) Emir::where('city_id', $l['city']->id)->value('energy'));
        // Alliance chat notice posted.
        $this->assertTrue(AllianceMessage::where('client_message_id', "rally_open_{$rallyId}")->exists());

        // Join -> deducts 10 energy (100 -> 90).
        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'archer', 'tier' => 3, 'count' => 15000]],
        ])->assertOk();
        $this->assertSame(90, (int) Emir::where('city_id', $p['city']->id)->value('energy'));

        // Withdraw refunds energy ONCE (90 -> 100); cannot withdraw again or refund twice.
        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/withdraw")->assertOk();
        $this->assertSame(100, (int) Emir::where('city_id', $p['city']->id)->value('energy'));
        $partRow = RallyParticipant::where('rally_id', $rallyId)->where('city_id', $p['city']->id)->firstOrFail();
        $this->assertNotNull($partRow->energy_refunded_at);

        // Cancel rally refunds leader energy ONCE; even if cancel called again it cannot double-refund.
        $this->actingAs($l['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/cancel")->assertOk();
        $this->assertSame(100, (int) Emir::where('city_id', $l['city']->id)->value('energy'));
        $this->actingAs($l['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/cancel")
            ->assertStatus(422)->assertJsonPath('code', 'rally_already_launched');
        $this->assertSame(100, (int) Emir::where('city_id', $l['city']->id)->value('energy'));

        // Wait for $p's troops to return home before running actual victory rally.
        Carbon::setTestNow(now()->addMinutes(2));
        app(MarchService::class)->finishDue($p['city']);

        // Run a real Big Raider Camp rally to completion.
        $open2 = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 20000]],
        ])->assertCreated();
        $rallyId2 = (int) $open2->json('rally.id');

        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId2}/join", [
            'troops' => [['type' => 'archer', 'tier' => 3, 'count' => 20000]],
        ])->assertOk();

        // Advance past launch + arrival.
        Carbon::setTestNow(now()->addMinutes(10));
        app(MarchService::class)->finishAllDue();

        $rally2 = Rally::findOrFail($rallyId2);
        $this->assertSame(Rally::STATUS_RESOLVED, $rally2->status);
        // Camp disappears when defeated.
        $this->assertNull(MapTile::find($camp->id));

        // All losses are wounded (0 dead) for both participants!
        foreach ([$l['city'], $p['city']] as $c) {
            $mail = Mail::where('city_id', $c->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
            $this->assertSame(0, (int) $mail->data['rally_participant']['dead_total']);
            $this->assertSame(false, $mail->data['rally_participant']['reward_capped']);
        }

        // Test daily cap (5/day): set leader's daily count to 5, run another camp -> reward_capped = true.
        $tz = $l['city']->kingdom->timezone;
        RallyDailyReward::where('city_id', $l['city']->id)->update(['count' => 5]);
        Carbon::setTestNow(now()->addMinutes(5));
        app(MarchService::class)->finishAllDue();

        $camp2 = $this->spawnBigRaiderCamp($l['city'], 204, 200, 1);
        $this->grantTroops($l['city'], 'infantry', 3, 25000);
        $this->grantTroops($p['city'], 'archer', 3, 25000);

        $open3 = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp2->x,
            'to_y' => $camp2->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 20000]],
        ])->assertCreated();
        $rallyId3 = (int) $open3->json('rally.id');

        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId3}/join", [
            'troops' => [['type' => 'archer', 'tier' => 3, 'count' => 20000]],
        ])->assertOk();

        // Delete camp2 before arrival -> test energy refund on disappeared camp!
        Carbon::setTestNow(now()->addMinutes(5)->addSecond());
        app(RallyService::class)->finishAllDue();
        $this->assertSame(Rally::STATUS_MARCHING, Rally::findOrFail($rallyId3)->status);

        $lEnergyBefore = (int) Emir::where('city_id', $l['city']->id)->value('energy');
        $camp2->delete();

        Carbon::setTestNow(now()->addMinutes(5));
        app(MarchService::class)->finishAllDue();
        $lEnergyAfter = (int) Emir::where('city_id', $l['city']->id)->value('energy');
        $this->assertGreaterThanOrEqual(min(100, $lEnergyBefore + 10), $lEnergyAfter);
        $this->assertNotNull(RallyParticipant::where('rally_id', $rallyId3)->where('city_id', $l['city']->id)->value('energy_refunded_at'));
        $this->assertSame('target_disappeared', Rally::findOrFail($rallyId3)->cancel_reason);

        // Verify daily cap = 5 on actual victory.
        $camp3 = $this->spawnBigRaiderCamp($l['city'], 205, 200, 1);
        $open4 = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp3->x,
            'to_y' => $camp3->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 20000]],
        ])->assertCreated();
        $rallyId4 = (int) $open4->json('rally.id');
        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId4}/join", [
            'troops' => [['type' => 'archer', 'tier' => 3, 'count' => 20000]],
        ])->assertOk();

        Carbon::setTestNow(now()->addMinutes(12));
        app(MarchService::class)->finishAllDue();

        $lMail4 = Mail::where('city_id', $l['city']->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
        $this->assertTrue((bool) $lMail4->data['rally_participant']['reward_capped']);
        $this->assertSame([], $lMail4->data['rally_participant']['loot']);

        Carbon::setTestNow();
    }

    public function test_pvp_rally_loot_cap_50000_exact_split_shield_rules_and_simultaneous_reinforcement(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        app(RallyService::class)->setBattleSeed(77);

        $l = $this->registerPlayer('pvp_l@example.com', 'PvpL', 12);
        $p = $this->registerPlayer('pvp_p@example.com', 'PvpP', 12);
        $def = $this->registerPlayer('pvp_def@example.com', 'PvpDef', 12);
        $defAlly = $this->registerPlayer('pvp_da@example.com', 'PvpDA', 12);

        $this->placeCityAt($l['city'], 250, 250);
        $this->placeCityAt($p['city'], 251, 250);
        $this->placeCityAt($def['city'], 255, 250);
        $this->placeCityAt($defAlly['city'], 256, 250);

        $this->putInAlliance($l['city'], [$p['city']], 'ATK');
        $this->putInAlliance($def['city'], [$defAlly['city']], 'DEF');

        $this->setBuilding($l['city'], 'drill_ground', 10); // cap 35,000
        $this->setBuilding($p['city'], 'drill_ground', 10); // cap 35,000
        $this->setBuilding($def['city'], 'embassy', 5); // 10,000 cap
        $this->grantTroops($l['city'], 'infantry', 3, 20000);
        $this->grantTroops($l['city'], 'siege', 3, 5000); // siege allowed in rally!
        $this->grantTroops($p['city'], 'cavalry', 3, 15000);
        $this->grantTroops($def['city'], 'infantry', 1, 2000);
        $this->grantTroops($defAlly['city'], 'infantry', 1, 2000);

        // Give defender huge resources so 50,000 cap is hit cleanly.
        CityResource::where('city_id', $def['city']->id)->update(['amount' => 300000, 'capacity' => 500000]);

        // Give $l and $p shields -> PvP rally breaks both!
        $l['city']->shield_until = now()->addHours(8);
        $l['city']->save();
        $p['city']->shield_until = now()->addHours(8);
        $p['city']->save();

        $open = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [
                ['type' => 'infantry', 'tier' => 3, 'count' => 20000],
                ['type' => 'siege', 'tier' => 3, 'count' => 5000],
            ],
        ])->assertCreated();
        $rallyId = (int) $open->json('rally.id');

        // Leader shield broken & cannot raise shield while in rally.
        $this->assertFalse($l['city']->fresh()->hasShield());
        $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/city/shield', ['tier' => '8h', 'source' => 'gold'])
            ->assertStatus(422)->assertJsonPath('code', 'shield_while_attacking');

        // Participant joins -> shield broken.
        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'cavalry', 'tier' => 3, 'count' => 15000]],
        ])->assertOk();
        $this->assertFalse($p['city']->fresh()->hasShield());

        // Advance to launch time so we know exact rally arrives_at.
        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->finishAllDue();
        $rally = Rally::findOrFail($rallyId);
        $this->assertSame(Rally::STATUS_MARCHING, $rally->status);

        // Post-launch withdraw / cancel rejected.
        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/withdraw")
            ->assertStatus(422)->assertJsonPath('code', 'rally_already_launched');
        $this->actingAs($l['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/cancel")
            ->assertStatus(422)->assertJsonPath('code', 'rally_already_launched');

        // Simultaneous arrival: send ally reinforcement arriving at the EXACT same second as the rally!
        $reinfTravel = app(MarchService::class)->travelSeconds($defAlly['city']->x, $defAlly['city']->y, $def['city']->x, $def['city']->y, [['type' => 'infantry', 'tier' => 1, 'count' => 2000]]);
        Carbon::setTestNow($rally->arrives_at->copy()->subSeconds($reinfTravel));
        $reinfRes = $this->actingAs($defAlly['user'], 'sanctum')->postJson('/api/v1/alliance/reinforcements/send', [
            'target_city_id' => $def['city']->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 2000]],
        ])->assertOk();
        $this->assertSame($rally->arrives_at->toIso8601String(), $reinfRes->json('march.arrives_at'));

        // War overview shows incoming rally on defender's alliance.
        $war = $this->actingAs($defAlly['user'], 'sanctum')->getJson('/api/v1/alliance/war')->assertOk();
        $this->assertCount(1, $war->json('incoming_attacks'));
        $this->assertSame('rally', $war->json('incoming_attacks.0.kind'));

        // Advance to exact arrival second and resolve!
        Carbon::setTestNow($rally->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishAllDue();

        $rally->refresh();
        $this->assertSame(Rally::STATUS_RESOLVED, $rally->status);

        // Reinforcing ally participated in battle and received a battle mail!
        $this->assertSame(1, Mail::where('city_id', $defAlly['city']->id)->where('category', Mail::CATEGORY_BATTLE)->count());

        // Loot cap 50,000 & exact sum of shares == total_loot.
        $lMail = Mail::where('city_id', $l['city']->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
        $pMail = Mail::where('city_id', $p['city']->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();

        $totalLoot = array_sum($lMail->data['loot'] ?? []);
        $this->assertSame(50000, $totalLoot);

        $sumShares = array_sum($lMail->data['rally_participant']['loot'] ?? [])
            + array_sum($pMail->data['rally_participant']['loot'] ?? []);
        $this->assertSame($totalLoot, $sumShares);

        app(RallyService::class)->setBattleSeed(null);
        Carbon::setTestNow();
    }

    public function test_a_weak_solo_march_and_a_weak_rally_at_a_high_wall_lose_everyone(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        $l = $this->registerPlayer('wipe_l@example.com', 'WipeL', 12);
        $p = $this->registerPlayer('wipe_p@example.com', 'WipeP', 12);
        $def = $this->registerPlayer('wipe_d@example.com', 'WipeD', 12);
        $this->placeCityAt($l['city'], 250, 250);
        $this->placeCityAt($p['city'], 251, 250);
        $this->placeCityAt($def['city'], 255, 250);
        $this->putInAlliance($l['city'], [$p['city']], 'ATK');
        $this->setBuilding($def['city'], 'wall', 25);
        $this->setBuilding($l['city'], 'hospital', 10);
        $this->setBuilding($p['city'], 'hospital', 10);

        foreach ([$l, $p] as $who) {
            Troop::where('city_id', $who['city']->id)->delete();
            $this->grantTroops($who['city'], 'infantry', 1, 2000);
        }
        Troop::where('city_id', $def['city']->id)->delete();
        $this->grantTroops($def['city'], 'infantry', 1, 60000);

        // Alone.
        $march = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 255, 'to_y' => 250, 'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 1000]],
        ])->assertOk();
        Carbon::setTestNow(Carbon::parse($march->json('march.arrives_at'))->addSecond());
        app(MarchService::class)->finishAllDue();

        $report = BattleReport::query()->latest('id')->firstOrFail();
        $this->assertSame('defender', $report->winner);
        $this->assertSame(1000, (int) $report->result['attacker']['dead_total']);
        $this->assertSame('pursuit', $report->result['reasons'][0]['code']);
        $this->assertLessThanOrEqual(3, count($report->result['reasons']));

        // The empty march still goes home and frees its slot.
        Carbon::setTestNow(now()->addHours(2));
        app(MarchService::class)->finishAllDue();
        $this->assertSame(1000, $this->totalOwnedTroops($l['city']->fresh()));

        // Together, and still far too weak.
        $def['city']->fresh()->update(['shield_until' => null]);
        $rallyId = (int) $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city', 'to_x' => 255, 'to_y' => 250, 'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 800]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 900]],
        ])->assertOk();
        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->finishAllDue();
        Carbon::setTestNow(Rally::findOrFail($rallyId)->arrives_at->copy()->addSecond());
        app(MarchService::class)->finishAllDue();
        Carbon::setTestNow(now()->addHours(2));
        app(MarchService::class)->finishAllDue();
        app(RallyService::class)->finishAllDue();

        $report = BattleReport::query()->latest('id')->firstOrFail();
        $this->assertSame(1700, (int) $report->result['attacker']['dead_total']);
        $this->assertSame(0, (int) $report->result['attacker']['wounded_total']);
        $this->assertSame(200, $this->totalOwnedTroops($l['city']->fresh()));
        $this->assertSame(1100, $this->totalOwnedTroops($p['city']->fresh()));

        Carbon::setTestNow();
    }

    public function test_rule17_leader_leave_pre_launch_cancels_and_post_launch_delete_preserves_participants(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        // Part A: Pre-launch leader leaves alliance -> rally cancels & participant army returns.
        $l1 = $this->registerPlayer('r17_l1@example.com', 'R17L1', 8);
        $p1 = $this->registerPlayer('r17_p1@example.com', 'R17P1', 8);
        $def = $this->registerPlayer('r17_def@example.com', 'R17Def', 8);
        $this->placeCityAt($l1['city'], 300, 300);
        $this->placeCityAt($p1['city'], 301, 300);
        $this->placeCityAt($def['city'], 305, 300);
        $this->putInAlliance($l1['city'], [$p1['city']], 'L17');
        $this->grantTroops($l1['city'], 'infantry', 1, 300);
        $this->grantTroops($p1['city'], 'infantry', 1, 300);

        $open1 = $this->actingAs($l1['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertCreated();
        $r1Id = (int) $open1->json('rally.id');

        $this->actingAs($p1['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$r1Id}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();

        app(AllianceService::class)->leave($l1['city']);
        $this->assertSame(Rally::STATUS_CANCELLED, Rally::findOrFail($r1Id)->status);
        Carbon::setTestNow(now()->addMinutes(5));
        app(MarchService::class)->finishAllDue();
        $this->assertSame(300, $this->totalOwnedTroops($l1['city']));
        $this->assertSame(300, $this->totalOwnedTroops($p1['city']));

        // Part B: Post-launch leader deletes account -> rally continues and participant's troops return home (NOT deleted!).
        $l2 = $this->registerPlayer('r17_l2@example.com', 'R17L2', 8);
        $p2 = $this->registerPlayer('r17_p2@example.com', 'R17P2', 8);
        $this->placeCityAt($l2['city'], 310, 300);
        $this->placeCityAt($p2['city'], 311, 300);
        $this->putInAlliance($l2['city'], [$p2['city']], 'D17');
        $this->grantTroops($l2['city'], 'infantry', 2, 400);
        $this->grantTroops($p2['city'], 'infantry', 2, 400);

        $open2 = $this->actingAs($l2['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 2, 'count' => 300]],
        ])->assertCreated();
        $r2Id = (int) $open2->json('rally.id');

        $this->actingAs($p2['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$r2Id}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 2, 'count' => 300]],
        ])->assertOk();

        // Launch the rally.
        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->finishAllDue();
        $this->assertSame(Rally::STATUS_MARCHING, Rally::findOrFail($r2Id)->status);

        // Leader deletes account AFTER launch!
        app(AccountDeletionService::class)->deleteUser($l2['user']);

        // Rally resolves and participant's army returns safely!
        Carbon::setTestNow(now()->addMinutes(10));
        app(MarchService::class)->finishAllDue();
        $this->assertSame(Rally::STATUS_RESOLVED, Rally::findOrFail($r2Id)->status);
        $p2Mail = Mail::where('city_id', $p2['city']->id)->where('category', Mail::CATEGORY_BATTLE)->latest('id')->firstOrFail();
        $p2Dead = (int) ($p2Mail->data['rally_participant']['dead_total'] ?? 0);
        $this->assertSame(400, $this->totalOwnedTroops($p2['city']) + $p2Dead);

        Carbon::setTestNow();
    }

    public function test_last_slot_race_double_tap_and_min_participants_cancel(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $leader = $this->registerPlayer('race_l@example.com', 'RaceL', 8);
        $members = [];
        for ($i = 1; $i <= 10; $i++) {
            $m = $this->registerPlayer("race_m{$i}@example.com", "RaceM{$i}", 8);
            $this->placeCityAt($m['city'], 350 + $i, 350);
            $this->grantTroops($m['city'], 'infantry', 1, 200);
            $members[] = $m;
        }
        $this->placeCityAt($leader['city'], 350, 350);
        $this->grantTroops($leader['city'], 'infantry', 1, 200);
        $this->putInAlliance($leader['city'], array_map(fn ($m) => $m['city'], $members), 'MAX');
        $camp = $this->spawnBigRaiderCamp($leader['city'], 350, 355, 1);

        $open = $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated();
        $rallyId = (int) $open->json('rally.id');

        // Double-tap join by member 1: 2nd call fails with already_joined and does not deduct troops/energy twice.
        $this->actingAs($members[0]['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();
        $this->actingAs($members[0]['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertStatus(422)->assertJsonPath('code', 'already_joined');
        $this->assertSame(100, (int) Troop::where('city_id', $members[0]['city']->id)->value('count'));
        $this->assertSame(90, (int) Emir::where('city_id', $members[0]['city']->id)->value('energy'));

        // Fill remaining 8 slots (total 10 including leader).
        for ($i = 1; $i <= 8; $i++) {
            $this->actingAs($members[$i]['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
            ])->assertOk();
        }

        // 11th participant (members[9]) loses the race for the last slot -> rally_full.
        $this->actingAs($members[9]['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertStatus(422)->assertJsonPath('code', 'rally_full');

        // Min participants (< 2) cancels at launch time.
        $soloLeader = $this->registerPlayer('min_l@example.com', 'MinL', 8);
        $this->placeCityAt($soloLeader['city'], 380, 350);
        $this->grantTroops($soloLeader['city'], 'infantry', 1, 200);
        $this->putInAlliance($soloLeader['city'], [], 'MIN');
        $campMin = $this->spawnBigRaiderCamp($soloLeader['city'], 382, 350, 1);

        $openMin = $this->actingAs($soloLeader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $campMin->x,
            'to_y' => $campMin->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated();
        $minId = (int) $openMin->json('rally.id');

        Carbon::setTestNow(now()->addMinutes(5)->addSecond());
        app(RallyService::class)->finishAllDue();
        $this->assertSame(Rally::STATUS_CANCELLED, Rally::findOrFail($minId)->status);
        $this->assertSame('not_enough_participants', Rally::findOrFail($minId)->cancel_reason);
        $this->assertSame(200, $this->totalOwnedTroops($soloLeader['city']));
        $this->assertSame(100, (int) Emir::where('city_id', $soloLeader['city']->id)->value('energy'));

        Carbon::setTestNow();
    }

    public function test_troop_conservation_randomized_stress_invariant(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        mt_srand(20261227);

        $players = [];
        for ($i = 0; $i < 4; $i++) {
            $p = $this->registerPlayer("fuzz{$i}@example.com", "Fuzz{$i}", 10);
            $this->placeCityAt($p['city'], 400 + $i * 2, 400);
            $this->setBuilding($p['city'], 'drill_ground', 5);
            $this->setBuilding($p['city'], 'hospital', 10);
            $this->grantTroops($p['city'], 'infantry', 2, 1200);
            $this->grantTroops($p['city'], 'archer', 2, 800);
            $players[] = $p;
        }
        $this->putInAlliance($players[0]['city'], [$players[1]['city'], $players[2]['city']], 'FUZ');
        $defender = $players[3];

        $initialByCity = [];
        foreach ($players as $p) {
            $initialByCity[$p['city']->id] = $this->totalOwnedTroops($p['city']);
        }

        $rallyService = app(RallyService::class);
        $marchService = app(MarchService::class);

        // Execute 120 randomized lifecycle steps (open, join, withdraw, kick, cancel, advance time, settle).
        for ($step = 0; $step < 120; $step++) {
            $action = mt_rand(0, 5);
            $activeRally = Rally::whereIn('status', [Rally::STATUS_GATHERING])->first();

            try {
                if ($action === 0 && $activeRally === null) {
                    $camp = $this->spawnBigRaiderCamp($players[0]['city'], 410, 400, 1);
                    $targetCity = mt_rand(0, 1) === 0;
                    if ($targetCity) {
                        $defender['city']->shield_until = null;
                        $defender['city']->save();
                        $rallyService->open($players[0]['city'], Rally::TARGET_CITY, $defender['city']->x, $defender['city']->y, 5, [['type' => 'infantry', 'tier' => 2, 'count' => 150]]);
                    } else {
                        $rallyService->open($players[0]['city'], Rally::TARGET_BIG_RAIDER_CAMP, $camp->x, $camp->y, 5, [['type' => 'infantry', 'tier' => 2, 'count' => 150]]);
                    }
                } elseif ($action === 1 && $activeRally !== null) {
                    $joiner = $players[mt_rand(1, 2)];
                    $rallyService->join($joiner['city'], $activeRally->id, [['type' => 'archer', 'tier' => 2, 'count' => 100]]);
                } elseif ($action === 2 && $activeRally !== null) {
                    $joiner = $players[mt_rand(1, 2)];
                    $rallyService->withdraw($joiner['city'], $activeRally->id);
                } elseif ($action === 3 && $activeRally !== null) {
                    $part = RallyParticipant::where('rally_id', $activeRally->id)->where('is_leader', false)->whereIn('status', RallyParticipant::ACTIVE_GATHERING_STATUSES)->first();
                    if ($part !== null) {
                        $rallyService->kick($players[0]['city'], $activeRally->id, $part->id);
                    }
                } elseif ($action === 4 && $activeRally !== null) {
                    $rallyService->cancel($players[0]['city'], $activeRally->id);
                } else {
                    Carbon::setTestNow(now()->addSeconds(mt_rand(60, 420)));
                    $marchService->finishAllDue();
                }
            } catch (GameRuleViolation) {
                // Expected rule rejections in randomized fuzzing.
            }
        }

        // Advance far enough for all marches/rallies to finish returning home.
        Carbon::setTestNow(now()->addHours(2));
        $marchService->finishAllDue();

        // Verify exact troop conservation for EVERY player: owned (in city + wounded + marches) + total dead in battle reports === initial!
        foreach ($players as $p) {
            $dead = 0;
            $mails = Mail::where('city_id', $p['city']->id)->where('category', Mail::CATEGORY_BATTLE)->get();
            foreach ($mails as $m) {
                if (isset($m->data['rally_participant'])) {
                    $dead += (int) ($m->data['rally_participant']['dead_total'] ?? 0);
                } elseif (($m->data['side'] ?? '') === 'defender') {
                    $dead += (int) ($m->data['defender']['dead_total'] ?? 0);
                }
            }
            $this->assertSame(
                $initialByCity[$p['city']->id],
                $this->totalOwnedTroops($p['city']) + $dead,
                "Troop conservation violated for city {$p['city']->name}.",
            );
        }

        Carbon::setTestNow();
    }

    public function test_rule14_invalidation_at_arrival_and_rule8_upkeep_and_rule10_kick(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l = $this->registerPlayer('r14_l@example.com', 'R14L', 8);
        $p1 = $this->registerPlayer('r14_p1@example.com', 'R14P1', 8);
        $p2 = $this->registerPlayer('r14_p2@example.com', 'R14P2', 8);
        $def = $this->registerPlayer('r14_def@example.com', 'R14Def', 8);

        $this->placeCityAt($l['city'], 420, 420);
        $this->placeCityAt($p1['city'], 421, 420);
        $this->placeCityAt($p2['city'], 422, 420);
        $this->placeCityAt($def['city'], 426, 420);
        $this->putInAlliance($l['city'], [$p1['city'], $p2['city']], 'INV');
        $this->grantTroops($l['city'], 'infantry', 1, 300);
        $this->grantTroops($p1['city'], 'infantry', 1, 300);
        $this->grantTroops($p2['city'], 'infantry', 1, 300);

        $upkeepBefore = app(TroopService::class)->upkeepPerHour($l['city']);

        $open = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertCreated();
        $rallyId = (int) $open->json('rally.id');

        // Rule 8: Leader still pays wheat upkeep for troops waiting in rally.
        $this->assertSame($upkeepBefore, app(TroopService::class)->upkeepPerHour($l['city']->fresh()));

        $this->actingAs($p1['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();
        $this->actingAs($p2['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();

        // Rule 10: Leader kicks p2 pre-launch -> p2's march returns.
        $p2Part = RallyParticipant::where('rally_id', $rallyId)->where('city_id', $p2['city']->id)->firstOrFail();
        $this->actingAs($l['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rallyId}/kick/{$p2Part->id}")->assertOk();
        $this->assertSame(RallyParticipant::STATUS_KICKED, $p2Part->fresh()->status);

        // Launch rally.
        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->finishAllDue();
        $rally = Rally::findOrFail($rallyId);
        $this->assertSame(Rally::STATUS_MARCHING, $rally->status);

        // Rule 14: Defender raises a shield BEFORE arrival -> armies return with NO battle!
        $def['city']->shield_until = now()->addHours(8);
        $def['city']->save();

        Carbon::setTestNow($rally->arrives_at->copy()->addSeconds(2));
        app(MarchService::class)->finishAllDue();
        $this->assertSame(Rally::STATUS_RESOLVED, $rally->fresh()->status);
        $this->assertNull($rally->fresh()->battle_report_id);
        $this->assertSame(0, Mail::where('city_id', $def['city']->id)->where('category', Mail::CATEGORY_BATTLE)->count());

        // Return all armies and verify 0 troops lost.
        Carbon::setTestNow(now()->addMinutes(10));
        app(MarchService::class)->finishAllDue();
        $this->assertSame(300, $this->totalOwnedTroops($l['city']));
        $this->assertSame(300, $this->totalOwnedTroops($p1['city']));
        $this->assertSame(300, $this->totalOwnedTroops($p2['city']));

        Carbon::setTestNow();
    }

    /** @return array<string, int> the non-zero battle counters of a city */
    private function battleRecord(City $city): array
    {
        $row = CityBattleRecord::query()->where('city_id', $city->id)->first();
        $out = [];
        foreach (['attack_wins', 'attack_losses', 'defense_wins', 'defense_losses', 'pve_wins', 'pve_losses'] as $column) {
            if ((int) ($row?->{$column} ?? 0) !== 0) {
                $out[$column] = (int) $row->{$column};
            }
        }

        return $out;
    }

    /** @return array{0: array, 1: array, 2: array} leader, member, defender with a launched rally on the defender or a camp */
    private function launchRally(string $tag, bool $onCamp): array
    {
        $l = $this->registerPlayer("rec_{$tag}_l@example.com", "Rec{$tag}L", 10);
        $p = $this->registerPlayer("rec_{$tag}_p@example.com", "Rec{$tag}P", 10);
        $def = $this->registerPlayer("rec_{$tag}_d@example.com", "Rec{$tag}D", 10);
        $this->placeCityAt($l['city'], 300, 300);
        $this->placeCityAt($p['city'], 301, 300);
        $this->placeCityAt($def['city'], 305, 300);
        $this->putInAlliance($l['city'], [$p['city']], $tag);
        foreach ([$l, $p] as $player) {
            $this->setBuilding($player['city'], 'drill_ground', 10);
            $this->grantTroops($player['city'], 'infantry', 3, 15000);
        }
        $target = $onCamp ? $this->spawnBigRaiderCamp($l['city'], 303, 300, 1) : $def['city'];
        $troops = [['type' => 'infantry', 'tier' => 3, 'count' => 15000]];

        $rallyId = (int) $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => $onCamp ? 'big_raider_camp' : 'city',
            'to_x' => $target->x,
            'to_y' => $target->y,
            'duration_minutes' => 5,
            'troops' => $troops,
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p['user'], 'sanctum')
            ->postJson("/api/v1/alliance/rallies/{$rallyId}/join", ['troops' => $troops])->assertOk();

        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->finishAllDue();

        return [$l, $p, $def];
    }

    private function arrive(): void
    {
        Carbon::setTestNow(now()->addMinutes(10));
        app(MarchService::class)->finishAllDue();
        app(RallyService::class)->finishAllDue();
    }

    public function test_a_city_rally_counts_once_for_each_side(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        [$l, $p, $def] = $this->launchRally('RCC', false);
        $this->arrive();

        $this->assertSame(['attack_wins' => 1], $this->battleRecord($l['city']));
        $this->assertSame(['attack_wins' => 1], $this->battleRecord($p['city']));
        $this->assertSame(['defense_losses' => 1], $this->battleRecord($def['city']));
        Carbon::setTestNow();
    }

    public function test_a_camp_rally_counts_once_for_each_participant(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        [$l, $p, $def] = $this->launchRally('RCB', true);
        $this->arrive();

        $this->assertSame(['pve_wins' => 1], $this->battleRecord($l['city']));
        $this->assertSame(['pve_wins' => 1], $this->battleRecord($p['city']));
        $this->assertSame([], $this->battleRecord($def['city']));
        Carbon::setTestNow();
    }

    public function test_a_rally_whose_leader_left_the_game_never_counts_as_the_defenders_attack(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        [$l, $p, $def] = $this->launchRally('RCD', false);
        app(AccountDeletionService::class)->deleteUser($l['user']);
        $this->arrive();

        $this->assertSame(['attack_wins' => 1], $this->battleRecord($p['city']));
        $this->assertSame(['defense_losses' => 1], $this->battleRecord($def['city']));
        Carbon::setTestNow();
    }
}
