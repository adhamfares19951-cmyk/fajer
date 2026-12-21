<?php

namespace Tests\Feature;

use App\Game\Services\BonusResolver;
use App\Models\City;
use App\Models\Emir;
use App\Models\EmirItem;
use App\Models\Gem;
use App\Models\Kingdom;
use App\Models\User;
use App\Models\UserWallet;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class EmirExtrasTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(): City
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh']);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'الأمير',
            'email' => 'extras@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', 'extras@example.com')->firstOrFail();
        Sanctum::actingAs($user);

        return $user->currentCity();
    }

    public function test_gems_merge_socket_unsocket_bonus_and_dismantle_return(): void
    {
        $city = $this->createPlayer();

        // Starter chest grants 3 topaz_builder grade-1 gems.
        $this->postJson('/api/v1/city/emir/chest/starter')->assertOk();

        // Merge 3 grade-1 -> 1 grade-2 (+1.8% construction_speed).
        $this->postJson('/api/v1/city/gems/merge', [
            'gem_key' => 'topaz_builder',
            'grade' => 1,
        ])->assertOk();

        $this->assertSame(1, Gem::where(['city_id' => $city->id, 'gem_key' => 'topaz_builder', 'grade' => 2])->value('quantity'));

        $item = EmirItem::create([
            'city_id' => $city->id,
            'set_key' => 'murabitun',
            'slot_type' => 'head',
            'quality' => 'grey',
            'equipped_slot' => 'head',
        ]);

        // Socket grade-2 gem into socket 1 -> flows through BonusResolver::emirGearBonuses.
        $this->postJson("/api/v1/city/emir/items/{$item->id}/gems/socket", [
            'socket' => 1,
            'gem_key' => 'topaz_builder',
            'grade' => 2,
        ])->assertOk();

        $this->assertEqualsWithDelta(0.018, app(BonusResolver::class)->forStat($city, 'construction_speed'), 0.0001);

        // Unequip and dismantle -> socketed gem safely returns to inventory!
        $this->postJson("/api/v1/city/emir/items/{$item->id}/unequip")->assertOk();
        $this->postJson("/api/v1/city/forge/items/{$item->id}/dismantle")->assertOk();
        $this->assertSame(1, Gem::where(['city_id' => $city->id, 'gem_key' => 'topaz_builder', 'grade' => 2])->value('quantity'));
    }

    public function test_loadouts_save_apply_and_unlock_slot(): void
    {
        $city = $this->createPlayer();
        UserWallet::where('user_id', $city->user_id)->update(['gold' => 1000]);

        $itemA = EmirItem::create(['city_id' => $city->id, 'set_key' => 'zahra_builders', 'slot_type' => 'head', 'quality' => 'grey']);
        $itemB = EmirItem::create(['city_id' => $city->id, 'set_key' => 'murabitun', 'slot_type' => 'head', 'quality' => 'grey']);

        // Equip A and save as Loadout 1.
        $this->postJson("/api/v1/city/emir/items/{$itemA->id}/equip")->assertOk();
        $this->postJson('/api/v1/city/emir/loadouts/save', ['slot_index' => 1, 'name' => 'البناء'])->assertOk();

        // Equip B and save as Loadout 2.
        $this->postJson("/api/v1/city/emir/items/{$itemB->id}/equip")->assertOk();
        $this->postJson('/api/v1/city/emir/loadouts/save', ['slot_index' => 2, 'name' => 'الحرب'])->assertOk();

        // One-tap switch back to Loadout 1 -> equips A and unequips B.
        $this->postJson('/api/v1/city/emir/loadouts/1/apply')->assertOk();
        $this->assertSame('head', $itemA->fresh()->equipped_slot);
        $this->assertNull($itemB->fresh()->equipped_slot);

        // Slot 3 locked initially -> unlock with 500 gold.
        $this->postJson('/api/v1/city/emir/loadouts/save', ['slot_index' => 3, 'name' => 'دفاع'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'loadout_slot_locked');

        $unlocked = $this->postJson('/api/v1/city/emir/loadouts/unlock')->assertOk();
        $this->assertSame(3, $unlocked->json('emir.loadout_slots'));
    }

    public function test_emir_skill_tree_stages_active_skills_and_weekly_reset(): void
    {
        $city = $this->createPlayer();
        Emir::where('city_id', $city->id)->update(['level' => 10]);

        // Stage 2 locked until 5 points spent in stage 1.
        $this->postJson('/api/v1/city/emir/skills/upgrade', ['node_key' => 'emir_training'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'stage_locked');

        // Spend 5 points on emir_construction (+10% construction_speed via BonusResolver::emirSkillBonuses).
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/v1/city/emir/skills/upgrade', ['node_key' => 'emir_construction'])->assertOk();
        }
        $this->assertEqualsWithDelta(0.10, app(BonusResolver::class)->forStat($city, 'construction_speed'), 0.0001);

        // Stage 2 now unlocked!
        $this->postJson('/api/v1/city/emir/skills/upgrade', ['node_key' => 'emir_training'])->assertOk();

        // Activate Al-Nafir (+5% all_attack buff via BonusResolver::buffBonuses) + cooldown enforced.
        $this->postJson('/api/v1/city/emir/skills/activate', ['skill_key' => 'al_nafir'])->assertOk();
        $this->assertEqualsWithDelta(0.05, app(BonusResolver::class)->forStat($city, 'all_attack'), 0.0001);

        $this->postJson('/api/v1/city/emir/skills/activate', ['skill_key' => 'al_nafir'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'skill_on_cooldown');

        // Free weekly reset refunds all points; immediate second free reset is blocked.
        $reset = $this->postJson('/api/v1/city/emir/skills/reset')->assertOk();
        $this->assertSame(10, $reset->json('emir.skills.available_points'));
        $this->assertEqualsWithDelta(0.0, app(BonusResolver::class)->forStat($city, 'construction_speed'), 0.0001);

        $this->postJson('/api/v1/city/emir/skills/reset', ['use_gold' => false])
            ->assertStatus(422)
            ->assertJsonPath('code', 'reset_not_free_yet');
    }
}
