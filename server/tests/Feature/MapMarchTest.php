<?php

namespace Tests\Feature;

use App\Game\Services\EmirService;
use App\Models\BattleReport;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\March;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class MapMarchTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $email = 'emir@andalus.test', int $gold = 1000): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'al-andalus-1',
            'name' => 'Al-Andalus 1',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => explode('@', $email)[0],
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $user->wallet()->update(['gold' => $gold]);
        $city = $user->currentCity();

        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1],
            ['count' => 2000, 'wounded' => 0],
        );

        return [$user, $city];
    }

    public function test_chunk_lazily_populates_tiles_around_city(): void
    {
        [$user, $city] = $this->createPlayer();
        Sanctum::actingAs($user);

        $res = $this->getJson('/api/v1/map/chunk')->assertOk();

        $res->assertJsonStructure([
            'center_x',
            'center_y',
            'radius',
            'region',
            'tiles',
            'marches',
        ]);

        $tiles = $res->json('tiles');
        $this->assertGreaterThanOrEqual(16, count($tiles));
        $this->assertTrue(collect($tiles)->contains(fn ($t) => $t['type'] === 'city' && ($t['city']['is_mine'] ?? false)));
    }

    public function test_new_targets_keep_an_empty_square_around_them(): void
    {
        [$user, $city] = $this->createPlayer();
        Sanctum::actingAs($user);

        // Neighbouring views fill up one after the other as the player pans.
        foreach ([0, 5, 10] as $dx) {
            $this->getJson('/api/v1/map/chunk?x='.($city->x + $dx).'&y='.$city->y)->assertOk();
        }

        $spots = MapTile::query()->get(['x', 'y'])->all();
        $this->assertGreaterThanOrEqual(17, count($spots));
        foreach ($spots as $i => $a) {
            foreach (array_slice($spots, $i + 1) as $b) {
                $this->assertGreaterThan(1, max(abs($a->x - $b->x), abs($a->y - $b->y)));
            }
        }
    }

    public function test_energy_regenerates_lazily_and_is_spent_on_pve_march(): void
    {
        [$user, $city] = $this->createPlayer();
        Sanctum::actingAs($user);

        $emir = $city->emir;
        $emir->energy = 50;
        $emir->energy_at = now()->subMinutes(18); // +3 energy (1 per 6 min)
        $emir->save();

        $live = app(EmirService::class)->liveEnergy($emir->fresh());
        $this->assertSame(53, $live);

        // Place a themed enemy right next to the city.
        $enemyTile = MapTile::updateOrCreate(
            ['kingdom_id' => $city->kingdom_id, 'x' => $city->x + 1, 'y' => $city->y],
            ['type' => 'enemy', 'level' => 1, 'remaining' => null, 'data' => ['enemy_key' => 'mountain_raiders']],
        );

        $res = $this->postJson('/api/v1/map/march', [
            'to_x' => $enemyTile->x,
            'to_y' => $enemyTile->y,
            'purpose' => 'attack_pve',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 1200]],
        ])->assertOk();

        // 53 - 10 = 43
        $this->assertSame(43, $res->json('emir.energy'));
        $this->assertCount(1, $res->json('marches'));

        // Fast-forward arrival and return via game:finish-actions.
        $march = March::firstOrFail();
        Carbon::setTestNow($march->arrives_at->copy()->addSecond());
        $this->artisan('game:finish-actions')->assertSuccessful();

        $march->refresh();
        $this->assertSame(March::STATUS_RETURNING, $march->status);
        $this->assertNotNull($march->battle_report_id);
        $this->assertDatabaseHas('battle_reports', ['id' => $march->battle_report_id, 'mode' => 'pve', 'winner' => 'attacker']);

        Carbon::setTestNow($march->returns_at->copy()->addSecond());
        $this->artisan('game:finish-actions')->assertSuccessful();

        $march->refresh();
        $this->assertSame(March::STATUS_DONE, $march->status);
        $this->assertGreaterThan(0, $city->emir->fresh()->xp);
        $this->assertGreaterThan(0, $city->materials()->sum('quantity'));

        Carbon::setTestNow();
    }

    public function test_gather_march_collects_resources_and_returns_troops(): void
    {
        [$user, $city] = $this->createPlayer();
        Sanctum::actingAs($user);

        $node = MapTile::updateOrCreate(
            ['kingdom_id' => $city->kingdom_id, 'x' => $city->x, 'y' => $city->y + 1],
            ['type' => 'resource', 'level' => 2, 'remaining' => 5000, 'data' => ['resource' => 'stone']],
        );

        $stoneBefore = (int) $city->resources()->where('resource', 'stone')->value('amount');

        $this->postJson('/api/v1/map/march', [
            'to_x' => $node->x,
            'to_y' => $node->y,
            'purpose' => 'gather',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 400]],
        ])->assertOk();

        // Troops left city.
        $this->assertSame(1600, (int) $city->troops()->where('type', 'infantry')->value('count'));

        $march = March::firstOrFail();
        Carbon::setTestNow($march->arrives_at->copy()->addSecond());
        $this->getJson('/api/v1/city')->assertOk();

        $march->refresh();
        $this->assertSame(March::STATUS_RETURNING, $march->status);
        // 400 troops * 2.5 load = 1000 stone gathered.
        $this->assertSame(1000, $march->loot['resources']['stone']);

        Carbon::setTestNow($march->returns_at->copy()->addSecond());
        $this->getJson('/api/v1/city')->assertOk();

        $this->assertSame(2000, (int) $city->troops()->where('type', 'infantry')->value('count'));
        $stoneAfter = (int) $city->resources()->where('resource', 'stone')->value('amount');
        $this->assertGreaterThanOrEqual($stoneBefore + 1000, $stoneAfter);

        Carbon::setTestNow();
    }

    public function test_shield_blocks_pvp_and_scout_drops_scouter_shield(): void
    {
        [$u1, $c1] = $this->createPlayer('player1@andalus.test', 1000);
        [$u2, $c2] = $this->createPlayer('player2@andalus.test', 1000);

        // Give both cities shields via API.
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/city/shield', ['tier' => '8h'])->assertOk();
        $this->assertTrue($c1->fresh()->hasShield());

        Sanctum::actingAs($u2);
        $this->postJson('/api/v1/city/shield', ['tier' => '8h'])->assertOk();
        $this->assertTrue($c2->fresh()->hasShield());

        // Player 1 tries to attack shielded Player 2 -> rejected.
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/map/march', [
            'to_x' => $c2->x,
            'to_y' => $c2->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertStatus(422)->assertJsonPath('code', 'target_shielded');

        // Remove Player 2's shield; Player 1 scouts -> succeeds and drops Player 1's own shield.
        $c2->refresh();
        $c2->shield_until = null;
        $c2->save();
        $c2Tile = MapTile::where('owner_city_id', $c2->id)->firstOrFail();

        $scoutRes = $this->postJson('/api/v1/map/scout', ['tile_id' => $c2Tile->id])->assertOk();
        $this->assertSame($c2->name, $scoutRes->json('scout.city_name'));
        $this->assertFalse($c1->fresh()->hasShield());

        // Player 1 attacks Player 2 -> battle resolves & report is saved.
        $this->postJson('/api/v1/map/march', [
            'to_x' => $c2->x,
            'to_y' => $c2->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 180]],
        ])->assertOk();

        $march = March::firstOrFail();
        Carbon::setTestNow($march->arrives_at->copy()->addSecond());
        $this->artisan('game:finish-actions')->assertSuccessful();

        $this->assertDatabaseHas('battle_reports', [
            'attacker_city_id' => $c1->id,
            'defender_city_id' => $c2->id,
            'mode' => 'pvp',
        ]);

        Carbon::setTestNow();
    }

    public function test_newbie_shield_is_automatic_and_drops_at_palace_level_6(): void
    {
        [$user, $city] = $this->createPlayer('newbie@andalus.test', 1000);
        Sanctum::actingAs($user);

        // New player starts with a 72h newbie shield automatically.
        $this->assertTrue($city->fresh()->hasShield());
        $this->assertTrue((bool) $city->fresh()->newbie_shield);

        // Upgrade palace from 5 to 6 -> newbie shield drops automatically.
        $palace = $city->buildings()->where('type', 'palace')->firstOrFail();
        $palace->update(['level' => 5]);
        $city->update(['palace_level' => 5]);
        foreach (['wheat', 'wood', 'stone', 'dinar'] as $r) {
            $city->resources()->where('resource', $r)->update(['amount' => 100000]);
        }

        $this->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")->assertOk();
        $action = $city->timedActions()->firstOrFail();

        Carbon::setTestNow($action->finishes_at->copy()->addSecond());
        $this->getJson('/api/v1/city')->assertOk();

        $city->refresh();
        $this->assertSame(6, $city->palace_level);
        $this->assertFalse($city->hasShield());
        $this->assertFalse((bool) $city->newbie_shield);

        Carbon::setTestNow();
    }

    public function test_warehouse_protection_loot_cap_and_simultaneous_marches_do_not_double_loot(): void
    {
        [$u1, $a1] = $this->createPlayer('atk1@andalus.test', 1000);
        [$u2, $a2] = $this->createPlayer('atk2@andalus.test', 1000);
        [$u3, $def] = $this->createPlayer('defender@andalus.test', 1000);

        // Drop shields & clear defender troops so both attackers win without triggering auto-shield.
        foreach ([$a1, $a2, $def] as $c) {
            $c->refresh();
            $c->shield_until = null;
            $c->newbie_shield = false;
            $c->save();
        }
        $def->troops()->update(['count' => 0]);

        // Defender has Warehouse Lv 2 (capacity 200,000) -> Batch 22a protected per resource = 10% = 20,000.
        $def->buildings()->updateOrCreate(['type' => 'warehouse', 'plot' => 0], ['level' => 2]);
        // Set defender wheat to 22,000 (2,000 lootable), others to 19,000 (below 20,000 protected -> 0 lootable).
        $def->resources()->where('resource', 'wheat')->update(['amount' => 22000, 'rate_per_hour' => 0]);
        $def->resources()->whereIn('resource', ['wood', 'stone', 'dinar'])->update(['amount' => 19000, 'rate_per_hour' => 0]);

        // Both attackers dispatch at the defender; align arrives_at to the EXACT same second.
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/map/march', [
            'to_x' => $def->x,
            'to_y' => $def->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 1000]],
        ])->assertOk();

        Sanctum::actingAs($u2);
        $this->postJson('/api/v1/map/march', [
            'to_x' => $def->x,
            'to_y' => $def->y,
            'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 1000]],
        ])->assertOk();

        $sameMoment = now()->addSeconds(30);
        March::query()->update(['arrives_at' => $sameMoment]);

        Carbon::setTestNow($sameMoment->copy()->addSecond());
        $this->artisan('game:finish-actions')->assertSuccessful();

        $marches = March::query()->orderBy('id')->get();
        $loot1 = $marches[0]->loot['resources'] ?? [];
        $loot2 = $marches[1]->loot['resources'] ?? [];

        // Protected resources (wood/stone/dinar at 19,000 <= 20,000) must NOT be looted at all.
        $this->assertArrayNotHasKey('wood', $loot1);
        $this->assertArrayNotHasKey('stone', $loot1);
        $this->assertArrayNotHasKey('dinar', $loot1);

        // First march loots 25% of (22,000 - 20,000) = 500 wheat.
        $this->assertSame(500, $loot1['wheat']);
        // Second march sees remaining 21,500 -> 25% of (21,500 - 20,000) = 375 wheat (no double looting!).
        $this->assertSame(375, $loot2['wheat']);
        $this->assertSame(21125, (int) $def->resources()->where('resource', 'wheat')->value('amount'));

        Carbon::setTestNow();
    }

    public function test_battle_reports_show_the_result_from_the_readers_side(): void
    {
        [$u1, $attacker] = $this->createPlayer('raider@andalus.test');
        [$u2, $defender] = $this->createPlayer('keeper@andalus.test');

        foreach (['defender', 'attacker', 'draw'] as $winner) {
            BattleReport::create([
                'attacker_city_id' => $attacker->id,
                'defender_city_id' => $defender->id,
                'mode' => 'pvp',
                'target_label' => $defender->name,
                'seed' => 1,
                'winner' => $winner,
                'input' => [],
                'result' => ['attacker' => [], 'defender' => [], 'loot' => $winner === 'attacker' ? ['wheat' => 500] : []],
                'round_log' => [],
            ]);
        }

        // Newest first: draw, attacker won, defender won.
        Sanctum::actingAs($u2);
        $mine = $this->getJson('/api/v1/city/battle/reports')->assertOk();
        $this->assertSame(['draw', 'defeat', 'victory'], array_column($mine->json('reports'), 'outcome'));
        $mine->assertJsonPath('reports.2.side', 'defender')
            ->assertJsonPath('reports.2.opponent', $attacker->name)
            ->assertJsonPath('reports.1.loot.wheat', 500);

        Sanctum::actingAs($u1);
        $theirs = $this->getJson('/api/v1/city/battle/reports')->assertOk();
        $this->assertSame(['draw', 'victory', 'defeat'], array_column($theirs->json('reports'), 'outcome'));
        $theirs->assertJsonPath('reports.2.side', 'attacker')
            ->assertJsonPath('reports.2.opponent', $defender->name);
    }

    public function test_daily_chest_grants_materials_and_a_gem(): void
    {
        [$user, $city] = $this->createPlayer('gems@andalus.test', 1000);
        Sanctum::actingAs($user);

        $this->assertSame(0, (int) $city->gems()->sum('quantity'));
        $this->postJson('/api/v1/city/emir/chest/daily')->assertOk();
        $this->assertSame(1, (int) $city->gems()->sum('quantity'));
    }
}
