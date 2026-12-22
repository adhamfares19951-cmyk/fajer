<?php

namespace Tests\Feature;

use App\Game\Services\BonusResolver;
use App\Models\Building;
use App\Models\CityPetState;
use App\Models\Kingdom;
use App\Models\PlayerPet;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class PetsHuntTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $email = 'pets@andalus.test', bool $withMews = true): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'صاحب الصقور',
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $city = $user->currentCity();

        if ($withMews) {
            $city->update(['palace_level' => 8]);
            Building::create([
                'city_id' => $city->id,
                'type' => 'mews',
                'plot' => 0,
                'level' => 1,
            ]);
        }

        Sanctum::actingAs($user);

        return [$user, $city->fresh()];
    }

    public function test_mews_building_required_and_unlocks_free_starter_pet(): void
    {
        [, $city] = $this->createPlayer('nomews@andalus.test', withMews: false);

        $this->getJson('/api/v1/pets')
            ->assertOk()
            ->assertJsonPath('unlocked', false)
            ->assertJsonPath('mews_level', 0);

        $this->postJson('/api/v1/pets/hunt/start')
            ->assertStatus(422)
            ->assertJsonPath('code', 'mews_required');

        // Build Mews (Lv1) -> starter pet (saker_falcon) unlocks for free & becomes active.
        Building::create([
            'city_id' => $city->id,
            'type' => 'mews',
            'plot' => 0,
            'level' => 1,
        ]);

        $res = $this->getJson('/api/v1/pets')
            ->assertOk()
            ->assertJsonPath('unlocked', true)
            ->assertJsonPath('hunt.daily_arrows', 20)
            ->assertJsonPath('hunt.arrows_remaining', 20);

        $falcon = collect($res->json('pets'))->firstWhere('key', 'saker_falcon');
        $this->assertTrue($falcon['unlocked']);
        $this->assertTrue($falcon['active']);
        $this->assertSame(1, $falcon['level']);
    }

    public function test_daily_hunt_uses_own_20_arrows_resets_in_kingdom_tz_and_never_touches_energy_or_stamina(): void
    {
        [, $city] = $this->createPlayer('hunt@andalus.test');

        // 23:30 Asia/Riyadh (20:30 UTC on June 10).
        Carbon::setTestNow(Carbon::create(2026, 6, 10, 20, 30, 0, 'UTC'));

        $emirBefore = $city->emir()->first();
        $energyBefore = (int) ($emirBefore?->energy ?? 100);
        $staminaBefore = (int) ($emirBefore?->stamina ?? 100);

        // Run 1: start & fire 10 arrows (bullseye on first 5, miss on last 5).
        $start1 = $this->postJson('/api/v1/pets/hunt/start')->assertOk();
        $runId1 = $start1->json('run_id');
        $targets1 = $start1->json('targets');
        $this->assertCount(10, $targets1);

        $shots1 = [];
        foreach ($targets1 as $i => $t) {
            $shots1[] = [
                'target_index' => $t['index'],
                'tap_ms' => $i < 5
                    ? (int) ($t['appear_ms'] + intdiv($t['duration_ms'], 2)) // exact center -> bullseye
                    : 0, // outside window -> miss
            ];
        }

        $finish1 = $this->postJson('/api/v1/pets/hunt/finish', [
            'run_id' => $runId1,
            'shots' => $shots1,
        ])->assertOk();

        $this->assertSame(10, $finish1->json('hunt_result.arrows_used'));
        $this->assertSame(5, $finish1->json('hunt_result.hits'));
        $this->assertSame(5, $finish1->json('hunt_result.bullseyes'));
        $this->assertGreaterThan(0, $finish1->json('hunt_result.points'));
        $this->assertGreaterThan(0, $finish1->json('hunt_result.rewards.pet_food'));
        $this->assertGreaterThan(0, $finish1->json('hunt_result.rewards.hunt_tokens'));
        $this->assertSame(10, $finish1->json('pets_detail.hunt.arrows_remaining'));

        // Re-submitting the same completed run is rejected.
        $this->postJson('/api/v1/pets/hunt/finish', [
            'run_id' => $runId1,
            'shots' => [$shots1[0]],
        ])->assertStatus(422)->assertJsonPath('code', 'invalid_hunt_run');

        // Run 2: exhaust remaining 10 arrows (total 20/20).
        $start2 = $this->postJson('/api/v1/pets/hunt/start')->assertOk();
        $targets2 = $start2->json('targets');
        $shots2 = array_map(fn (array $t) => [
            'target_index' => $t['index'],
            'tap_ms' => (int) ($t['appear_ms'] + 50), // normal hit
        ], $targets2);

        $this->postJson('/api/v1/pets/hunt/finish', [
            'run_id' => $start2->json('run_id'),
            'shots' => $shots2,
        ])->assertOk()->assertJsonPath('pets_detail.hunt.arrows_remaining', 0);

        // Energy & Stamina MUST be completely untouched by Daily Hunt.
        $emirAfter = $city->emir()->first();
        $this->assertSame($energyBefore, (int) ($emirAfter?->energy ?? 100));
        $this->assertSame($staminaBefore, (int) ($emirAfter?->stamina ?? 100));

        // 21st arrow today is blocked.
        $this->postJson('/api/v1/pets/hunt/start')
            ->assertStatus(422)
            ->assertJsonPath('code', 'no_arrows_left');

        // 45 minutes later -> 00:15 next day in Asia/Riyadh (still 21:15 UTC on June 10): arrows reset to 20!
        Carbon::setTestNow(Carbon::create(2026, 6, 10, 21, 15, 0, 'UTC'));
        $this->getJson('/api/v1/pets')
            ->assertOk()
            ->assertJsonPath('day', '2026-06-11')
            ->assertJsonPath('hunt.arrows_remaining', 20);

        // Daily arrows cap is tunable via config.
        config()->set('game.pets.hunt.daily_arrows', 15);
        $this->getJson('/api/v1/pets')
            ->assertOk()
            ->assertJsonPath('hunt.daily_arrows', 15)
            ->assertJsonPath('hunt.arrows_remaining', 15);

        Carbon::setTestNow();
    }

    public function test_pet_shop_unlock_feed_activation_and_bonus_resolver_10_percent_cap(): void
    {
        [, $city] = $this->createPlayer('petbonus@andalus.test');

        // Initialize starter pet via GET /pets
        $this->getJson('/api/v1/pets')->assertOk();

        // Give wallet hunt tokens + pet food
        CityPetState::where('city_id', $city->id)->update([
            'hunt_tokens' => 250,
            'pet_food' => 100,
        ]);

        // Buy 5 packs of arabian_horse shards (2 shards each = 10 shards) from Hunt Shop
        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/v1/pets/shop/buy', ['item_key' => 'shard_arabian_horse'])->assertOk();
        }

        // Cannot activate before unlocking
        $this->postJson('/api/v1/pets/arabian_horse/activate')
            ->assertStatus(422)
            ->assertJsonPath('code', 'pet_locked');

        // Unlock arabian_horse and activate it (only 1 active pet at a time)
        $this->postJson('/api/v1/pets/arabian_horse/unlock')->assertOk();
        $this->postJson('/api/v1/pets/arabian_horse/activate')->assertOk();

        $this->assertFalse((bool) PlayerPet::where('city_id', $city->id)->where('pet_key', 'saker_falcon')->value('active'));
        $this->assertTrue((bool) PlayerPet::where('city_id', $city->id)->where('pet_key', 'arabian_horse')->value('active'));

        // Feed arabian_horse from Lv1 -> Lv2
        $this->postJson('/api/v1/pets/arabian_horse/feed')->assertOk();
        $this->assertSame(2, (int) PlayerPet::where('city_id', $city->id)->where('pet_key', 'arabian_horse')->value('level'));

        // At Lv60, arabian_horse bonuses flow through BonusResolver and stay <= 10% cap
        PlayerPet::where('city_id', $city->id)->where('pet_key', 'arabian_horse')->update(['level' => 60]);

        $marchSpeed = app(BonusResolver::class)->forStat($city->fresh(), 'march_speed');
        $this->assertEqualsWithDelta(0.10, $marchSpeed, 0.0001);

        // Even if config per_level were raised beyond cap, BonusResolver clamps `pets` strictly to 0.10
        config()->set('game.pets.pets.arabian_horse.per_level', 0.01);
        $clamped = app(BonusResolver::class)->forStat($city->fresh(), 'march_speed');
        $this->assertEqualsWithDelta(0.10, $clamped, 0.0001);

        // Feeding at Lv60 is rejected
        $this->postJson('/api/v1/pets/arabian_horse/feed')
            ->assertStatus(422)
            ->assertJsonPath('code', 'pet_max_level');
    }
}
