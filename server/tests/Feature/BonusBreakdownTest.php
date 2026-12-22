<?php

namespace Tests\Feature;

use App\Game\Services\BonusResolver;
use App\Models\Kingdom;
use App\Models\PlayerTitle;
use App\Models\Research;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class BonusBreakdownTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $name = 'محلل التعزيز', string $email = 'bonuses@andalus.test', bool $actingAs = true): array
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
        if ($actingAs) {
            Sanctum::actingAs($user);
        }

        return [$user, $user->currentCity()];
    }

    public function test_bonuses_endpoint_requires_authentication(): void
    {
        $this->getJson('/api/v1/city/bonuses')->assertStatus(401);
    }

    public function test_bonuses_endpoint_returns_per_source_breakdown_caps_and_matches_bonus_resolver(): void
    {
        [, $city] = $this->createPlayer();

        // `architecture` grants +0.05 construction_speed per level (lv2 = +0.10).
        Research::create([
            'city_id' => $city->id,
            'tech_key' => 'architecture',
            'level' => 2,
        ]);

        // Equipped title `architect_of_zahra` grants +0.04 construction_speed.
        PlayerTitle::create([
            'city_id' => $city->id,
            'title_key' => 'architect_of_zahra',
        ]);
        $city->update(['equipped_title' => 'architect_of_zahra']);

        $expectedTotal = app(BonusResolver::class)->forStat($city->fresh(), 'construction_speed');
        $this->assertEqualsWithDelta(0.14, $expectedTotal, 0.0001);

        $res = $this->getJson('/api/v1/city/bonuses')
            ->assertOk()
            ->assertJsonPath('global_cap', 1);

        $row = collect($res->json('stats'))->firstWhere('stat', 'construction_speed');
        $this->assertNotNull($row);
        $this->assertEqualsWithDelta($expectedTotal, (float) $row['total'], 0.0001);

        $sources = collect($row['sources'])->keyBy('source');
        $this->assertTrue($sources->has('research'));
        $this->assertTrue($sources->has('titles'));
        $this->assertEqualsWithDelta(0.10, (float) $sources['research']['effective'], 0.0001);
        $this->assertEqualsWithDelta(0.04, (float) $sources['titles']['effective'], 0.0001);
        $this->assertEqualsWithDelta(0.30, (float) $sources['research']['cap'], 0.0001);
        $this->assertEqualsWithDelta(0.10, (float) $sources['titles']['cap'], 0.0001);

        // Sum of effective sources (clamped to global_cap) equals BonusResolver::forStat().
        $sumEffective = min((float) $row['global_cap'], collect($row['sources'])->sum('effective'));
        $this->assertEqualsWithDelta($expectedTotal, $sumEffective, 0.0001);
    }

    public function test_second_player_cannot_see_first_players_bonuses(): void
    {
        [, $cityA] = $this->createPlayer('اللاعب الأول', 'player_a@andalus.test', actingAs: false);
        Research::create(['city_id' => $cityA->id, 'tech_key' => 'architecture', 'level' => 3]);

        [$userB] = $this->createPlayer('اللاعب الثاني', 'player_b@andalus.test', actingAs: true);
        Sanctum::actingAs($userB);

        $res = $this->getJson('/api/v1/city/bonuses')->assertOk();
        $row = collect($res->json('stats'))->firstWhere('stat', 'construction_speed');
        $this->assertNull($row);
    }

    public function test_city_payload_exposes_base_seconds_vs_boosted_seconds_for_buildings_and_research(): void
    {
        [, $city] = $this->createPlayer('مقارن الوقت', 'times@andalus.test');

        // Equip architect_of_zahra (+4% construction_speed) so boosted building seconds < base_seconds.
        PlayerTitle::create(['city_id' => $city->id, 'title_key' => 'architect_of_zahra']);
        $city->update(['equipped_title' => 'architect_of_zahra']);

        $res = $this->getJson('/api/v1/city')->assertOk();

        $palace = collect($res->json('buildings'))->firstWhere('type', 'palace');
        $this->assertNotNull($palace['next']['base_seconds']);
        $this->assertLessThan($palace['next']['base_seconds'], $palace['next']['seconds']);

        $firstTech = collect($res->json('research.techs'))->first();
        $this->assertNotNull($firstTech['next']['base_seconds']);
        $this->assertLessThanOrEqual($firstTech['next']['base_seconds'], $firstTech['next']['seconds']);
    }
}
