<?php

namespace Tests\Feature;

use App\Game\Services\AccountDeletionService;
use App\Game\Services\MarchService;
use App\Models\ArmyPreset;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\DailyState;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\March;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Batch16MarchTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $email = 'march16@andalus.test', int $x = 200, int $y = 200): array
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
        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => 'cavalry', 'tier' => 1],
            ['count' => 50, 'wounded' => 0],
        );

        Sanctum::actingAs($user);

        return [$user, $city->fresh()];
    }

    public function test_preview_returns_travel_load_and_slots_with_zero_side_effects(): void
    {
        [, $city] = $this->createPlayer('preview@andalus.test');
        $city->update(['shield_until' => now()->addHours(12)]);
        $emirBefore = $city->emir()->firstOrFail();
        $energyBefore = (int) $emirBefore->energy;
        $infantryBefore = (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count');

        $resp = $this->postJson('/api/v1/map/march/preview', [
            'to_x' => $city->x + 3,
            'to_y' => $city->y + 4,
            'purpose' => 'attack_pve',
            'troops' => [
                ['type' => 'infantry', 'tier' => 1, 'count' => 20],
            ],
            'formation' => 'balanced',
        ])->assertOk();

        $resp->assertJsonStructure([
            'travel_seconds',
            'load',
            'slots' => ['used', 'max'],
        ]);

        $service = app(MarchService::class);
        $expectedTravel = $service->travelSeconds($city->x, $city->y, $city->x + 3, $city->y + 4, [
            ['type' => 'infantry', 'tier' => 1, 'count' => 20],
        ]);
        $expectedLoad = $service->armyLoad([
            ['type' => 'infantry', 'tier' => 1, 'count' => 20],
        ]);

        $resp->assertJsonPath('travel_seconds', $expectedTravel)
            ->assertJsonPath('load', $expectedLoad)
            ->assertJsonPath('slots.used', 0)
            ->assertJsonPath('slots.max', $service->maxMarches($city));

        // Verify zero side effects: troops, energy, shield, marches, daily quest progress untouched.
        $this->assertSame(
            $infantryBefore,
            (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count')
        );
        $this->assertSame($energyBefore, (int) $emirBefore->fresh()->energy);
        $this->assertTrue($city->fresh()->hasShield());
        $this->assertSame(0, March::where('city_id', $city->id)->count());
        $daily = DailyState::where('city_id', $city->id)->first();
        $this->assertSame(0, (int) ($daily?->progress['map_march'] ?? 0));
    }

    public function test_repeated_dispatch_and_recall_grants_no_quest_progress_while_arrival_grants_once(): void
    {
        [, $city] = $this->createPlayer('exploit@andalus.test');
        $tile = MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => $city->x + 5,
            'y' => $city->y,
            'type' => 'resource',
            'level' => 1,
            'remaining' => 5000,
            'data' => ['resource' => 'wheat'],
        ]);

        // Dispatch & recall twice -> map_march progress must stay 0.
        for ($i = 0; $i < 2; $i++) {
            $dispatch = $this->postJson('/api/v1/map/march', [
                'to_x' => $tile->x,
                'to_y' => $tile->y,
                'purpose' => 'gather',
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
            ])->assertOk();

            $marchId = (int) $dispatch->json('march.id');
            $daily = DailyState::where('city_id', $city->id)->first();
            $this->assertSame(
                0,
                (int) ($daily?->progress['map_march'] ?? 0),
                'Dispatch must not credit map_march before arrival.'
            );

            $this->postJson("/api/v1/map/march/{$marchId}/recall")->assertOk();

            // Finish return.
            $march = March::findOrFail($marchId);
            app(MarchService::class)->finishDue($city, $march->returns_at->copy()->addSecond());
        }

        $daily = DailyState::where('city_id', $city->id)->first();
        $this->assertSame(0, (int) ($daily?->progress['map_march'] ?? 0));

        // Now dispatch and let it actually arrive -> progress becomes 1 (exactly once).
        $dispatch = $this->postJson('/api/v1/map/march', [
            'to_x' => $tile->x,
            'to_y' => $tile->y,
            'purpose' => 'gather',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
        ])->assertOk();

        $march = March::findOrFail((int) $dispatch->json('march.id'));
        app(MarchService::class)->finishDue($city, $march->arrives_at->copy()->addSecond());
        // Calling finishDue again must not double-credit.
        app(MarchService::class)->finishDue($city, $march->arrives_at->copy()->addSeconds(2));

        $daily = DailyState::where('city_id', $city->id)->firstOrFail();
        $this->assertSame(1, (int) ($daily->progress['map_march'] ?? 0));
    }

    public function test_recall_lifecycle_locks_permissions_and_full_troop_return(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:00'));

        try {
            [$userA, $cityA] = $this->createPlayer('recall_a@andalus.test', 210, 210);
            [$userB, $cityB] = $this->createPlayer('recall_b@andalus.test', 230, 230);

            Sanctum::actingAs($userA);

            $tile = MapTile::create([
                'kingdom_id' => $cityA->kingdom_id,
                'x' => $cityA->x + 10,
                'y' => $cityA->y,
                'type' => 'enemy',
                'level' => 1,
                'data' => ['enemy_key' => 'bandits'],
            ]);

            $energyBefore = (int) $cityA->emir()->firstOrFail()->energy;

            $dispatch = $this->postJson('/api/v1/map/march', [
                'to_x' => $tile->x,
                'to_y' => $tile->y,
                'purpose' => 'attack_pve',
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 30]],
            ])->assertOk();

            $marchId = (int) $dispatch->json('march.id');
            $energyAfterDispatch = (int) $cityA->emir()->firstOrFail()->energy;
            $this->assertLessThan($energyBefore, $energyAfterDispatch);

            // CityResource exposes can_recall = true while marching before arrival.
            $cityResp = $this->getJson('/api/v1/city')->assertOk();
            $this->assertTrue((bool) $cityResp->json('marches.0.can_recall'));

            // Another player attempting recall gets 404 (same as non-existent march).
            Sanctum::actingAs($userB);
            $this->postJson("/api/v1/map/march/{$marchId}/recall")->assertNotFound();
            $this->postJson('/api/v1/map/march/999999/recall')->assertNotFound();

            // Advance 6 seconds (still before arrives_at = 40s) and recall as owner.
            Sanctum::actingAs($userA);
            Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:06'));

            $recall = $this->postJson("/api/v1/map/march/{$marchId}/recall")->assertOk();
            $march = March::findOrFail($marchId);
            $this->assertSame(March::STATUS_RETURNING, $march->status);
            $this->assertSame('2026-12-26 12:00:12', $march->returns_at->format('Y-m-d H:i:s'));
            $this->assertFalse((bool) $recall->json('marches.0.can_recall'));

            // Energy is NOT refunded.
            $this->assertSame($energyAfterDispatch, (int) $cityA->emir()->firstOrFail()->energy);

            // Recalling a second time (already returning) fails with 422 already_arrived without changing returns_at.
            $returnsBefore = $march->returns_at->toIso8601String();
            $this->postJson("/api/v1/map/march/{$marchId}/recall")
                ->assertStatus(422)
                ->assertJsonPath('code', 'already_arrived');
            $this->assertSame($returnsBefore, $march->fresh()->returns_at->toIso8601String());

            // Advance past returns_at -> troops return in full, zero loot, zero battle report.
            Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:13'));
            app(MarchService::class)->finishDue($cityA, now());

            $this->assertSame(March::STATUS_DONE, $march->fresh()->status);
            $this->assertSame(
                100,
                (int) Troop::where('city_id', $cityA->id)->where('type', 'infantry')->where('tier', 1)->value('count')
            );
            $this->assertNull($march->fresh()->loot);
            $this->assertSame(0, BattleReport::where('attacker_city_id', $cityA->id)->count());

            // Reject recall once now >= arrives_at on a fresh march.
            $dispatch2 = $this->postJson('/api/v1/map/march', [
                'to_x' => $tile->x,
                'to_y' => $tile->y,
                'purpose' => 'attack_pve',
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
            ])->assertOk();
            $march2 = March::findOrFail((int) $dispatch2->json('march.id'));

            Carbon::setTestNow($march2->arrives_at->copy()->addSecond());
            $this->postJson("/api/v1/map/march/{$march2->id}/recall")
                ->assertStatus(422)
                ->assertJsonPath('code', 'already_arrived');
        } finally {
            Carbon::setTestNow();
        }
    }

    public function test_attack_pve_loot_does_not_depend_on_army_load(): void
    {
        [, $city] = $this->createPlayer('pve_load@andalus.test', 220, 220);
        Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->update(['count' => 5000]);

        $runForCount = function (int $count, int $dx) use ($city): array {
            $tile = MapTile::create([
                'kingdom_id' => $city->kingdom_id,
                'x' => $city->x + $dx,
                'y' => $city->y,
                'type' => 'enemy',
                'level' => 1,
                'data' => ['enemy_key' => 'bandits'],
            ]);

            $resp = $this->postJson('/api/v1/map/march', [
                'to_x' => $tile->x,
                'to_y' => $tile->y,
                'purpose' => 'attack_pve',
                'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => $count]],
            ])->assertOk();

            $march = March::findOrFail((int) $resp->json('march.id'));
            app(MarchService::class)->finishDue($city, $march->arrives_at->copy()->addSecond());
            $march->refresh();

            $result = [
                'dinar' => (int) ($march->loot['resources']['dinar'] ?? 0),
                'xp' => (int) ($march->loot['xp'] ?? 0),
            ];

            // Complete return so the march slot frees up for the next run.
            app(MarchService::class)->finishDue($city, $march->returns_at->copy()->addSecond());

            return $result;
        };

        $smallArmy = $runForCount(400, 1);
        $largeArmy = $runForCount(2000, 2);

        $this->assertGreaterThan(0, $smallArmy['dinar']);
        $this->assertSame($smallArmy['dinar'], $largeArmy['dinar']);
        $this->assertSame($smallArmy['xp'], $largeArmy['xp']);
    }

    public function test_army_presets_crud_validation_and_deletion_with_account(): void
    {
        [$user, $city] = $this->createPlayer('presets@andalus.test');

        // Default list has 3 empty slots.
        $this->getJson('/api/v1/map/army-presets')
            ->assertOk()
            ->assertJsonCount(3, 'presets')
            ->assertJsonPath('presets.0.slot', 1)
            ->assertJsonPath('presets.0.troops', [])
            ->assertJsonPath('presets.2.slot', 3);

        // Save template in slot 1 (even exceeding current troop stock, since preset is a template).
        $this->putJson('/api/v1/map/army-presets/1', [
            'name' => 'تركيبة الجمع',
            'troops' => [
                ['type' => 'infantry', 'tier' => 1, 'count' => 250],
                ['type' => 'cavalry', 'tier' => 1, 'count' => 80],
            ],
        ])->assertOk()
            ->assertJsonPath('preset.slot', 1)
            ->assertJsonPath('preset.name', 'تركيبة الجمع')
            ->assertJsonPath('preset.troops.0.type', 'infantry')
            ->assertJsonPath('preset.troops.0.count', 250);

        // Invalid slots rejected.
        $this->putJson('/api/v1/map/army-presets/0', [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
        ])->assertStatus(422)->assertJsonPath('code', 'invalid_preset_slot');

        $this->putJson('/api/v1/map/army-presets/4', [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 10]],
        ])->assertStatus(422)->assertJsonPath('code', 'invalid_preset_slot');

        // Invalid troop type, tier, and count rejected.
        $this->putJson('/api/v1/map/army-presets/2', [
            'troops' => [['type' => 'dragon', 'tier' => 1, 'count' => 10]],
        ])->assertStatus(422)->assertJsonPath('code', 'invalid_troop_type');

        $this->putJson('/api/v1/map/army-presets/2', [
            'troops' => [['type' => 'infantry', 'tier' => 6, 'count' => 10]],
        ])->assertStatus(422);

        $this->putJson('/api/v1/map/army-presets/2', [
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 0]],
        ])->assertStatus(422);

        $this->assertSame(1, ArmyPreset::where('city_id', $city->id)->count());

        // Account deletion removes army_presets.
        app(AccountDeletionService::class)->deleteUser($user);
        $this->assertSame(0, ArmyPreset::where('city_id', $city->id)->count());
    }
}
