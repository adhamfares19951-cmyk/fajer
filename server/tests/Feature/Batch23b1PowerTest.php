<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Services\CityPowerService;
use App\Game\Services\MarchService;
use App\Game\Services\PetHuntService;
use App\Game\Services\TroopService;
use App\Models\Alliance;
use App\Models\Building;
use App\Models\City;
use App\Models\CityPetState;
use App\Models\CityResource;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\PlayerPet;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Batch 23b-1: building power curve and weights, pets in power, the owner's breakdown, recalc command. */
class Batch23b1PowerTest extends TestCase
{
    use RefreshDatabase;

    private function createCity(string $email = 'power23b@andalus.test'): City
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير '.substr(md5($email), 0, 6),
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-'.md5($email),
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);

        return $user->currentCity();
    }

    private function part(City $city, string $key): int
    {
        return app(CityPowerService::class)->parts($city->fresh())[$key];
    }

    public function test_building_curve_covers_every_level_and_every_step_is_bigger(): void
    {
        $curve = GameConfig::powerConfig()['building_curve'];
        $maxLevel = max(array_map(fn (string $t) => (int) GameConfig::building($t)['max'], GameConfig::buildingTypes()));
        $this->assertSame(range(1, $maxLevel), array_keys($curve));

        // A new player sees the same numbers as before: level² up to 10.
        for ($level = 1; $level <= 10; $level++) {
            $this->assertSame($level ** 2, $curve[$level]);
        }

        $previousStep = 0;
        for ($level = 1; $level <= $maxLevel; $level++) {
            $step = $curve[$level] - ($curve[$level - 1] ?? 0);
            $this->assertGreaterThan($previousStep, $step, "Step to level {$level}");
            $previousStep = $step;
        }

        $this->assertSame(0, GameConfig::buildingPower('palace', 0));
        $this->assertSame(50 * 154_000, GameConfig::buildingPower('palace', 25));
    }

    public function test_military_buildings_weigh_more_than_civil_ones_and_a_full_city_is_near_the_target(): void
    {
        $weight = fn (string $t) => (float) GameConfig::building($t)['base_power'];
        $military = [...GameConfig::campTypes(), 'drill_ground', 'hospital', 'wall', 'hero_hall', 'forge', 'watchtower'];
        $civil = ['farm', 'sawmill', 'quarry', 'iron_mine', 'market', 'warehouse', 'mews'];
        $this->assertGreaterThan(max(array_map($weight, $civil)), min(array_map($weight, $military)));

        // Every building at 25 and every pet at its last level: the approved shares, within 3%.
        $power = GameConfig::powerConfig();
        $this->assertEqualsWithDelta(1.0, array_sum($power['target_shares']), 0.0001);
        $target = fn (string $part) => $power['target_total'] * $power['target_shares'][$part];
        $plotTypes = ['farm', 'farm', 'farm', 'sawmill', 'sawmill', 'sawmill', 'quarry', 'quarry', 'iron_mine'];
        $inside = array_diff(GameConfig::buildingTypes(), ['farm', 'sawmill', 'quarry', 'iron_mine']);
        $total = array_sum(array_map(fn (string $t) => GameConfig::buildingPower($t, 25), [...$plotTypes, ...$inside]));
        $this->assertEqualsWithDelta($target('buildings'), $total, $target('buildings') * 0.03);

        $pets = GameConfig::petsConfig();
        $petTotal = count($pets['pets']) * $power['pet_weight'] * $pets['max_level'] ** 3;
        $this->assertEqualsWithDelta($target('pets'), $petTotal, $target('pets') * 0.03);
    }

    public function test_pets_add_power_when_unlocked_and_fed_even_when_resting(): void
    {
        $city = $this->createCity();
        $pets = app(PetHuntService::class);
        $this->assertSame(0, $this->part($city, 'pets'));

        Building::create(['city_id' => $city->id, 'type' => 'mews', 'plot' => 0, 'level' => 1]);
        $pets->ensureInitialized($city->fresh());
        $this->assertSame(11, $this->part($city, 'pets'));
        $this->assertSame(app(CityPowerService::class)->totalPower($city->fresh()), (int) $city->fresh()->power);

        CityPetState::where('city_id', $city->id)->update(['pet_food' => 1000]);
        $pets->feedPet($city->fresh(), 'saker_falcon');
        $this->assertSame(11 * 8, $this->part($city, 'pets'));

        PlayerPet::create([
            'city_id' => $city->id, 'pet_key' => 'saluki', 'unlocked' => false, 'level' => 1,
            'shards' => (int) GameConfig::petsConfig()['recruit_shards'], 'active' => false,
        ]);
        $pets->unlockPet($city->fresh(), 'saluki');
        $this->assertSame(11 * 8 + 11, $this->part($city, 'pets'));

        $pets->activatePet($city->fresh(), 'saluki');
        $this->assertSame(11 * 8 + 11, $this->part($city, 'pets'));
        $this->assertSame(app(CityPowerService::class)->totalPower($city->fresh()), (int) $city->fresh()->power);
    }

    public function test_sending_an_army_or_promoting_soldiers_never_lowers_power(): void
    {
        $this->freezeSecond();
        $city = $this->createCity();
        $city->update(['x' => 200, 'y' => 200]);
        CityResource::where('city_id', $city->id)->update(['amount' => 5_000_000, 'capacity' => 10_000_000]);
        Building::where('city_id', $city->id)->where('type', 'infantry_camp')->update(['level' => 5]);
        Troop::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1], ['count' => 1000, 'wounded' => 0]);
        $before = $this->part($city, 'troops');
        $this->assertSame(100, $before);

        MapTile::create([
            'kingdom_id' => $city->kingdom_id, 'x' => 203, 'y' => 204, 'type' => 'resource',
            'level' => 1, 'remaining' => 5000, 'data' => ['resource' => 'wheat'],
        ]);
        $march = app(MarchService::class)->dispatch(
            $city->fresh(), 203, 204, 'gather', [['type' => 'infantry', 'tier' => 1, 'count' => 400]],
        );
        $this->assertSame($before, $this->part($city, 'troops'));

        app(TroopService::class)->upgrade($city->fresh(), 'infantry', 1, 2, 500);
        $this->assertSame($before, $this->part($city, 'troops'));

        // Soldiers who died do lower it.
        $march->troops = [['type' => 'infantry', 'tier' => 1, 'count' => 100]];
        $march->save();
        $this->assertSame($before - 30, $this->part($city, 'troops'));
    }

    public function test_owner_reads_where_the_power_comes_from(): void
    {
        $city = $this->createCity();
        City::where('id', $city->id)->update(['power' => 1]);

        $json = $this->getJson('/api/v1/city/power')->assertOk()->json();

        $this->assertSame(['buildings', 'troops', 'research', 'heroes', 'emir', 'pets'], array_column($json['parts'], 'key'));
        $this->assertSame($json['total'], array_sum(array_column($json['parts'], 'power')));
        $this->assertSame($json['total'], (int) $city->fresh()->power);

        // Another player's profile shows the total only.
        $this->createCity('other23b@andalus.test');
        $profile = $this->getJson("/api/v1/players/{$city->id}")->assertOk();
        $this->assertStringNotContainsString('parts', $profile->getContent());
    }

    public function test_recalc_power_command_fixes_cities_and_alliances_and_is_safe_to_repeat(): void
    {
        $city = $this->createCity();
        $expected = app(CityPowerService::class)->totalPower($city->fresh());
        CityResource::where('city_id', $city->id)->update(['amount' => 5_000_000, 'capacity' => 10_000_000]);
        $alliance = Alliance::create([
            'kingdom_id' => $city->kingdom_id, 'name' => 'فرسان', 'tag' => 'PWR', 'leader_city_id' => $city->id, 'power' => 9,
        ]);
        $alliance->members()->create(['city_id' => $city->id, 'rank' => 5]);
        City::where('id', $city->id)->update(['power' => 9]);
        $wheat = CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');

        $this->artisan('game:recalc-power', ['--dry-run' => true])->assertSuccessful();
        $this->assertSame(9, (int) $city->fresh()->power);

        for ($run = 0; $run < 2; $run++) {
            $this->artisan('game:recalc-power')->assertSuccessful();
            $this->assertSame($expected, (int) $city->fresh()->power);
            $this->assertSame($expected, (int) $alliance->fresh()->power);
        }
        $this->assertEquals($wheat, CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));
    }
}
