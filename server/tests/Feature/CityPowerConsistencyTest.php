<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Services\BuildingService;
use App\Game\Services\CityPowerService;
use App\Game\Services\EmirService;
use App\Game\Services\HeroService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Emir;
use App\Models\EmirItem;
use App\Models\PlayerHero;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CityPowerConsistencyTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->freezeSecond();
        $this->seed(KingdomSeeder::class);
    }

    public function test_city_power_includes_emir_power_consistently_across_all_five_services(): void
    {
        $res = $this->postJson('/api/v1/auth/register', [
            'email' => 'power-sync@test.example',
            'password' => 'password123',
            'name' => 'PowerEmir',
            'device_name' => 'test-device',
        ])->assertCreated();

        $city = City::query()->findOrFail((int) $res->json('city.id'));

        CityResource::where('city_id', $city->id)->update([
            'amount' => 5_000_000,
            'capacity' => 5_000_000,
            'rate_per_hour' => 0,
        ]);

        // Ensure Palace >= 3, Barracks >= 1, House of Wisdom >= 1, Hero Hall >= 5.
        foreach (['palace' => 5, 'barracks' => 1, 'house_of_wisdom' => 1, 'hero_hall' => 5] as $type => $lvl) {
            $b = $city->buildings()->where('type', $type)->first();
            if ($b) {
                $b->level = max($b->level, $lvl);
                $b->save();
            } else {
                Building::query()->create([
                    'city_id' => $city->id,
                    'slot' => (int) $city->buildings()->max('slot') + 1,
                    'type' => $type,
                    'level' => $lvl,
                ]);
            }
        }
        $city->palace_level = 5;
        $city->save();

        // Give Emir non-zero level power + equip an item via EmirService.
        $emir = Emir::query()->firstOrCreate(['city_id' => $city->id]);
        $emir->level = 30;
        $emir->save();

        $setKey = array_key_first(GameConfig::forgeSets());
        $item = EmirItem::query()->create([
            'city_id' => $city->id,
            'set_key' => $setKey,
            'slot_type' => 'weapon',
            'quality' => 'blue',
            'equipped_slot' => null,
            'crafting_locked' => false,
        ]);

        $powerService = app(CityPowerService::class);
        $emirService = app(EmirService::class);
        $buildingService = app(BuildingService::class);
        $troopService = app(TroopService::class);
        $researchService = app(ResearchService::class);
        $heroService = app(HeroService::class);

        // 1. Equip Emir gear (EmirService)
        $emirService->equip($city, $item);
        $emirPower = $emirService->emirPower($city->fresh());
        $this->assertGreaterThan(0, $emirPower);
        $this->assertSame($powerService->totalPower($city->fresh()), (int) $city->fresh()->power);

        // 2. Train troops and complete training (TroopService)
        $trainAction = $troopService->train($city->fresh(), 'infantry', 1, 50);
        $troopService->finishDue($city->fresh(), $trainAction->finishes_at->copy()->addSecond());
        $afterTrain = (int) $city->fresh()->power;
        $this->assertSame($powerService->totalPower($city->fresh()), $afterTrain);
        $this->assertGreaterThanOrEqual($emirPower, $afterTrain);

        // 3. Start and complete research (ResearchService)
        $resAction = $researchService->start($city->fresh(), 'agriculture');
        $researchService->finishDue($city->fresh(), $resAction->finishes_at->copy()->addSecond());
        $afterResearch = (int) $city->fresh()->power;
        $this->assertSame($powerService->totalPower($city->fresh()), $afterResearch);
        $this->assertGreaterThan($afterTrain, $afterResearch);

        // 4. Level up hero (HeroService)
        $heroKey = 'tariq_ibn_ziyad';
        PlayerHero::query()->updateOrCreate(
            ['city_id' => $city->id, 'hero_key' => $heroKey],
            ['recruited' => true, 'level' => 1, 'stars' => 1, 'shards' => 0],
        );
        $heroService->levelUp($city->fresh(), $heroKey);
        $afterHero = (int) $city->fresh()->power;
        $this->assertSame($powerService->totalPower($city->fresh()), $afterHero);
        $this->assertGreaterThan($afterResearch, $afterHero);

        // 5. Upgrade a building and complete it (BuildingService)
        $farm = $city->buildings()->where('type', 'farm')->firstOrFail();
        $buildAction = $buildingService->upgrade($city->fresh(), $farm);
        $buildingService->finishDue($city->fresh(), $buildAction->finishes_at->copy()->addSecond());
        $afterBuild = (int) $city->fresh()->power;
        $this->assertSame($powerService->totalPower($city->fresh()), $afterBuild);
        $this->assertGreaterThan($afterHero, $afterBuild);

        // 6. Re-syncing from EmirService yields the exact same power (zero drift).
        $emirService->syncCityPower($city->fresh());
        $this->assertSame($afterBuild, (int) $city->fresh()->power);
    }
}
