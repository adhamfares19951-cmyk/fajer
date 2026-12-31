<?php

namespace Tests\Feature;

use App\Game\Services\AllianceService;
use App\Models\Alliance;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\Rally;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Tests\TestCase;

class IncomingAttackAlertTest extends TestCase
{
    use RefreshDatabase;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    /** @return array{user: User, city: City} */
    private function registerPlayer(string $email, string $name, int $palaceLevel = 6): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba-1',
            'name' => 'قرطبة 1',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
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

        return ['user' => $user, 'city' => $city->fresh()];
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

    private function putInAlliance(City $leader, array $members, string $tag): Alliance
    {
        $alliance = app(AllianceService::class)->create($leader, "Alliance {$tag}", $tag, 'falcon');
        foreach ($members as $m) {
            app(AllianceService::class)->join($m, $alliance);
        }

        return $alliance->fresh();
    }

    private function setBuilding(City $city, string $type, int $level): void
    {
        Building::updateOrCreate(
            ['city_id' => $city->id, 'type' => $type, 'plot' => 0],
            ['level' => $level],
        );
    }

    public function test_solo_player_without_alliance_receives_incoming_attacks_in_city_resource_without_extra_attacker_info(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));

        $attacker = $this->registerPlayer('atk-solo@example.com', 'Attacker', 8);
        $defender = $this->registerPlayer('def-solo@example.com', 'SoloDefender', 8);
        $this->placeCityAt($attacker['city'], 100, 100);
        $this->placeCityAt($defender['city'], 110, 100);
        $this->grantTroops($attacker['city'], 'infantry', 1, 500);

        $this->actingAs($attacker['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 110,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'formation' => 'spearhead',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();

        $res = $this->actingAs($defender['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk();

        $incoming = $res->json('incoming_attacks');
        $this->assertCount(1, $incoming);
        $this->assertSame('solo', $incoming[0]['kind']);
        $this->assertSame('Attacker City', $incoming[0]['attacker_name']);
        $this->assertSame($defender['city']->id, $incoming[0]['target_city_id']);
        $this->assertSame('SoloDefender City', $incoming[0]['target_city_name']);
        $this->assertSame(110, $incoming[0]['target_x']);
        $this->assertSame(100, $incoming[0]['target_y']);
        $this->assertFalse($incoming[0]['can_reinforce']);
        $this->assertNotEmpty($incoming[0]['arrives_at']);

        // Never reveals attacker's troops, formation, hero, or power.
        $this->assertArrayNotHasKey('troops', $incoming[0]);
        $this->assertArrayNotHasKey('troops_count', $incoming[0]);
        $this->assertArrayNotHasKey('formation', $incoming[0]);
        $this->assertArrayNotHasKey('hero_id', $incoming[0]);
        $this->assertArrayNotHasKey('hero_key', $incoming[0]);
        $this->assertSame(0, $res->json('badges.alliance_incoming_attacks'));
    }

    public function test_allied_player_under_attack_gets_own_incoming_attacks_and_ally_gets_war_badge_not_own_banner(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));

        $attacker = $this->registerPlayer('atk-ally@example.com', 'Raider', 8);
        $defTarget = $this->registerPlayer('def-target@example.com', 'TargetAlly', 8);
        $defMate = $this->registerPlayer('def-mate@example.com', 'MateAlly', 8);
        $this->placeCityAt($attacker['city'], 100, 100);
        $this->placeCityAt($defTarget['city'], 110, 100);
        $this->placeCityAt($defMate['city'], 115, 100);
        $this->grantTroops($attacker['city'], 'infantry', 1, 500);
        $this->putInAlliance($defTarget['city'], [$defMate['city']], 'DEF');

        $this->actingAs($attacker['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 110,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();

        // Target city sees the attack in its own incoming_attacks and war badge.
        $targetCityRes = $this->actingAs($defTarget['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk();
        $this->assertCount(1, $targetCityRes->json('incoming_attacks'));
        $this->assertSame('solo', $targetCityRes->json('incoming_attacks.0.kind'));
        $this->assertSame(1, $targetCityRes->json('badges.alliance_incoming_attacks'));

        // Alliance mate does NOT get the attack in its own CityResource.incoming_attacks (so red banner stays hidden),
        // but DOES get the red badge count for the War Hall button and sees it in War Hall Defense tab.
        $mateCityRes = $this->actingAs($defMate['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk();
        $this->assertCount(0, $mateCityRes->json('incoming_attacks'));
        $this->assertSame(1, $mateCityRes->json('badges.alliance_incoming_attacks'));

        $warRes = $this->actingAs($defMate['user'], 'sanctum')
            ->getJson('/api/v1/alliance/war')
            ->assertOk();
        $this->assertCount(1, $warRes->json('incoming_attacks'));
        $this->assertSame('TargetAlly City', $warRes->json('incoming_attacks.0.target_city_name'));
        $this->assertTrue($warRes->json('incoming_attacks.0.can_reinforce'));
    }

    public function test_enemy_rally_appears_for_both_solo_and_allied_defender_and_disappears_when_cancelled(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));

        $rallyLeader = $this->registerPlayer('rleader@example.com', 'RallyLeader', 8);
        $rallyMate = $this->registerPlayer('rmate@example.com', 'RallyMate', 8);
        $soloDefender = $this->registerPlayer('solo-def@example.com', 'SoloVictim', 8);

        $this->placeCityAt($rallyLeader['city'], 100, 100);
        $this->placeCityAt($rallyMate['city'], 101, 100);
        $this->placeCityAt($soloDefender['city'], 108, 100);
        $this->setBuilding($rallyLeader['city'], 'drill_ground', 2);
        $this->grantTroops($rallyLeader['city'], 'infantry', 1, 500);
        $this->putInAlliance($rallyLeader['city'], [$rallyMate['city']], 'ATK');

        $openRes = $this->actingAs($rallyLeader['user'], 'sanctum')->postJson('/api/v1/alliance/rallies', [
            'target_type' => Rally::TARGET_CITY,
            'to_x' => 108,
            'to_y' => 100,
            'duration_minutes' => 5,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertCreated();
        $rallyId = (int) $openRes->json('rally.id');

        // Solo defender (no alliance) sees enemy rally in CityResource.incoming_attacks.
        $cityRes = $this->actingAs($soloDefender['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk();
        $this->assertCount(1, $cityRes->json('incoming_attacks'));
        $this->assertSame('rally', $cityRes->json('incoming_attacks.0.kind'));
        $this->assertSame($rallyId, $cityRes->json('incoming_attacks.0.rally_id'));
        $this->assertSame('gathering', $cityRes->json('incoming_attacks.0.status'));
        $this->assertSame('ATK', $cityRes->json('incoming_attacks.0.attacker_alliance_tag'));
        $this->assertFalse($cityRes->json('incoming_attacks.0.can_reinforce'));

        // Leader cancels the rally -> immediately disappears from defender's CityResource.incoming_attacks.
        $this->actingAs($rallyLeader['user'], 'sanctum')
            ->postJson("/api/v1/alliance/rallies/{$rallyId}/cancel")
            ->assertOk();

        $afterCancel = $this->actingAs($soloDefender['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk();
        $this->assertCount(0, $afterCancel->json('incoming_attacks'));
    }

    public function test_recalled_or_arrived_solo_attack_disappears_from_city_incoming_attacks(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));

        $attacker = $this->registerPlayer('atk-rec@example.com', 'Recaller', 8);
        $defender = $this->registerPlayer('def-rec@example.com', 'DefenderRec', 8);
        $this->placeCityAt($attacker['city'], 100, 100);
        $this->placeCityAt($defender['city'], 112, 100);
        $this->grantTroops($attacker['city'], 'infantry', 1, 1000);

        // Attack #1: recalled before arrival.
        $m1 = $this->actingAs($attacker['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 112,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();
        $marchId1 = (int) $m1->json('marches.0.id');

        $this->actingAs($defender['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk()
            ->assertJsonCount(1, 'incoming_attacks');

        $this->actingAs($attacker['user'], 'sanctum')
            ->postJson("/api/v1/map/march/{$marchId1}/recall")
            ->assertOk();

        $this->actingAs($defender['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk()
            ->assertJsonCount(0, 'incoming_attacks');

        // Advance time so the recalled march returns and frees the march slot.
        Carbon::setTestNow(Carbon::now()->addMinutes(5));

        // Attack #2: arrives and resolves -> disappears on city fetch.
        $m2 = $this->actingAs($attacker['user'], 'sanctum')->postJson('/api/v1/map/march', [
            'to_x' => 112,
            'to_y' => 100,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 200]],
        ])->assertOk();

        $activeMarch = collect($m2->json('marches'))->firstWhere('status', 'marching');
        $this->assertNotNull($activeMarch);
        $arrivesAt = Carbon::parse($activeMarch['arrives_at']);
        $this->actingAs($defender['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk()
            ->assertJsonCount(1, 'incoming_attacks');

        Carbon::setTestNow($arrivesAt->copy()->addSecond());

        $this->actingAs($defender['user'], 'sanctum')
            ->getJson('/api/v1/city')
            ->assertOk()
            ->assertJsonCount(0, 'incoming_attacks');
    }
}
