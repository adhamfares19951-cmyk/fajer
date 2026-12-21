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

    private function createPlayer(string $email = 'bonuses@andalus.test'): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'محلل التعزيز',
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);

        return [$user, $user->currentCity()];
    }

    public function test_bonuses_endpoint_returns_per_source_breakdown_caps_and_matches_bonus_resolver(): void
    {
        [, $city] = $this->createPlayer();

        // Add construction_speed from research (masonry lv2) + equipped title (architect_of_zahra +4%).
        Research::create([
            'city_id' => $city->id,
            'tech_key' => 'masonry',
            'level' => 2,
        ]);

        PlayerTitle::create([
            'city_id' => $city->id,
            'title_key' => 'architect_of_zahra',
        ]);
        $city->update(['equipped_title' => 'architect_of_zahra']);

        $expectedTotal = app(BonusResolver::class)->forStat($city->fresh(), 'construction_speed');
        $this->assertGreaterThan(0.0, $expectedTotal);

        $res = $this->getJson('/api/v1/city/bonuses')
            ->assertOk()
            ->assertJsonPath('global_cap', 1);

        $row = collect($res->json('stats'))->firstWhere('stat', 'construction_speed');
        $this->assertNotNull($row);
        $this->assertEqualsWithDelta($expectedTotal, (float) $row['total'], 0.0001);

        $sources = collect($row['sources'])->keyBy('source');
        $this->assertTrue($sources->has('research'));
        $this->assertTrue($sources->has('titles'));
        $this->assertEqualsWithDelta(0.30, (float) $sources['research']['cap'], 0.0001);
        $this->assertEqualsWithDelta(0.10, (float) $sources['titles']['cap'], 0.0001);
    }

    public function test_city_payload_exposes_base_seconds_vs_boosted_seconds_for_buildings_and_research(): void
    {
        [, $city] = $this->createPlayer('times@andalus.test');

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
