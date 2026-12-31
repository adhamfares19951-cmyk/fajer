<?php

namespace Tests\Feature;

use App\Game\Services\AccountDeletionService;
use App\Game\Services\AllianceService;
use App\Game\Services\BigRaiderCampService;
use App\Game\Services\MarchService;
use App\Game\Services\RallyService;
use App\Game\Services\ResourceService;
use App\Models\Alliance;
use App\Models\AllianceMessage;
use App\Models\BattleReport;
use App\Models\Building;
use App\Models\RallyParticipant;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Emir;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\MapTile;
use App\Models\March;
use App\Models\PlayerHero;
use App\Models\Rally;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class Batch20bFixesTest extends TestCase
{
    use RefreshDatabase;

    private function registerPlayer(string $email, string $name, int $palaceLevel = 8): array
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

        $user = User::where('email', $email)->firstOrFail();
        $city = $user->currentCity();
        $city->palace_level = $palaceLevel;
        $city->shield_until = null;
        $city->newbie_shield = false;
        $city->save();

        CityResource::where('city_id', $city->id)->update(['amount' => 200000, 'capacity' => 500000]);

        return ['user' => $user->fresh(), 'city' => $city->fresh(), 'token' => $res->json('token')];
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

    private function grantTroops(City $city, string $type, int $tier, int $count): void
    {
        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => $type, 'tier' => $tier],
            ['count' => $count, 'wounded' => 0],
        );
    }

    private function setBuilding(City $city, string $type, int $level): void
    {
        Building::updateOrCreate(
            ['city_id' => $city->id, 'type' => $type, 'plot' => 0],
            ['level' => $level],
        );
    }

    private function putInAlliance(City $leader, array $members, string $tag = 'FIX'): Alliance
    {
        $alliance = app(AllianceService::class)->create($leader, "Alliance {$tag}", $tag, 'falcon');
        foreach ($members as $m) {
            app(AllianceService::class)->join($m, $alliance);
        }

        return $alliance->fresh();
    }

    private function spawnCamp(City $refCity, int $x, int $y, int $level = 1): MapTile
    {
        MapTile::where('kingdom_id', $refCity->kingdom_id)->where('x', $x)->where('y', $y)->delete();

        return MapTile::create([
            'kingdom_id' => $refCity->kingdom_id,
            'x' => $x,
            'y' => $y,
            'type' => MapTile::TYPE_BIG_RAIDER_CAMP,
            'level' => $level,
            'remaining' => null,
            'data' => [
                'camp_key' => 'big_raider_camp',
                'expires_at' => now()->addHours(24)->toIso8601String(),
            ],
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

    public function test_point1_user_last_active_at_register_login_throttle_backfill_attack_and_logout(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $p1 = $this->registerPlayer('act1@example.com', 'Act1', 8);
        $this->assertNotNull($p1['user']->last_active_at);
        $this->assertSame('2026-12-27 10:00:00', $p1['user']->last_active_at->format('Y-m-d H:i:s'));

        // Never exposed in /api/v1/me or /api/v1/auth/login.
        $meRes = $this->actingAs($p1['user'], 'sanctum')->getJson('/api/v1/me')->assertOk();
        $this->assertArrayNotHasKey('last_active_at', $meRes->json());

        // Throttling: 5 minutes later -> does NOT update last_active_at and does NOT change updated_at.
        $origUpdatedAt = $p1['user']->updated_at->toIso8601String();
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:05:00'));
        $this->actingAs($p1['user'], 'sanctum')->getJson('/api/v1/me')->assertOk();
        $p1['user']->refresh();
        $this->assertSame('2026-12-27 10:00:00', $p1['user']->last_active_at->format('Y-m-d H:i:s'));
        $this->assertSame($origUpdatedAt, $p1['user']->updated_at->toIso8601String());

        // 11 minutes later -> DOES update last_active_at WITHOUT changing updated_at.
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:11:00'));
        $this->actingAs($p1['user'], 'sanctum')->getJson('/api/v1/me')->assertOk();
        $p1['user']->refresh();
        $this->assertSame('2026-12-27 10:11:00', $p1['user']->last_active_at->format('Y-m-d H:i:s'));
        $this->assertSame($origUpdatedAt, $p1['user']->updated_at->toIso8601String());

        // Login updates last_active_at.
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:15:00'));
        $loginRes = $this->postJson('/api/v1/auth/login', [
            'email' => 'act1@example.com',
            'password' => 'secret123',
            'device_name' => 'phpunit2',
        ])->assertOk();
        $this->assertArrayNotHasKey('last_active_at', $loginRes->json('user'));
        $this->assertSame('2026-12-27 10:15:00', $p1['user']->fresh()->last_active_at->format('Y-m-d H:i:s'));

        // Logout today: player remains active (last_active_at still within 7 days).
        auth('sanctum')->forgetUser();
        $this->withToken($loginRes->json('token'))->postJson('/api/v1/auth/logout')->assertNoContent();
        $this->assertTrue($p1['user']->fresh()->last_active_at->gte(now()->subDays(7)));

        // Inactive player attacked by another player remains inactive!
        $inactive = $this->registerPlayer('inactive@example.com', 'Inactive', 8);
        $oldActive = Carbon::parse('2026-12-10 00:00:00');
        DB::table('users')->where('id', $inactive['user']->id)->update(['last_active_at' => $oldActive]);
        $this->placeCityAt($p1['city'], 100, 100);
        $this->placeCityAt($inactive['city'], 101, 100);
        $this->grantTroops($p1['city'], 'infantry', 1, 200);
        $this->grantTroops($inactive['city'], 'infantry', 1, 50);

        $m = $this->actingAs($p1['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 101,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();
        Carbon::setTestNow(Carbon::parse($m->json('march.arrives_at'))->addSeconds(5));
        app(MarchService::class)->finishAllDue();
        $this->assertSame('2026-12-10 00:00:00', $inactive['user']->fresh()->last_active_at->format('Y-m-d H:i:s'));

        // Backfill query verification (token last_used_at vs created_at fallback).
        $uWithToken = $this->registerPlayer('bf1@example.com', 'Bf1', 6)['user'];
        $uNoToken = $this->registerPlayer('bf2@example.com', 'Bf2', 6)['user'];
        $tokenTime = Carbon::parse('2026-12-25 12:00:00');
        DB::table('personal_access_tokens')->where('tokenable_id', $uWithToken->id)->update(['last_used_at' => $tokenTime]);
        DB::table('personal_access_tokens')->where('tokenable_id', $uNoToken->id)->delete();
        DB::table('users')->whereIn('id', [$uWithToken->id, $uNoToken->id])->update(['last_active_at' => null]);

        DB::statement(
            'UPDATE users
             SET last_active_at = COALESCE(
                 (SELECT MAX(last_used_at)
                  FROM personal_access_tokens
                  WHERE tokenable_type = ?
                    AND tokenable_id = users.id
                    AND last_used_at IS NOT NULL),
                 created_at
             )
             WHERE last_active_at IS NULL',
            [User::class],
        );
        $this->assertSame('2026-12-25 12:00:00', $uWithToken->fresh()->last_active_at->format('Y-m-d H:i:s'));
        $this->assertSame($uNoToken->created_at->format('Y-m-d H:i:s'), $uNoToken->fresh()->last_active_at->format('Y-m-d H:i:s'));

        Carbon::setTestNow();
    }

    public function test_point1_big_raider_camp_spawner_target_expiry_protection_chunk_and_search(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $p1 = $this->registerPlayer('sp1@example.com', 'Sp1', 8);
        $this->placeCityAt($p1['city'], 250, 250);
        $kingdom = $p1['city']->kingdom;

        // 1 active city => target = 20 + intdiv(1, 25) = 20.
        $res1 = app(BigRaiderCampService::class)->syncKingdom($kingdom);
        $this->assertSame(20, $res1['target']);
        $this->assertSame(20, $res1['spawned']);
        $this->assertSame(20, MapTile::where('kingdom_id', $kingdom->id)->where('type', MapTile::TYPE_BIG_RAIDER_CAMP)->count());

        // Repeated run is idempotent and does not exceed target.
        $res2 = app(BigRaiderCampService::class)->syncKingdom($kingdom);
        $this->assertSame(0, $res2['spawned']);
        $this->assertSame(20, MapTile::where('kingdom_id', $kingdom->id)->where('type', MapTile::TYPE_BIG_RAIDER_CAMP)->count());

        // Verify ~80% of camps are within 10..40 tiles of the active city.
        $camps = MapTile::where('kingdom_id', $kingdom->id)->where('type', MapTile::TYPE_BIG_RAIDER_CAMP)->get();
        $near = $camps->filter(function (MapTile $t) use ($p1) {
            $d = hypot($t->x - $p1['city']->x, $t->y - $p1['city']->y);

            return $d >= 10.0 && $d <= 40.0;
        })->count();
        $this->assertGreaterThanOrEqual(14, $near, 'Roughly 80% of spawned camps should be 10..40 tiles from active cities.');

        // Appears in GET /map/chunk and GET /map/search.
        $sampleCamp = $camps->first();
        $chunk = $this->actingAs($p1['user'], 'sanctum')
            ->getJson("/api/v1/map/chunk?x={$sampleCamp->x}&y={$sampleCamp->y}")
            ->assertOk();
        $foundInChunk = collect($chunk->json('tiles'))->contains(
            fn ($t) => $t['type'] === MapTile::TYPE_BIG_RAIDER_CAMP && (int) $t['id'] === (int) $sampleCamp->id,
        );
        $this->assertTrue($foundInChunk);

        $search = $this->actingAs($p1['user'], 'sanctum')
            ->getJson("/api/v1/map/search?type=big_raider_camp&level={$sampleCamp->level}")
            ->assertOk();
        $this->assertGreaterThan(0, count($search->json('results')));

        // Protect camp with an active rally from 24h expiry!
        $this->putInAlliance($p1['city'], [], 'EXP');
        $this->grantTroops($p1['city'], 'infantry', 1, 200);
        $this->actingAs($p1['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $sampleCamp->x,
            'to_y' => $sampleCamp->y,
            'duration_minutes' => 15,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated();

        // Advance 25 hours: 19 unprotected camps expire and are replaced; the rallied camp MUST NOT be deleted!
        Carbon::setTestNow(now()->addHours(25));
        $res3 = app(BigRaiderCampService::class)->syncKingdom($kingdom);
        $this->assertSame(19, $res3['expired']);
        $this->assertNotNull(MapTile::find($sampleCamp->id));

        Carbon::setTestNow();
    }

    public function test_point2_alliance_dissolution_pre_and_post_launch_and_orphan_safety_net(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        // Part A: Solo member opens rally with hero + 400 troops, leaves alliance pre-launch -> dissolves cleanly.
        $solo = $this->registerPlayer('diss_s@example.com', 'DissS', 8);
        $this->placeCityAt($solo['city'], 140, 140);
        $this->putInAlliance($solo['city'], [], 'SOL');
        $this->grantTroops($solo['city'], 'infantry', 1, 400);
        $hero = PlayerHero::create(['city_id' => $solo['city']->id, 'hero_key' => 'tariq_ibn_ziyad', 'recruited' => true, 'level' => 1, 'stars' => 1, 'shards' => 0]);
        $camp = $this->spawnCamp($solo['city'], 143, 140, 1);

        $this->actingAs($solo['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 400]],
            'hero_id' => $hero->id,
        ])->assertCreated();

        // Leave alliance -> alliance dissolves!
        app(AllianceService::class)->leave($solo['city']);

        // All 400 troops returned, energy refunded once, march slot & hero freed!
        $this->assertSame(400, (int) Troop::where('city_id', $solo['city']->id)->where('type', 'infantry')->value('count'));
        $this->assertSame(100, (int) Emir::where('city_id', $solo['city']->id)->value('energy'));
        $this->assertSame(0, March::where('city_id', $solo['city']->id)->whereIn('status', March::ACTIVE_STATUSES)->count());

        // Part B: Two members launch rally, then BOTH leave alliance post-launch -> alliance dissolves, rally STILL finishes!
        $l = $this->registerPlayer('diss_l@example.com', 'DissL', 8);
        $p = $this->registerPlayer('diss_p@example.com', 'DissP', 8);
        $this->placeCityAt($l['city'], 150, 140);
        $this->placeCityAt($p['city'], 151, 140);
        $this->putInAlliance($l['city'], [$p['city']], 'DSL');
        $this->setBuilding($l['city'], 'drill_ground', 10);
        $this->setBuilding($p['city'], 'drill_ground', 10);
        $this->grantTroops($l['city'], 'infantry', 3, 2000);
        $this->grantTroops($p['city'], 'archer', 3, 2000);
        $heroL = PlayerHero::create(['city_id' => $l['city']->id, 'hero_key' => 'tariq_ibn_ziyad', 'recruited' => true, 'level' => 1, 'stars' => 1, 'shards' => 0]);
        $camp2 = $this->spawnCamp($l['city'], 154, 140, 1);

        $open = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp2->x,
            'to_y' => $camp2->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 1500]],
            'hero_id' => $heroL->id,
        ])->assertCreated();
        $rId = (int) $open->json('rally.id');

        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'archer', 'tier' => 3, 'count' => 1500]],
        ])->assertOk();

        // Launch the rally.
        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->finishAllDue();
        $this->assertSame(Rally::STATUS_MARCHING, Rally::findOrFail($rId)->status);

        // Both leave -> alliance dissolves! Rally row MUST survive with alliance_id = null!
        app(AllianceService::class)->leave($l['city']);
        app(AllianceService::class)->leave($p['city']);
        $this->assertNotNull(Rally::find($rId));
        $this->assertNull(Rally::findOrFail($rId)->alliance_id);

        // Advance past arrival + return -> all troops return & march slots & hero freed!
        Carbon::setTestNow(now()->addMinutes(15));
        app(MarchService::class)->finishAllDue();
        $this->assertSame(Rally::STATUS_RESOLVED, Rally::findOrFail($rId)->status);
        $this->assertSame(2000, $this->totalOwnedTroops($l['city']));
        $this->assertSame(2000, $this->totalOwnedTroops($p['city']));
        $this->assertSame(0, March::whereIn('city_id', [$l['city']->id, $p['city']->id])->whereIn('status', March::ACTIVE_STATUSES)->count());

        // Part C: Orphaned active rally march safety net (rally_id = null).
        $orphan = March::create([
            'city_id' => $solo['city']->id,
            'hero_id' => $hero->id,
            'rally_id' => null,
            'purpose' => March::PURPOSE_RALLY,
            'formation' => 'balanced',
            'from_x' => 140,
            'from_y' => 140,
            'to_x' => 143,
            'to_y' => 140,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
            'departs_at' => now(),
            'arrives_at' => now()->addMinutes(5),
            'status' => March::STATUS_RALLY_WAITING,
        ]);
        app(MarchService::class)->finishDue($solo['city']);
        $this->assertSame(March::STATUS_DONE, $orphan->fresh()->status);
        $this->assertSame(450, (int) Troop::where('city_id', $solo['city']->id)->where('type', 'infantry')->value('count'));

        Carbon::setTestNow();
    }

    public function test_point3_all_participants_deleted_post_launch_and_finish_all_due_error_isolation(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l = $this->registerPlayer('del_l@example.com', 'DelL', 8);
        $p = $this->registerPlayer('del_p@example.com', 'DelP', 8);
        $bystander = $this->registerPlayer('del_b@example.com', 'DelB', 8);
        $this->placeCityAt($l['city'], 160, 160);
        $this->placeCityAt($p['city'], 161, 160);
        $this->placeCityAt($bystander['city'], 165, 160);
        $this->putInAlliance($l['city'], [$p['city']], 'DEL');
        $this->grantTroops($l['city'], 'infantry', 2, 300);
        $this->grantTroops($p['city'], 'infantry', 2, 300);
        $this->grantTroops($bystander['city'], 'infantry', 1, 100);
        $camp = $this->spawnCamp($l['city'], 164, 160, 1);

        $open = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 2, 'count' => 200]],
        ])->assertCreated();
        $rId = (int) $open->json('rally.id');

        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 2, 'count' => 200]],
        ])->assertOk();

        // Launch rally.
        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->finishAllDue();

        // Create a returning march for bystander to verify finishAllDue still processes it.
        $bMarch = March::create([
            'city_id' => $bystander['city']->id,
            'purpose' => 'gather',
            'formation' => 'balanced',
            'from_x' => 165,
            'from_y' => 160,
            'to_x' => 166,
            'to_y' => 160,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
            'departs_at' => now()->subMinutes(2),
            'arrives_at' => now()->subMinute(),
            'returns_at' => now()->addMinutes(1),
            'status' => March::STATUS_RETURNING,
        ]);

        // BOTH participants delete their accounts post-launch!
        app(AccountDeletionService::class)->deleteUser($l['user']);
        app(AccountDeletionService::class)->deleteUser($p['user']);

        // finishAllDue MUST NOT throw QueryException, creates 0 BattleReports, and still returns bystander's march!
        Carbon::setTestNow(now()->addMinutes(10));
        app(MarchService::class)->finishAllDue();

        $rally = Rally::findOrFail($rId);
        $this->assertSame(Rally::STATUS_RESOLVED, $rally->status);
        $this->assertSame('no_participants_remaining', $rally->cancel_reason);
        $this->assertSame(0, BattleReport::count());
        $this->assertSame(March::STATUS_DONE, $bMarch->fresh()->status);

        Carbon::setTestNow();
    }

    public function test_point4_unified_chronological_order_rally_solo_and_reverse_id_rallies(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l1 = $this->registerPlayer('ord_l1@example.com', 'OrdL1', 10);
        $p1 = $this->registerPlayer('ord_p1@example.com', 'OrdP1', 10);
        $solo = $this->registerPlayer('ord_solo@example.com', 'OrdSolo', 10);
        $def = $this->registerPlayer('ord_def@example.com', 'OrdDef', 10);

        $this->placeCityAt($l1['city'], 200, 200);
        $this->placeCityAt($p1['city'], 201, 200);
        $this->placeCityAt($solo['city'], 220, 200); // further away so solo arrives AFTER rally
        $this->placeCityAt($def['city'], 203, 200);
        $this->putInAlliance($l1['city'], [$p1['city']], 'ORD');

        foreach ([$l1['city'], $p1['city'], $solo['city'], $def['city']] as $c) {
            $this->grantTroops($c, 'infantry', 1, 400);
        }
        // Give defender large army so no auto-shield triggers in this ordering test.
        $this->grantTroops($def['city'], 'infantry', 3, 5000);

        // Open Rally 1 (arrives at 10:05:12).
        $open1 = $this->actingAs($l1['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated();
        $r1Id = (int) $open1->json('rally.id');
        $this->actingAs($p1['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$r1Id}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        // Advance to 10:04:50 and send Solo from (220, 200) -> dist 17 => 68s => arrives at 10:05:58 (46s AFTER rally!).
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:04:50'));
        $this->actingAs($solo['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        // Advance past BOTH arrival times without having launched rally yet!
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:10:00'));
        app(MarchService::class)->finishDue($def['city']);

        $reports = BattleReport::orderBy('id')->get();
        $this->assertCount(2, $reports);
        // Rally (arrived 10:05:12) MUST have been resolved BEFORE Solo (arrived 10:05:58)!
        $this->assertSame($r1Id, $reports[0]->input['rally_id'] ?? null);
        $this->assertArrayNotHasKey('rally_id', $reports[1]->input);

        // Case B: Solo arrives BEFORE Rally -> Solo resolved first!
        BattleReport::query()->delete();
        Carbon::setTestNow(Carbon::parse('2026-12-27 11:00:00'));
        $rB = (int) $this->actingAs($l1['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 10, // arrives ~11:10:12
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p1['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rB}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();
        $this->actingAs($solo['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk(); // arrives ~11:01:08 (well BEFORE rally!)

        Carbon::setTestNow(Carbon::parse('2026-12-27 11:20:00'));
        app(MarchService::class)->finishDue($def['city']);
        $reportsB = BattleReport::orderBy('id')->get();
        $this->assertCount(2, $reportsB);
        $this->assertArrayNotHasKey('rally_id', $reportsB[0]->input);
        $this->assertSame($rB, $reportsB[1]->input['rally_id'] ?? null);

        // Case C: Two rallies with higher ID arriving BEFORE lower ID -> higher ID resolved first!
        BattleReport::query()->delete();
        Carbon::setTestNow(Carbon::parse('2026-12-27 12:00:00'));
        $l2 = $this->registerPlayer('ord_l2@example.com', 'OrdL2', 10);
        $p2 = $this->registerPlayer('ord_p2@example.com', 'OrdP2', 10);
        $this->placeCityAt($l2['city'], 202, 200);
        $this->placeCityAt($p2['city'], 204, 200);
        $this->putInAlliance($l2['city'], [$p2['city']], 'OR2');
        $this->grantTroops($l2['city'], 'infantry', 1, 200);
        $this->grantTroops($p2['city'], 'infantry', 1, 200);

        $rSlowLowerId = (int) $this->actingAs($l1['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 15, // arrives ~12:15:12
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p1['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rSlowLowerId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        $rFastHigherId = (int) $this->actingAs($l2['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5, // arrives ~12:05:05 (10 min EARLIER despite higher ID!)
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p2['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rFastHigherId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        $this->assertGreaterThan($rSlowLowerId, $rFastHigherId);
        Carbon::setTestNow(Carbon::parse('2026-12-27 12:25:00'));
        app(MarchService::class)->finishDue($def['city']);
        $reportsC = BattleReport::orderBy('id')->get();
        $this->assertCount(2, $reportsC);
        $this->assertSame($rFastHigherId, $reportsC[0]->input['rally_id'] ?? null);
        $this->assertSame($rSlowLowerId, $reportsC[1]->input['rally_id'] ?? null);

        Carbon::setTestNow();
    }

    public function test_point4_same_city_rally_solo_rally_without_and_with_first_battle_auto_shield(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l1 = $this->registerPlayer('seq_l1@example.com', 'SeqL1', 10);
        $p1 = $this->registerPlayer('seq_p1@example.com', 'SeqP1', 10);
        $l2 = $this->registerPlayer('seq_l2@example.com', 'SeqL2', 10);
        $p2 = $this->registerPlayer('seq_p2@example.com', 'SeqP2', 10);
        $solo = $this->registerPlayer('seq_solo@example.com', 'SeqSolo', 10);
        $def = $this->registerPlayer('seq_def@example.com', 'SeqDef', 10);

        $this->placeCityAt($l1['city'], 250, 250);
        $this->placeCityAt($p1['city'], 251, 250);
        $this->placeCityAt($l2['city'], 265, 250); // further so Rally 2 arrives LAST
        $this->placeCityAt($p2['city'], 266, 250);
        $this->placeCityAt($solo['city'], 258, 250); // mid distance so Solo arrives SECOND
        $this->placeCityAt($def['city'], 252, 250);

        $this->putInAlliance($l1['city'], [$p1['city']], 'SQ1');
        $this->putInAlliance($l2['city'], [$p2['city']], 'SQ2');

        foreach ([$l1['city'], $p1['city'], $l2['city'], $p2['city'], $solo['city']] as $c) {
            $this->grantTroops($c, 'cavalry', 5, 400);
        }
        // Part A (without auto-shield): Strong defender (5,000 T3 infantry) -> all 3 resolve in exact chronological order: Rally 1 -> Solo -> Rally 2!
        $this->grantTroops($def['city'], 'infantry', 3, 5000);

        $r1a = (int) $this->actingAs($l1['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p1['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$r1a}/join", [
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 100]],
        ])->assertOk();

        $r2a = (int) $this->actingAs($l2['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p2['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$r2a}/join", [
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 100]],
        ])->assertOk();

        Carbon::setTestNow(Carbon::parse('2026-12-27 10:05:00'));
        $this->actingAs($solo['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 100]],
        ])->assertOk();

        Carbon::setTestNow(Carbon::parse('2026-12-27 10:15:00'));
        app(MarchService::class)->finishAllDue();

        $reportsA = BattleReport::orderBy('id')->get();
        $this->assertCount(3, $reportsA);
        $this->assertSame($r1a, $reportsA[0]->input['rally_id'] ?? null);
        $this->assertArrayNotHasKey('rally_id', $reportsA[1]->input);
        $this->assertSame($r2a, $reportsA[2]->input['rally_id'] ?? null);

        // Part B (with Battle 1 triggering auto-shield): reset defender to 2 T1 archers (losing >= 1 = 50% > 40% triggers auto-shield!).
        BattleReport::query()->delete();
        Troop::where('city_id', $def['city']->id)->delete();
        $this->grantTroops($def['city'], 'archer', 1, 2);
        $def['city']->shield_until = null;
        $def['city']->save();
        foreach ([$l1['city'], $p1['city'], $l2['city'], $p2['city'], $solo['city']] as $c) {
            Troop::where('city_id', $c->id)->delete();
            $this->grantTroops($c, 'cavalry', 5, 400);
        }

        Carbon::setTestNow(Carbon::parse('2026-12-27 11:00:00'));
        // Open Rally 1 (arrives ~11:05:08) and Rally 2 (arrives ~11:05:52).
        $r1 = (int) $this->actingAs($l1['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 300]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p1['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$r1}/join", [
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 300]],
        ])->assertOk();

        $r2 = (int) $this->actingAs($l2['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 300]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($p2['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$r2}/join", [
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 300]],
        ])->assertOk();

        // Solo sent at 11:05:00 from dist 6 => 24s => arrives 11:05:24 (between Rally 1 and Rally 2!).
        Carbon::setTestNow(Carbon::parse('2026-12-27 11:05:00'));
        $this->actingAs($solo['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 300]],
        ])->assertOk();

        // Settle all 3 together!
        Carbon::setTestNow(Carbon::parse('2026-12-27 11:15:00'));
        app(MarchService::class)->finishAllDue();

        // ONLY Rally 1 fought and triggered auto-shield; Solo and Rally 2 returned with NO battle and 0 troop losses!
        $this->assertTrue($def['city']->fresh()->hasShield());
        $this->assertSame(1, BattleReport::count());
        $this->assertSame($r1, BattleReport::first()->input['rally_id']);
        $this->assertSame(400, $this->totalOwnedTroops($solo['city']));
        $this->assertSame(400, $this->totalOwnedTroops($l2['city']));
        $this->assertSame(400, $this->totalOwnedTroops($p2['city']));

        Carbon::setTestNow();
    }

    public function test_point5_launch_rally_recalculates_wheat_upkeep_and_power_at_launch_time(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l = $this->registerPlayer('upk_l@example.com', 'UpkL', 8);
        $p = $this->registerPlayer('upk_p@example.com', 'UpkP', 8);
        $this->placeCityAt($l['city'], 280, 280);
        $this->placeCityAt($p['city'], 281, 280);
        $this->putInAlliance($l['city'], [$p['city']], 'UPK');
        $this->grantTroops($l['city'], 'infantry', 1, 2000);
        $this->grantTroops($p['city'], 'infantry', 1, 2000);
        app(ResourceService::class)->recalculate($l['city']);
        $camp = $this->spawnCamp($l['city'], 285, 280, 1);

        $rateBefore = (float) CityResource::where('city_id', $l['city']->id)->where('resource', 'wheat')->value('rate_per_hour');

        $open = $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 2000]],
        ])->assertCreated();
        $rId = (int) $open->json('rally.id');

        // While waiting, wheat upkeep still includes the 2,000 troops (rate unchanged).
        $rateWaiting = (float) CityResource::where('city_id', $l['city']->id)->where('resource', 'wheat')->value('rate_per_hour');
        $this->assertEqualsWithDelta($rateBefore, $rateWaiting, 0.01);

        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 2000]],
        ])->assertOk();

        // Launch rally -> march moves to STATUS_MARCHING -> wheat rate_per_hour MUST increase by 2,000 * 0.02 = 40/h!
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:05:00'));
        app(RallyService::class)->launchAllDueRallies(now());

        $wheatRow = CityResource::where('city_id', $l['city']->id)->where('resource', 'wheat')->firstOrFail();
        $this->assertEqualsWithDelta($rateBefore + 40.0, (float) $wheatRow->rate_per_hour, 0.01);
        $this->assertSame('2026-12-27 10:05:00', $wheatRow->settled_at->format('Y-m-d H:i:s'));

        Carbon::setTestNow();
    }

    public function test_point6_shield_allowed_during_pve_rally_and_blocked_during_pvp_rally(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l = $this->registerPlayer('sh_l@example.com', 'ShL', 8);
        $def = $this->registerPlayer('sh_def@example.com', 'ShDef', 8);
        $this->placeCityAt($l['city'], 300, 300);
        $this->placeCityAt($def['city'], 303, 300);
        $this->putInAlliance($l['city'], [], 'SHD');
        $this->grantTroops($l['city'], 'infantry', 1, 400);
        $camp = $this->spawnCamp($l['city'], 302, 300, 1);

        // PvE rally on Big Raider Camp -> raising a shield MUST be allowed!
        $rPve = (int) $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');

        $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/city/shield', [
            'tier' => '8h',
            'source' => 'gold',
        ])->assertOk();
        $this->assertTrue($l['city']->fresh()->hasShield());

        // Cancel PvE rally, open PvP rally -> breaks shield AND blocks raising a new shield!
        $this->actingAs($l['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rPve}/cancel")->assertOk();
        $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated();

        $this->assertFalse($l['city']->fresh()->hasShield());
        City::where('id', $l['city']->id)->update(['shield_bought_at' => null]);
        $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/city/shield', [
            'tier' => '8h',
            'source' => 'gold',
        ])->assertStatus(422)->assertJsonPath('code', 'shield_while_attacking');

        Carbon::setTestNow();
    }

    public function test_point7_palace_gap_rejected_for_rally_participant_before_shield_and_shown_in_preview(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $leader = $this->registerPlayer('pg_l@example.com', 'PgL', 10);
        $bigAlly = $this->registerPlayer('pg_big@example.com', 'PgBig', 25);
        $def = $this->registerPlayer('pg_def@example.com', 'PgDef', 6); // leader gap = 4 (ok); bigAlly gap = 19 (blocked!)

        $this->placeCityAt($leader['city'], 320, 320);
        $this->placeCityAt($bigAlly['city'], 321, 320);
        $this->placeCityAt($def['city'], 323, 320);
        $this->putInAlliance($leader['city'], [$bigAlly['city']], 'PGP');
        $this->grantTroops($leader['city'], 'infantry', 1, 200);
        $this->grantTroops($bigAlly['city'], 'infantry', 1, 200);
        $bigAlly['city']->shield_until = now()->addHours(8);
        $bigAlly['city']->save();

        $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');

        // Preview exposes palace_gap_blocked & block_reason.
        $this->actingAs($bigAlly['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/preview", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk()
            ->assertJsonPath('palace_gap_blocked', true)
            ->assertJsonPath('block_reason', 'target_palace_too_low');

        // Join fails with target_palace_too_low BEFORE breaking shield or withdrawing troops!
        $this->actingAs($bigAlly['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertStatus(422)->assertJsonPath('code', 'target_palace_too_low');

        $this->assertTrue($bigAlly['city']->fresh()->hasShield());
        $this->assertSame(200, (int) Troop::where('city_id', $bigAlly['city']->id)->value('count'));

        Carbon::setTestNow();
    }

    public function test_point8_auto_shield_40_percent_includes_city_reserve_power(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        app(MarchService::class)->setBattleSeed(99);

        $atk = $this->registerPlayer('as_atk@example.com', 'AsAtk', 15);
        $def = $this->registerPlayer('as_def@example.com', 'AsDef', 15);
        $this->placeCityAt($atk['city'], 340, 340);
        $this->placeCityAt($def['city'], 341, 340);

        $this->setBuilding($atk['city'], 'drill_ground', 25); // cap 8000
        $this->grantTroops($atk['city'], 'archer', 5, 8000);
        // Wall 0 => cap 15,000. 15,000 T2 fighting (power 30,000) + 100,000 T1 reserve (power 100,000) = 130,000 total!
        // Losing even 100% of fighting troops (30,000 / 130,000 = 23%) MUST NOT trigger 40% auto-shield!
        $this->grantTroops($def['city'], 'infantry', 2, 15000);
        $this->grantTroops($def['city'], 'infantry', 1, 100000);

        $m = $this->actingAs($atk['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'archer', 'tier' => 5, 'count' => 8000]],
        ])->assertOk();

        Carbon::setTestNow(Carbon::parse($m->json('march.arrives_at'))->addSeconds(2));
        app(MarchService::class)->finishDue($def['city']);

        $this->assertFalse($def['city']->fresh()->hasShield(), 'Auto-shield must not trigger when total city loss (including reserve) is below 40%.');

        app(MarchService::class)->setBattleSeed(null);
        Carbon::setTestNow();
    }

    public function test_point9_rally_chat_notice_has_structured_type_meta_and_clean_fallback_body(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l = $this->registerPlayer('ch_l@example.com', 'ChL', 8);
        $this->placeCityAt($l['city'], 360, 360);
        $this->putInAlliance($l['city'], [], 'CHT');
        $this->grantTroops($l['city'], 'infantry', 1, 200);
        $camp = $this->spawnCamp($l['city'], 362, 360, 3);

        $rId = (int) $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 10,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');

        $chat = $this->actingAs($l['user'], 'sanctum')->getJson('/api/v1/alliance/chat')->assertOk();
        $msg = collect($chat->json('messages'))->firstWhere('client_message_id', "rally_open_{$rId}");
        $this->assertNotNull($msg);
        $this->assertSame('rally_open', $msg['type']);
        $this->assertSame($rId, $msg['meta']['rally_id']);
        $this->assertSame('big_raider_camp', $msg['meta']['target_type']);
        $this->assertSame(3, $msg['meta']['target_level']);
        $this->assertSame(10, $msg['meta']['duration_minutes']);
        $this->assertStringNotContainsString('big_raider_camp', $msg['body']);

        Carbon::setTestNow();
    }

    public function test_point10_finish_due_for_city_settles_launched_rally_from_any_participant(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $l = $this->registerPlayer('p10_l@example.com', 'P10L', 8);
        $p = $this->registerPlayer('p10_p@example.com', 'P10P', 8);
        $this->placeCityAt($l['city'], 380, 380);
        $this->placeCityAt($p['city'], 381, 380);
        $this->putInAlliance($l['city'], [$p['city']], 'P10');
        $this->grantTroops($l['city'], 'infantry', 2, 300);
        $this->grantTroops($p['city'], 'infantry', 2, 300);
        $camp = $this->spawnCamp($l['city'], 383, 380, 1);

        $rId = (int) $this->actingAs($l['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => $camp->x,
            'to_y' => $camp->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 2, 'count' => 200]],
        ])->assertCreated()->json('rally.id');

        $this->actingAs($p['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 2, 'count' => 200]],
        ])->assertOk();

        // Launch the rally (status = marching).
        Carbon::setTestNow(now()->addMinutes(5));
        app(RallyService::class)->launchAllDueRallies(now());
        $rally = Rally::findOrFail($rId);
        $this->assertSame(Rally::STATUS_MARCHING, $rally->status);

        // Non-leader participant calls GET /api/v1/city after arrival -> MUST settle the launched rally!
        Carbon::setTestNow($rally->arrives_at->copy()->addSeconds(2));
        $this->actingAs($p['user'], 'sanctum')->getJson('/api/v1/city')->assertOk();

        $this->assertSame(Rally::STATUS_RESOLVED, $rally->fresh()->status);

        Carbon::setTestNow();
    }

    public function test_attacker_side_finish_due_preserves_target_city_chronological_order_and_idempotency(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $leader = $this->registerPlayer('atks_l@example.com', 'AtksL', 10);
        $ally = $this->registerPlayer('atks_a@example.com', 'AtksA', 10);
        $solo1 = $this->registerPlayer('atks_s1@example.com', 'AtksS1', 10);
        $solo2 = $this->registerPlayer('atks_s2@example.com', 'AtksS2', 10);
        $def = $this->registerPlayer('atks_def@example.com', 'AtksDef', 10);

        $this->placeCityAt($leader['city'], 400, 400);
        $this->placeCityAt($ally['city'], 401, 400);
        $this->placeCityAt($def['city'], 404, 400); // dist from leader = 4 => 16s
        $this->placeCityAt($solo1['city'], 406, 400); // dist from def = 2 => 8s
        $this->placeCityAt($solo2['city'], 420, 400); // dist from def = 16 => 64s
        $this->putInAlliance($leader['city'], [$ally['city']], 'ATS');

        foreach ([$leader['city'], $ally['city'], $solo1['city'], $solo2['city']] as $c) {
            $this->grantTroops($c, 'infantry', 1, 400);
        }
        $this->grantTroops($def['city'], 'infantry', 3, 5000);

        // Case A: Solo arrives 8s BEFORE Rally, then finishDue called on RALLY LEADER -> Solo resolved FIRST!
        $rA = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5, // launches 10:05:00, arrives 10:05:16
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rA}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        Carbon::setTestNow(Carbon::parse('2026-12-27 10:05:00'));
        $this->actingAs($solo1['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk(); // arrives 10:05:08 (8s BEFORE rally at 10:05:16!)

        Carbon::setTestNow(Carbon::parse('2026-12-27 10:06:00'));
        // Open game on RALLY LEADER first!
        app(MarchService::class)->finishDue($leader['city']);
        $reportsA = BattleReport::orderBy('id')->get();
        $this->assertCount(2, $reportsA);
        $this->assertArrayNotHasKey('rally_id', $reportsA[0]->input);
        $this->assertSame($rA, $reportsA[1]->input['rally_id'] ?? null);

        // Idempotency: calling finishDue twice produces NO duplicate reports or extra losses.
        $defTroopsAfterFirst = $this->totalOwnedTroops($def['city']);
        app(MarchService::class)->finishDue($leader['city']);
        app(MarchService::class)->finishDue($solo1['city']);
        $this->assertSame(2, BattleReport::count());
        $this->assertSame($defTroopsAfterFirst, $this->totalOwnedTroops($def['city']));

        // Case B: Solo arrives 40s AFTER Rally, then finishDue called on SOLO ATTACKER -> Rally resolved FIRST!
        BattleReport::query()->delete();
        Carbon::setTestNow(Carbon::parse('2026-12-27 11:00:00'));
        app(MarchService::class)->finishAllDue();

        $rB = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5, // launches 11:05:00, arrives 11:05:16
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rB}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        Carbon::setTestNow(Carbon::parse('2026-12-27 11:04:52'));
        $this->actingAs($solo2['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk(); // arrives 11:05:56 (40s AFTER rally at 11:05:16!)

        Carbon::setTestNow(Carbon::parse('2026-12-27 11:07:00'));
        // Open game on SOLO ATTACKER first!
        app(MarchService::class)->finishDue($solo2['city']);
        $reportsB = BattleReport::orderBy('id')->get();
        $this->assertCount(2, $reportsB);
        $this->assertSame($rB, $reportsB[0]->input['rally_id'] ?? null);
        $this->assertArrayNotHasKey('rally_id', $reportsB[1]->input);

        // Case C: Two solo attacks from different players; finishDue on LATER attacker -> EARLIER attacker resolved FIRST!
        BattleReport::query()->delete();
        Carbon::setTestNow(Carbon::parse('2026-12-27 12:00:00'));
        app(MarchService::class)->finishAllDue();

        $this->actingAs($solo1['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk(); // arrives 12:00:08
        $this->actingAs($solo2['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk(); // arrives 12:01:04

        Carbon::setTestNow(Carbon::parse('2026-12-27 12:02:00'));
        // Open game on LATER attacker ($solo2) first!
        app(MarchService::class)->finishDue($solo2['city']);
        $reportsC = BattleReport::orderBy('id')->get();
        $this->assertCount(2, $reportsC);
        $this->assertSame($solo1['city']->id, (int) $reportsC[0]->attacker_city_id);
        $this->assertSame($solo2['city']->id, (int) $reportsC[1]->attacker_city_id);

        // Case D: First attack triggers auto-shield; SECOND attacker opens game first -> second returns with NO battle & 0 losses!
        BattleReport::query()->delete();
        Carbon::setTestNow(Carbon::parse('2026-12-27 13:00:00'));
        app(MarchService::class)->finishAllDue();
        Troop::where('city_id', $def['city']->id)->delete();
        $this->grantTroops($def['city'], 'archer', 1, 2);
        $def['city']->shield_until = null;
        $def['city']->save();
        Troop::where('city_id', $solo1['city']->id)->delete();
        Troop::where('city_id', $solo2['city']->id)->delete();
        $this->grantTroops($solo1['city'], 'cavalry', 5, 300);
        $this->grantTroops($solo2['city'], 'cavalry', 5, 300);

        $this->actingAs($solo1['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 300]],
        ])->assertOk(); // arrives 13:00:08
        $this->actingAs($solo2['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'cavalry', 'tier' => 5, 'count' => 300]],
        ])->assertOk(); // arrives 13:01:04

        Carbon::setTestNow(Carbon::parse('2026-12-27 13:05:00'));
        // Seed RNG so Case D is 100% deterministic (first attack always triggers auto-shield).
        $marchService = app(MarchService::class);
        $marchService->setBattleSeed(20261227);
        try {
            // Open game on SECOND attacker ($solo2) first!
            $marchService->finishDue($solo2['city']);
        } finally {
            $marchService->setBattleSeed(null);
        }

        $this->assertTrue($def['city']->fresh()->hasShield());
        $this->assertSame(1, BattleReport::count());
        $this->assertSame($solo1['city']->id, (int) BattleReport::first()->attacker_city_id);
        $this->assertSame(300, $this->totalOwnedTroops($solo2['city']));

        Carbon::setTestNow();
    }

    public function test_stage1_war_overview_preserves_chronological_order_and_hides_expired_incoming_attacks(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $leader = $this->registerPlayer('s1_l@example.com', 'S1L', 10);
        $ally = $this->registerPlayer('s1_a@example.com', 'S1A', 10);
        $bystander = $this->registerPlayer('s1_b@example.com', 'S1B', 10); // non-participating alliance member
        $solo = $this->registerPlayer('s1_s@example.com', 'S1S', 10);
        $def = $this->registerPlayer('s1_d@example.com', 'S1D', 10);

        $this->placeCityAt($leader['city'], 430, 430);
        $this->placeCityAt($ally['city'], 431, 430);
        $this->placeCityAt($bystander['city'], 432, 430);
        $this->placeCityAt($def['city'], 434, 430); // dist from leader = 4 => 16s
        $this->placeCityAt($solo['city'], 436, 430); // dist from def = 2 => 8s
        $this->putInAlliance($leader['city'], [$ally['city'], $bystander['city']], 'S1W');

        foreach ([$leader['city'], $ally['city'], $solo['city']] as $c) {
            $this->grantTroops($c, 'infantry', 1, 300);
        }
        $this->grantTroops($def['city'], 'infantry', 3, 5000);

        // Open rally (launches 10:05:00, arrives 10:05:16).
        $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        // Solo arrives 8s BEFORE rally (10:05:08 vs 10:05:16).
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:05:00'));
        $this->actingAs($solo['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        // Also send an incoming solo attack from $def on $bystander that expires before war is opened.
        $this->actingAs($def['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => $bystander['city']->x,
            'to_y' => $bystander['city']->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 100]],
        ])->assertOk(); // dist 2 => 8s => arrives 10:05:08

        // Non-participating alliance member opens GET /api/v1/alliance/war!
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:06:00'));
        $war = $this->actingAs($bystander['user'], 'sanctum')->getJson('/api/v1/alliance/war')->assertOk();

        // Expired incoming attack on $bystander MUST be settled and NOT shown in incoming_attacks!
        $this->assertSame([], $war->json('incoming_attacks'));

        // Solo attack on $def MUST have been resolved BEFORE the rally on $def!
        $defReports = BattleReport::where('defender_city_id', $def['city']->id)->orderBy('id')->get();
        $this->assertCount(2, $defReports);
        $this->assertArrayNotHasKey('rally_id', $defReports[0]->input);
        $this->assertSame($rId, $defReports[1]->input['rally_id'] ?? null);

        Carbon::setTestNow();
    }

    public function test_stage1_present_rally_winner_has_report_mail_and_city_rules(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

        $leader = $this->registerPlayer('s1r_l@example.com', 'S1RL', 10);
        $ally = $this->registerPlayer('s1r_a@example.com', 'S1RA', 10);
        $bystander = $this->registerPlayer('s1r_b@example.com', 'S1RB', 10);
        $weakDef = $this->registerPlayer('s1r_wd@example.com', 'S1RWD', 10);
        $strongDef = $this->registerPlayer('s1r_sd@example.com', 'S1RSD', 10);

        $this->placeCityAt($leader['city'], 450, 450);
        $this->placeCityAt($ally['city'], 451, 450);
        $this->placeCityAt($bystander['city'], 452, 450);
        $this->placeCityAt($weakDef['city'], 454, 450);
        $this->placeCityAt($strongDef['city'], 455, 450);
        $this->putInAlliance($leader['city'], [$ally['city'], $bystander['city']], 'S1R');

        $this->grantTroops($leader['city'], 'infantry', 3, 500);
        $this->grantTroops($ally['city'], 'infantry', 3, 500);
        $this->grantTroops($weakDef['city'], 'infantry', 1, 20);
        $this->grantTroops($strongDef['city'], 'infantry', 5, 10000);

        // CityResource exposes rally rules from config.
        $cityJson = $this->actingAs($leader['user'], 'sanctum')->getJson('/api/v1/city')->assertOk();
        $this->assertSame([5, 10, 15], $cityJson->json('rules.rally_durations_minutes'));
        $this->assertSame(10, $cityJson->json('rules.rally_max_participants'));
        $this->assertSame(10, $cityJson->json('rules.rally_camp_energy_cost'));
        $this->assertSame(5, $cityJson->json('rules.pvp_max_palace_gap'));

        // 1. Victory rally (winner = attacker)
        $rWin = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $weakDef['city']->x,
            'to_y' => $weakDef['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 200]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rWin}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 200]],
        ])->assertOk();

        // 2. Defeat rally (winner = defender)
        $rLose = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $strongDef['city']->x,
            'to_y' => $strongDef['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 50]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rLose}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 50]],
        ])->assertOk();

        // 3. Cancelled rally (winner = null)
        $rCancel = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $weakDef['city']->x,
            'to_y' => $weakDef['city']->y,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 50]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($leader['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rCancel}/cancel")->assertOk();

        Carbon::setTestNow(now()->addMinutes(10));
        app(MarchService::class)->finishAllDue();

        $leaderWar = $this->actingAs($leader['user'], 'sanctum')->getJson('/api/v1/alliance/war')->assertOk();
        $bystanderWar = $this->actingAs($bystander['user'], 'sanctum')->getJson('/api/v1/alliance/war')->assertOk();

        $lHist = collect($leaderWar->json('history'))->keyBy('id');
        $bHist = collect($bystanderWar->json('history'))->keyBy('id');

        $this->assertSame('attacker', $lHist[$rWin]['winner']);
        $this->assertSame('defender', $lHist[$rLose]['winner']);
        $this->assertNull($lHist[$rCancel]['winner']);
        $this->assertTrue($lHist[$rWin]['has_report_mail']);
        $this->assertFalse($bHist[$rWin]['has_report_mail']);
        $this->assertArrayNotHasKey('reserve_total', $lHist[$rWin]);

        Carbon::setTestNow();
    }

    public function test_late_rally_launch_after_resource_settle_does_not_double_count_production(): void
    {
        $resources = app(\App\Game\Services\ResourceService::class);

        foreach ([60, 1800] as $delaySeconds) {
            Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));

            $leader = $this->registerPlayer("late_l_{$delaySeconds}@example.com", "LateL{$delaySeconds}", 10);
            $ally = $this->registerPlayer("late_a_{$delaySeconds}@example.com", "LateA{$delaySeconds}", 10);
            $def = $this->registerPlayer("late_d_{$delaySeconds}@example.com", "LateD{$delaySeconds}", 10);

            $this->placeCityAt($leader['city'], 450, 450 + ($delaySeconds === 60 ? 0 : 10));
            $this->placeCityAt($ally['city'], 451, 450 + ($delaySeconds === 60 ? 0 : 10));
            $this->placeCityAt($def['city'], 454, 450 + ($delaySeconds === 60 ? 0 : 10));
            $this->putInAlliance($leader['city'], [$ally['city']], $delaySeconds === 60 ? 'LT1' : 'LT2');

            $this->grantTroops($leader['city'], 'infantry', 1, 200);
            $this->grantTroops($ally['city'], 'infantry', 1, 200);

            // Give high wood rate and plenty of capacity so any double-count is obvious.
            \App\Models\CityResource::query()
                ->where('city_id', $leader['city']->id)
                ->where('resource', 'wood')
                ->update(['amount' => 10000, 'rate_per_hour' => 36000, 'capacity' => 500000, 'settled_at' => now()]);

            $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
                'target_type' => 'city',
                'to_x' => $def['city']->x,
                'to_y' => $def['city']->y,
                'duration_minutes' => 5, // launches_at = 10:05:00
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
            ])->assertCreated()->json('rally.id');

            $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
            ])->assertOk();

            // Advance to 10:05:00 + delaySeconds and settle resources BEFORE launchRally runs.
            $lateNow = Carbon::parse('2026-12-27 10:05:00')->addSeconds($delaySeconds);
            Carbon::setTestNow($lateNow);
            $resources->settle($leader['city'], $lateNow);

            $woodBeforeLaunch = (float) \App\Models\CityResource::query()
                ->where('city_id', $leader['city']->id)
                ->where('resource', 'wood')
                ->value('amount');
            $settledAtBefore = \App\Models\CityResource::query()
                ->where('city_id', $leader['city']->id)
                ->where('resource', 'wood')
                ->value('settled_at');

            // Launch rally late (recalculate is called with launches_at = 10:05:00 < lateNow).
            app(RallyService::class)->launchAllDueRallies($lateNow);

            // Check live resources immediately after late launch: ZERO extra wood, settled_at NOT rewound.
            $liveAfterLaunch = $resources->current($leader['city'], $lateNow)['wood']['amount'];
            $settledAtAfter = \App\Models\CityResource::query()
                ->where('city_id', $leader['city']->id)
                ->where('resource', 'wood')
                ->value('settled_at');

            $this->assertEqualsWithDelta($woodBeforeLaunch, $liveAfterLaunch, 0.01, "Delay {$delaySeconds}s double-counted wood");
            $this->assertSame((string) $settledAtBefore, (string) $settledAtAfter, "Delay {$delaySeconds}s rewound settled_at");
        }

        Carbon::setTestNow();
    }

    public function test_late_rally_launch_without_prior_settle_produces_exact_single_period(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 12:00:00'));
        $resources = app(\App\Game\Services\ResourceService::class);

        $leader = $this->registerPlayer('late_noset_l@example.com', 'LateNoSetL', 10);
        $ally = $this->registerPlayer('late_noset_a@example.com', 'LateNoSetA', 10);
        $def = $this->registerPlayer('late_noset_d@example.com', 'LateNoSetD', 10);

        $this->placeCityAt($leader['city'], 460, 460);
        $this->placeCityAt($ally['city'], 461, 460);
        $this->placeCityAt($def['city'], 464, 460);
        $this->putInAlliance($leader['city'], [$ally['city']], 'LNS');

        $this->grantTroops($leader['city'], 'infantry', 1, 200);
        $this->grantTroops($ally['city'], 'infantry', 1, 200);

        $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => $def['city']->x,
            'to_y' => $def['city']->y,
            'duration_minutes' => 5, // launches_at = 12:05:00
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertCreated()->json('rally.id');

        $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 100]],
        ])->assertOk();

        // Set known baseline below warehouse capacity at 12:00:00 without settling at 12:15:00.
        $resources->recalculate($leader['city'], Carbon::parse('2026-12-27 12:00:00'));
        \App\Models\CityResource::query()
            ->where('city_id', $leader['city']->id)
            ->where('resource', 'wood')
            ->update(['amount' => 1000, 'settled_at' => Carbon::parse('2026-12-27 12:00:00')]);
        $rowStart = \App\Models\CityResource::query()
            ->where('city_id', $leader['city']->id)
            ->where('resource', 'wood')
            ->firstOrFail();
        $startAmount = (float) $rowStart->amount;
        $woodRate = (float) $rowStart->rate_per_hour;

        // Jump 15 minutes (10 minutes past launches_at) with NO prior settle.
        $lateNow = Carbon::parse('2026-12-27 12:15:00');
        Carbon::setTestNow($lateNow);

        app(RallyService::class)->launchAllDueRallies($lateNow);

        // Total elapsed from 12:00:00 to 12:15:00 is 900s (0.25h) — should be counted ONCE!
        $expectedWood = $startAmount + ($woodRate * (900.0 / 3600.0));
        $actualWood = $resources->current($leader['city'], $lateNow)['wood']['amount'];

        $this->assertEqualsWithDelta($expectedWood, $actualWood, 0.5);

        Carbon::setTestNow();
    }

    public function test_refund_energy_with_past_timestamp_does_not_rewind_energy_at_or_duplicate_regen(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 14:00:00'));
        $emirSvc = app(\App\Game\Services\EmirService::class);

        $player = $this->registerPlayer('energy_rewind@example.com', 'EnergyRewind', 10);
        $city = $player['city'];

        // Spend 40 energy at 14:00:00 -> 60 energy, energy_at = 14:00:00.
        $emirSvc->spendEnergy($city, 40, Carbon::parse('2026-12-27 14:00:00'));

        // At 14:18:00 (+18 min = +3 regen ticks at 6 min/tick), spend 10 energy -> 60 + 3 - 10 = 53, energy_at = 14:18:00.
        $tNow = Carbon::parse('2026-12-27 14:18:00');
        Carbon::setTestNow($tNow);
        $emir = $emirSvc->spendEnergy($city, 10, $tNow);
        $this->assertSame(53, (int) $emir->energy);
        $this->assertSame('2026-12-27 14:18:00', $emir->energy_at->format('Y-m-d H:i:s'));

        // Refund 15 energy with a PAST timestamp (14:06:00 < 14:18:00).
        $emirAfter = $emirSvc->refundEnergy($city, 15, Carbon::parse('2026-12-27 14:06:00'));

        // Energy is 53 + 15 = 68, energy_at MUST NOT rewind before 14:18:00, and liveEnergy at 14:18:00 MUST stay 68!
        $this->assertSame(68, (int) $emirAfter->energy);
        $this->assertSame('2026-12-27 14:18:00', $emirAfter->energy_at->format('Y-m-d H:i:s'));
        $this->assertSame(68, $emirSvc->liveEnergy($emirAfter, $tNow));

        Carbon::setTestNow();
    }

    public function test_big_raider_camp_battle_mail_includes_full_player_rewards_and_empty_when_capped(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 16:00:00'));

        $leader = $this->registerPlayer('camp_mail_l@example.com', 'CampMailL', 15);
        $ally = $this->registerPlayer('camp_mail_a@example.com', 'CampMailA', 15);

        $this->placeCityAt($leader['city'], 470, 470);
        $this->placeCityAt($ally['city'], 471, 470);
        $this->putInAlliance($leader['city'], [$ally['city']], 'CML');

        // Strong T3 troops so they easily defeat a Lv 3 Big Raider Camp (45,000 T3).
        $this->grantTroops($leader['city'], 'infantry', 3, 40000);
        $this->grantTroops($ally['city'], 'infantry', 3, 40000);
        \App\Models\Building::updateOrCreate(
            ['city_id' => $leader['city']->id, 'type' => 'drill_ground'],
            ['level' => 20, 'plot' => 0],
        );
        \App\Models\Building::updateOrCreate(
            ['city_id' => $ally['city']->id, 'type' => 'drill_ground'],
            ['level' => 20, 'plot' => 0],
        );

        // Pre-cap $ally at daily_reward_cap = 5 for today; $leader has 0.
        $tz = $ally['city']->kingdom?->timezone ?? \App\Game\Config\GameConfig::map()['timezone'];
        $day = now()->copy()->timezone($tz)->format('Y-m-d');
        \App\Models\RallyDailyReward::create([
            'city_id' => $ally['city']->id,
            'day' => $day,
            'count' => (int) config('game.rally.big_raider_camp.daily_reward_cap', 5),
        ]);

        // Place a Level 3 Big Raider Camp (has resources, materials, gems, and xp).
        \App\Models\MapTile::updateOrCreate(
            ['kingdom_id' => $leader['city']->kingdom_id, 'x' => 473, 'y' => 470],
            [
                'type' => \App\Models\MapTile::TYPE_BIG_RAIDER_CAMP,
                'level' => 3,
                'expires_at' => now()->addHours(24),
            ],
        );

        $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => 473,
            'to_y' => 470,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 30000]],
        ])->assertCreated()->json('rally.id');

        $this->actingAs($ally['user'], 'sanctum')->postJson("/api/v1/alliance/rallies/{$rId}/join", [
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 30000]],
        ])->assertOk();

        Carbon::setTestNow(now()->addMinutes(10));
        app(MarchService::class)->finishAllDue();

        $expected = config('game.rally.big_raider_camp.rewards_by_level.3');

        $leaderMail = \App\Models\Mail::query()
            ->where('city_id', $leader['city']->id)
            ->where('category', 'battle')
            ->latest('id')
            ->firstOrFail();
        $allyMail = \App\Models\Mail::query()
            ->where('city_id', $ally['city']->id)
            ->where('category', 'battle')
            ->latest('id')
            ->firstOrFail();

        // Leader (uncapped): receives full resources, materials, gems, xp; reward_capped = false.
        // MySQL JSON columns reorder object keys canonically, so sort nested object keys before strict assertSame.
        $sortRecursive = static function (mixed $value) use (&$sortRecursive): mixed {
            if (! is_array($value)) {
                return $value;
            }
            if (! array_is_list($value)) {
                ksort($value);
            }
            foreach ($value as $k => $v) {
                $value[$k] = $sortRecursive($v);
            }

            return $value;
        };
        $lPart = $leaderMail->data['rally_participant'] ?? [];
        $this->assertFalse($lPart['reward_capped']);
        $this->assertSame($sortRecursive($expected['resources']), $sortRecursive($lPart['loot']));
        $this->assertSame($sortRecursive($expected['materials']), $sortRecursive($lPart['materials']));
        $this->assertSame($sortRecursive($expected['gems']), $sortRecursive($lPart['gems']));
        $this->assertSame((int) $expected['xp'], $lPart['xp']);

        // Ally (capped): empty resources, materials, gems, 0 xp; reward_capped = true.
        $aPart = $allyMail->data['rally_participant'] ?? [];
        $this->assertTrue($aPart['reward_capped']);
        $this->assertSame([], $aPart['loot']);
        $this->assertSame([], $aPart['materials']);
        $this->assertSame([], $aPart['gems']);
        $this->assertSame(0, $aPart['xp']);

        Carbon::setTestNow();
    }

    public function test_city_tells_a_waiting_ally_when_the_rally_sets_off(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        $leader = $this->registerPlayer('wait_l@example.com', 'WaitL', 10);
        $ally = $this->registerPlayer('wait_a@example.com', 'WaitA', 10);
        $def = $this->registerPlayer('wait_d@example.com', 'WaitD', 10);
        $this->placeCityAt($leader['city'], 450, 450);
        $this->placeCityAt($ally['city'], 451, 450);
        $this->placeCityAt($def['city'], 454, 450);
        $this->putInAlliance($leader['city'], [$ally['city']], 'WAT');
        $this->grantTroops($leader['city'], 'infantry', 1, 200);
        $this->grantTroops($ally['city'], 'infantry', 1, 200);
        $troops = [['type' => 'infantry', 'tier' => 1, 'count' => 100]];

        $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'city',
            'to_x' => 454,
            'to_y' => 450,
            'duration_minutes' => 5,
            'troops' => $troops,
        ])->assertCreated()->json('rally.id');
        $this->actingAs($ally['user'], 'sanctum')
            ->postJson("/api/v1/alliance/rallies/{$rId}/join", ['troops' => $troops])
            ->assertOk();

        // The ally's army is already there, one minute before the launch.
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:04:00'));
        $march = $this->actingAs($ally['user'], 'sanctum')->getJson('/api/v1/city')->assertOk()->json('data.marches.0')
            ?? $this->getJson('/api/v1/city')->json('marches.0');

        $this->assertSame('rally_waiting', $march['status']);
        $this->assertTrue(Carbon::parse($march['arrives_at'])->lt(now()));
        $this->assertSame('2026-12-27 10:05:00', Carbon::parse($march['rally_launches_at'])->utc()->format('Y-m-d H:i:s'));

        Carbon::setTestNow();
    }

    public function test_a_player_who_withdrew_can_join_the_same_rally_again_but_a_kicked_one_cannot(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        $leader = $this->registerPlayer('re_l@example.com', 'ReL', 10);
        $ally = $this->registerPlayer('re_a@example.com', 'ReA', 10);
        $this->placeCityAt($leader['city'], 460, 460);
        $this->placeCityAt($ally['city'], 461, 460);
        $this->putInAlliance($leader['city'], [$ally['city']], 'REJ');
        $this->grantTroops($leader['city'], 'infantry', 3, 500);
        $this->grantTroops($ally['city'], 'infantry', 3, 500);
        $this->spawnCamp($leader['city'], 462, 461);
        $energy = fn (): int => (int) $this->actingAs($ally['user'], 'sanctum')->getJson('/api/v1/city')->json('emir.energy');
        $energyBefore = $energy();

        $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => 462,
            'to_y' => 461,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 300]],
        ])->assertCreated()->json('rally.id');

        $join = fn (int $count) => $this->actingAs($ally['user'], 'sanctum')
            ->postJson("/api/v1/alliance/rallies/{$rId}/join", ['troops' => [['type' => 'infantry', 'tier' => 3, 'count' => $count]]]);
        $show = fn () => $this->actingAs($ally['user'], 'sanctum')->getJson("/api/v1/alliance/rallies/{$rId}")->assertOk();

        $join(200)->assertOk();
        $firstMarch = RallyParticipant::where('rally_id', $rId)->where('city_id', $ally['city']->id)->value('march_id');
        $join(50)->assertStatus(422)->assertJsonPath('code', 'already_joined');
        $this->postJson("/api/v1/alliance/rallies/{$rId}/withdraw")->assertOk();
        $this->assertSame($energyBefore, $energy());
        $show()->assertJsonPath('rally.can_join', true)->assertJsonPath('rally.min_participants', 2);

        // Back in while the first army is still on its way home: a new march, paid once more.
        $join(150)->assertOk();
        $this->assertSame($energyBefore - 10, $energy());
        $row = RallyParticipant::where('rally_id', $rId)->where('city_id', $ally['city']->id)->sole();
        $this->assertNotSame((int) $firstMarch, (int) $row->march_id);
        $this->assertSame(150, $row->troops_count);
        $this->assertNull($row->energy_refunded_at);
        $show()->assertJsonPath('rally.participants_count', 2)->assertJsonPath('rally.current_troops', 450);

        // The second withdrawal refunds the second payment, and only that one.
        $this->postJson("/api/v1/alliance/rallies/{$rId}/withdraw")->assertOk();
        $this->assertSame($energyBefore, $energy());
        $join(100)->assertOk();

        $this->actingAs($leader['user'], 'sanctum')
            ->postJson("/api/v1/alliance/rallies/{$rId}/kick/{$row->id}")->assertOk();
        $show()->assertJsonPath('rally.can_join', false);
        $join(100)->assertStatus(422)->assertJsonPath('code', 'kicked_from_rally');

        // Every soldier is home in the end: nothing lost, nothing doubled.
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:30:00'));
        $energy();
        $this->assertSame(500, (int) Troop::where('city_id', $ally['city']->id)->where('type', 'infantry')->where('tier', 3)->value('count'));

        Carbon::setTestNow();
    }

    public function test_a_player_who_rejoined_fights_with_the_second_army_only(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        $leader = $this->registerPlayer('rf_l@example.com', 'RfL', 10);
        $ally = $this->registerPlayer('rf_a@example.com', 'RfA', 10);
        $this->placeCityAt($leader['city'], 470, 470);
        $this->placeCityAt($ally['city'], 471, 470);
        $this->putInAlliance($leader['city'], [$ally['city']], 'RFT');
        $this->grantTroops($leader['city'], 'infantry', 3, 2000);
        $this->grantTroops($ally['city'], 'infantry', 3, 500);
        $this->setBuilding($leader['city'], 'drill_ground', 5);
        $this->spawnCamp($leader['city'], 472, 471);

        $rId = (int) $this->actingAs($leader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => 'big_raider_camp',
            'to_x' => 472,
            'to_y' => 471,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 2000]],
        ])->assertCreated()->json('rally.id');
        $this->actingAs($ally['user'], 'sanctum');
        $this->postJson("/api/v1/alliance/rallies/{$rId}/join", ['troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 200]]])->assertOk();
        $this->postJson("/api/v1/alliance/rallies/{$rId}/withdraw")->assertOk();
        $this->postJson("/api/v1/alliance/rallies/{$rId}/join", ['troops' => [['type' => 'infantry', 'tier' => 3, 'count' => 300]]])->assertOk();

        Carbon::setTestNow(Carbon::parse('2026-12-27 10:30:00'));
        $this->getJson('/api/v1/city')->assertOk();

        $this->assertSame('resolved', Rally::find($rId)->status);
        $input = BattleReport::find(Rally::find($rId)->battle_report_id)->input;
        $this->assertSame(2300, array_sum(array_column($input['troops'], 'count')));
        $troop = Troop::where('city_id', $ally['city']->id)->where('type', 'infantry')->where('tier', 3)->sole();
        $this->assertSame(500, $troop->count + $troop->wounded);

        Carbon::setTestNow();
    }
}
