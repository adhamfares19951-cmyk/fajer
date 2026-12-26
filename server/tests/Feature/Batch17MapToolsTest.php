<?php

namespace Tests\Feature;

use App\Game\Services\AccountDeletionService;
use App\Models\Kingdom;
use App\Models\MapFavorite;
use App\Models\MapTile;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Batch17MapToolsTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $email = 'map17@andalus.test', int $x = 200, int $y = 200): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $tag = substr(md5($email), 0, 6);
        $this->postJson('/api/v1/auth/register', [
            'name' => "أمير {$tag}",
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-'.md5($email),
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $city = $user->currentCity();
        $city->update(['x' => $x, 'y' => $y]);

        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1],
            ['count' => 100, 'wounded' => 0],
        );

        Sanctum::actingAs($user);

        return [$user, $city->fresh()];
    }

    public function test_map_search_orders_by_distance_filters_level_resource_kingdom_remaining_and_limit(): void
    {
        [, $city] = $this->createPlayer('search@andalus.test', 200, 200);

        $otherKingdom = Kingdom::create([
            'slug' => 'granada',
            'name' => 'غرناطة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        // Clear any starter tiles in kingdom so our assertions are deterministic.
        MapTile::where('kingdom_id', $city->kingdom_id)->whereIn('type', ['resource', 'enemy'])->delete();

        // Farther wheat level 2
        MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => 210, 'y' => 200, 'type' => 'resource', 'level' => 2, 'remaining' => 1000,
            'data' => ['resource' => 'wheat'],
        ]);
        // Closer wheat level 2
        MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => 203, 'y' => 200, 'type' => 'resource', 'level' => 2, 'remaining' => 800,
            'data' => ['resource' => 'wheat'],
        ]);
        // Depleted wheat level 2 (must be excluded)
        MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => 201, 'y' => 200, 'type' => 'resource', 'level' => 2, 'remaining' => 0,
            'data' => ['resource' => 'wheat'],
        ]);
        // Wood level 2 (excluded when resource=wheat)
        MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => 202, 'y' => 200, 'type' => 'resource', 'level' => 2, 'remaining' => 900,
            'data' => ['resource' => 'wood'],
        ]);
        // Wheat level 3 (excluded for level=2)
        MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => 200, 'y' => 201, 'type' => 'resource', 'level' => 3, 'remaining' => 1200,
            'data' => ['resource' => 'wheat'],
        ]);
        // Wheat level 2 in another kingdom (must be excluded)
        MapTile::create([
            'kingdom_id' => $otherKingdom->id,
            'x' => 200, 'y' => 201, 'type' => 'resource', 'level' => 2, 'remaining' => 1000,
            'data' => ['resource' => 'wheat'],
        ]);

        $res = $this->getJson('/api/v1/map/search?type=resource&level=2&resource=wheat')
            ->assertOk();

        $res->assertJsonCount(2, 'results')
            ->assertJsonPath('results.0.x', 203)
            ->assertJsonPath('results.0.subtype', 'wheat')
            ->assertJsonPath('results.0.remaining', 800)
            ->assertJsonPath('results.1.x', 210);

        // No matching enemy level 9 -> empty list.
        $this->getJson('/api/v1/map/search?type=enemy&level=9')
            ->assertOk()
            ->assertJsonCount(0, 'results');

        // Respect search_results_limit (10).
        for ($i = 1; $i <= 14; $i++) {
            MapTile::create([
                'kingdom_id' => $city->kingdom_id,
                'x' => 200 + $i, 'y' => 205, 'type' => 'enemy', 'level' => 4,
                'data' => ['enemy_key' => 'bandits'],
            ]);
        }

        $enemyRes = $this->getJson('/api/v1/map/search?type=enemy&level=4')->assertOk();
        $enemyRes->assertJsonCount(10, 'results')
            ->assertJsonPath('results.0.x', 201)
            ->assertJsonPath('results.0.subtype', 'bandits');
    }

    public function test_map_favorites_crud_limit_duplicate_bounds_isolation_and_account_deletion(): void
    {
        [$userA, $cityA] = $this->createPlayer('fav_a@andalus.test', 210, 210);
        [$userB] = $this->createPlayer('fav_b@andalus.test', 220, 220);

        Sanctum::actingAs($userA);

        // Out-of-bounds rejected.
        $this->postJson('/api/v1/map/favorites', ['x' => 500, 'y' => 10])
            ->assertStatus(422)
            ->assertJsonPath('code', 'out_of_bounds');
        $this->postJson('/api/v1/map/favorites', ['x' => -1, 'y' => 10])
            ->assertStatus(422)
            ->assertJsonPath('code', 'out_of_bounds');

        // Add 10 favorites.
        $firstId = null;
        for ($i = 1; $i <= 10; $i++) {
            $r = $this->postJson('/api/v1/map/favorites', [
                'x' => 100 + $i,
                'y' => 100,
                'label' => "موقع {$i}",
            ])->assertOk();
            if ($i === 1) {
                $firstId = (int) $r->json('favorite.id');
            }
        }

        // Duplicate coords update label without exceeding cap.
        $this->postJson('/api/v1/map/favorites', [
            'x' => 101,
            'y' => 100,
            'label' => 'منجم قريب',
        ])->assertOk()
            ->assertJsonPath('favorite.id', $firstId)
            ->assertJsonPath('favorite.label', 'منجم قريب')
            ->assertJsonCount(10, 'favorites');

        // 11th distinct favorite fails with favorites_full.
        $this->postJson('/api/v1/map/favorites', [
            'x' => 150,
            'y' => 150,
            'label' => 'زائد',
        ])->assertStatus(422)->assertJsonPath('code', 'favorites_full');

        // Another player cannot delete userA's favorite -> 404.
        Sanctum::actingAs($userB);
        $this->deleteJson("/api/v1/map/favorites/{$firstId}")->assertNotFound();

        // Owner deletes favorite cleanly.
        Sanctum::actingAs($userA);
        $this->deleteJson("/api/v1/map/favorites/{$firstId}")
            ->assertOk()
            ->assertJsonCount(9, 'favorites');

        // Account deletion removes remaining map_favorites.
        app(AccountDeletionService::class)->deleteUser($userA);
        $this->assertSame(0, MapFavorite::where('city_id', $cityA->id)->count());
    }

    public function test_preview_returns_power_and_difficulty_only_for_attack_pve(): void
    {
        [, $city] = $this->createPlayer('pve_prev@andalus.test', 200, 200);

        $enemyTile = MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => 202, 'y' => 200, 'type' => 'enemy', 'level' => 1,
            'data' => ['enemy_key' => 'bandits'],
        ]);

        // Easy: 50 T1 infantry vs level 1 bandits (12 T1) -> ratio > 1.3
        $easy = $this->postJson('/api/v1/map/march/preview', [
            'to_x' => $enemyTile->x,
            'to_y' => $enemyTile->y,
            'purpose' => 'attack_pve',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk();
        $easy->assertJsonPath('difficulty', 'easy');
        $this->assertGreaterThan(0, (int) $easy->json('your_power'));
        $this->assertGreaterThan(0, (int) $easy->json('recommended_power'));

        // Hard: 3 T1 infantry vs level 1 bandits (12 T1) -> ratio < 0.8
        $this->postJson('/api/v1/map/march/preview', [
            'to_x' => $enemyTile->x,
            'to_y' => $enemyTile->y,
            'purpose' => 'attack_pve',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 3]],
        ])->assertOk()->assertJsonPath('difficulty', 'hard');

        // Gather & attack_city must NOT include power or difficulty fields.
        $gather = $this->postJson('/api/v1/map/march/preview', [
            'to_x' => 203,
            'to_y' => 200,
            'purpose' => 'gather',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
        ])->assertOk();
        $gather->assertJsonMissing(['your_power', 'recommended_power', 'difficulty']);

        $pvp = $this->postJson('/api/v1/map/march/preview', [
            'to_x' => 204,
            'to_y' => 200,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
        ])->assertOk();
        $pvp->assertJsonMissing(['your_power', 'recommended_power', 'difficulty']);
    }
}
