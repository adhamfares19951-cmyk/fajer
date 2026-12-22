<?php

namespace Tests\Feature;

use App\Game\Services\BonusResolver;
use App\Game\Services\BuildingService;
use App\Game\Services\EmirService;
use App\Models\Building;
use App\Models\City;
use App\Models\Emir;
use App\Models\EmirItem;
use App\Models\Kingdom;
use App\Models\Material;
use App\Models\TimedAction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class EmirForgeTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(int $forgeLevel = 1): City
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh']);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'الأمير',
            'email' => 'emir@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', 'emir@example.com')->firstOrFail();
        Sanctum::actingAs($user);
        $city = $user->currentCity();

        if ($forgeLevel > 0) {
            Building::create([
                'city_id' => $city->id,
                'type' => 'forge',
                'plot' => Building::INSIDE_WALL,
                'level' => $forgeLevel,
            ]);
        }

        return $city;
    }

    public function test_emir_xp_leveling_and_chests(): void
    {
        $city = $this->createPlayer();

        // Starter chest grants 12 grey materials (2 of each of 6 families), one-time only.
        $starter = $this->postJson('/api/v1/city/emir/chest/starter')->assertOk();
        $this->assertCount(6, $starter->json('chest_drops'));
        $this->assertTrue($starter->json('emir.starter_chest_claimed'));

        $this->postJson('/api/v1/city/emir/chest/starter')
            ->assertStatus(422)
            ->assertJsonPath('code', 'starter_chest_claimed');

        // Daily chest works once, then enforces 24h cooldown.
        $daily = $this->postJson('/api/v1/city/emir/chest/daily')->assertOk();
        $this->assertNotEmpty($daily->json('chest_drops'));

        $this->postJson('/api/v1/city/emir/chest/daily')
            ->assertStatus(422)
            ->assertJsonPath('code', 'daily_chest_not_ready');

        // Emir XP leveling (Lv 1 -> 2 costs 100 XP).
        $emir = app(EmirService::class)->addXp($city, 250);
        $this->assertGreaterThanOrEqual(3, $emir->level);
    }

    public function test_material_merge_4_to_1_and_split_1_to_3(): void
    {
        $city = $this->createPlayer();
        Material::create(['city_id' => $city->id, 'material_key' => 'hilt', 'quality' => 'grey', 'quantity' => 5]);

        // Merge 4 grey -> 1 green (leaves 1 grey, 1 green).
        $this->postJson('/api/v1/city/forge/materials/merge', [
            'material_key' => 'hilt',
            'quality' => 'grey',
            'times' => 1,
        ])->assertOk();

        $this->assertSame(1, Material::where(['city_id' => $city->id, 'material_key' => 'hilt', 'quality' => 'grey'])->value('quantity'));
        $this->assertSame(1, Material::where(['city_id' => $city->id, 'material_key' => 'hilt', 'quality' => 'green'])->value('quantity'));

        // Split 1 green -> 3 grey (leaves 4 grey, 0 green).
        $this->postJson('/api/v1/city/forge/materials/split', [
            'material_key' => 'hilt',
            'quality' => 'green',
            'times' => 1,
        ])->assertOk()
            // Rates the app shows before the player confirms.
            ->assertJsonFragment(['merge_ratio' => 4, 'split_ratio' => 3, 'dismantle_return' => 0.5, 'gem_merge_ratio' => 3]);

        $this->assertSame(4, Material::where(['city_id' => $city->id, 'material_key' => 'hilt', 'quality' => 'grey'])->value('quantity'));
        $this->assertSame(0, Material::where(['city_id' => $city->id, 'material_key' => 'hilt', 'quality' => 'green'])->value('quantity'));
    }

    public function test_craft_grey_upgrade_to_green_dismantle_and_reject_red(): void
    {
        $city = $this->createPlayer(forgeLevel: 1);

        // Starter chest gives 2 of every grey material (enough for crafting).
        $this->postJson('/api/v1/city/emir/chest/starter')->assertOk();

        // Red quality is disabled in Phase 1.
        $this->postJson('/api/v1/city/forge/craft', [
            'set_key' => 'zahra_builders',
            'slot_type' => 'head',
            'quality' => 'red',
        ])->assertStatus(422)->assertJsonPath('code', 'quality_disabled');

        // Craft grey Zahra Builders head piece (120s <= 180s free finish).
        $res = $this->postJson('/api/v1/city/forge/craft', [
            'set_key' => 'zahra_builders',
            'slot_type' => 'head',
            'quality' => 'grey',
        ])->assertOk();

        $actionId = $res->json('forge.actions.0.id');
        $done = $this->postJson("/api/v1/city/actions/{$actionId}/speedup", ['mode' => 'free'])->assertOk();
        $itemId = $done->json('emir.items.0.id');
        $this->assertSame('grey', $done->json('emir.items.0.quality'));

        // Give green materials and upgrade grey -> green using base_item_id.
        foreach (['manuscript', 'lantern', 'bone', 'map_scroll'] as $mat) {
            Material::create(['city_id' => $city->id, 'material_key' => $mat, 'quality' => 'green', 'quantity' => 1]);
        }

        $up = $this->postJson('/api/v1/city/forge/craft', [
            'set_key' => 'zahra_builders',
            'slot_type' => 'head',
            'quality' => 'green',
            'base_item_id' => $itemId,
        ])->assertOk();

        Carbon::setTestNow(now()->addSeconds(3700));
        $after = $this->getJson('/api/v1/city')->assertOk();
        $this->assertSame('green', collect($after->json('emir.items'))->firstWhere('id', $itemId)['quality']);
        Carbon::setTestNow();

        // Dismantle returns 50% of 4 materials = 2 green materials.
        $this->postJson("/api/v1/city/forge/items/{$itemId}/dismantle")->assertOk();
        $this->assertNull(EmirItem::find($itemId));
        $returnedGreen = Material::where('city_id', $city->id)->where('quality', 'green')->sum('quantity');
        $this->assertSame(2, (int) $returnedGreen);
    }

    public function test_set_bonuses_at_2_4_6_and_40_percent_cap_and_loadout_swap_does_not_change_running_timer(): void
    {
        $city = $this->createPlayer(forgeLevel: 1);
        Emir::where('city_id', $city->id)->update(['level' => 60]);

        $palace = $city->buildings()->where('type', 'palace')->firstOrFail();
        $farm = $city->buildings()->where('type', 'farm')->firstOrFail();
        $palace->update(['level' => 5]);
        $city->update(['palace_level' => 5]);

        // 1. Start a building upgrade BEFORE equipping any gear.
        $baseFarmSeconds = app(BuildingService::class)->secondsFor('farm', 2);
        $this->postJson("/api/v1/city/buildings/{$farm->id}/upgrade")->assertOk();

        $running = TimedAction::query()
            ->where('city_id', $city->id)
            ->where('type', BuildingService::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->firstOrFail();
        $originalEnd = $running->finishes_at->copy();
        $this->assertEqualsWithDelta(0.0, $running->bonus_snapshot['construction_speed'], 0.0001);

        // 2. Equip 6 gold Zahra Builders pieces while the building timer is STILL running!
        $slots = [
            'head' => 'head',
            'chest' => 'chest',
            'weapon' => 'weapon',
            'gloves' => 'gloves',
            'boots' => 'boots',
            'accessory_1' => 'accessory',
        ];
        foreach ($slots as $slotName => $slotType) {
            $item = EmirItem::create([
                'city_id' => $city->id,
                'set_key' => 'zahra_builders',
                'slot_type' => $slotType,
                'quality' => 'gold',
            ]);
            $this->postJson("/api/v1/city/emir/items/{$item->id}/equip", ['slot' => $slotName])->assertOk();
        }

        // Raw construction_speed from 6 gold Zahra pieces + 2pc/6pc set bonus > 50% -> MUST be clamped to 40%!
        $bonus = app(BonusResolver::class)->forStat($city, 'construction_speed');
        $this->assertEqualsWithDelta(0.40, $bonus, 0.0001);

        // 3. Running timer MUST NOT have changed!
        $running->refresh();
        $this->assertTrue($running->finishes_at->equalTo($originalEnd));
        $this->assertEqualsWithDelta(0.0, $running->bonus_snapshot['construction_speed'], 0.0001);

        // Finish running timer, then start a NEW upgrade -> new timer uses the 40% gear bonus!
        $this->postJson("/api/v1/city/actions/{$running->id}/speedup", ['mode' => 'free'])->assertOk();

        $sawmill = $city->buildings()->where('type', 'sawmill')->firstOrFail();
        $baseSawmill = app(BuildingService::class)->secondsFor('sawmill', 2);
        $expectedBoosted = app(BonusResolver::class)->applySpeed($baseSawmill, 0.40);

        $this->postJson("/api/v1/city/buildings/{$sawmill->id}/upgrade")->assertOk();
        $newAction = TimedAction::query()
            ->where('city_id', $city->id)
            ->where('type', BuildingService::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->firstOrFail();

        $this->assertEqualsWithDelta(0.40, $newAction->bonus_snapshot['construction_speed'], 0.0001);
        $this->assertSame($expectedBoosted, (int) $newAction->started_at->diffInSeconds($newAction->finishes_at));
        $this->assertLessThan($baseSawmill, (int) $newAction->started_at->diffInSeconds($newAction->finishes_at));
    }
}
