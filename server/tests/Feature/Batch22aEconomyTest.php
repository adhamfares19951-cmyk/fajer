<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Services\BuildingService;
use App\Game\Services\MarchService;
use App\Game\Services\ResourceService;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\MapTile;
use App\Models\Troop;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * Batch 22a (Long Speed): Building costs, build times, warehouse capacity (+10% margin),
 * and graduated loot protection (10% up to Lv10 -> 30% at Lv25).
 */
class Batch22aEconomyTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->freezeSecond();
        $this->seed(KingdomSeeder::class);
    }

    private function registerCity(string $email = 'econ@andalus.test'): array
    {
        $res = $this->postJson('/api/v1/auth/register', [
            'name' => 'أحمد',
            'email' => $email,
            'password' => 'secret-pass-1',
            'device_name' => 'pixel-7',
        ])->assertCreated();

        return [
            (string) $res->json('token'),
            City::query()->findOrFail((int) $res->json('city.id')),
        ];
    }

    public function test_item1_cost_unchanged_up_to_level_10_and_long_speed_after(): void
    {
        $buildings = app(BuildingService::class);

        // Up to level 10: exact 1.35^(n-1) formula unchanged for every building.
        foreach (GameConfig::buildingTypes() as $type) {
            $baseCosts = GameConfig::building($type)['base_cost'];
            for ($lvl = 1; $lvl <= 10; $lvl++) {
                $actual = $buildings->costFor($type, $lvl);
                foreach ($baseCosts as $res => $base) {
                    $expected = $base > 0 ? Formulas::cost($base, $lvl, 1.35) : 0;
                    $this->assertSame($expected, $actual[$res], "{$type} Lv{$lvl} {$res}");
                }
            }
        }

        // Palace 25: wheat ~50M (×1.778), wood ~70M (×1.818 override).
        $palace25 = $buildings->costFor('palace', 25);
        $this->assertGreaterThanOrEqual(49_000_000, $palace25['wheat']);
        $this->assertLessThanOrEqual(51_000_000, $palace25['wheat']);
        $this->assertGreaterThanOrEqual(69_000_000, $palace25['wood']);
        $this->assertLessThanOrEqual(71_000_000, $palace25['wood']);

        // Non-palace wood uses standard 1.778, not 1.818.
        $barracks25 = $buildings->costFor('barracks', 25);
        $this->assertSame(
            Formulas::cost(250, 25, 1.35, 10, 1.778),
            $barracks25['wood'],
        );
    }

    public function test_item2_time_unchanged_up_to_level_15_and_long_speed_after(): void
    {
        $buildings = app(BuildingService::class);

        // Up to level 15: exact 1.45^(n-1) unchanged.
        foreach (GameConfig::buildingTypes() as $type) {
            $baseTime = (float) GameConfig::building($type)['base_time'];
            for ($lvl = 1; $lvl <= 15; $lvl++) {
                $this->assertSame(
                    Formulas::time($baseTime, $lvl, 1.45),
                    $buildings->secondsFor($type, $lvl),
                    "{$type} Lv{$lvl}",
                );
            }
        }

        // Palace 20 ≈ 5.5d, 23 ≈ 35d, 24 ≈ 65d, 25 ≈ 120d.
        $this->assertEqualsWithDelta(5.5, $buildings->secondsFor('palace', 20) / 86400, 0.2);
        $this->assertEqualsWithDelta(35.0, $buildings->secondsFor('palace', 23) / 86400, 0.5);
        $this->assertEqualsWithDelta(65.0, $buildings->secondsFor('palace', 24) / 86400, 0.5);
        $this->assertEqualsWithDelta(120.0, $buildings->secondsFor('palace', 25) / 86400, 0.5);
    }

    public function test_item5_warehouse_level_n_minus_1_holds_every_level_n_upgrade_with_10_percent_margin(): void
    {
        $buildings = app(BuildingService::class);

        // Never below legacy capacity (100k + 50k * lvl) at any level 0..25, and strictly non-decreasing.
        $prev = 0;
        for ($lvl = 0; $lvl <= 25; $lvl++) {
            $cap = GameConfig::capacity($lvl);
            $legacy = 100000 + $lvl * 50000;
            $this->assertGreaterThanOrEqual($legacy, $cap, "WH Lv{$lvl} below legacy");
            $this->assertGreaterThanOrEqual($prev, $cap, "WH Lv{$lvl} decreased");
            $prev = $cap;
        }

        // Key reference points: Lv19 ≈ 3.9M, Lv22 ≈ 23.3M, Lv24 ≈ 77M, Lv25 = 84M.
        $this->assertSame(3_900_000, GameConfig::capacity(19));
        $this->assertSame(23_300_000, GameConfig::capacity(22));
        $this->assertSame(77_000_000, GameConfig::capacity(24));
        $this->assertSame(84_000_000, GameConfig::capacity(25));

        // Exhaustive check: for EVERY building type, EVERY level N (1..max), and EVERY resource:
        // Warehouse at level (N - 1) MUST hold ceil(cost * 1.10).
        foreach (GameConfig::buildingTypes() as $type) {
            $max = (int) GameConfig::building($type)['max'];
            for ($n = 1; $n <= $max; $n++) {
                $whCap = GameConfig::capacity($n - 1);
                $costs = $buildings->costFor($type, $n);
                foreach ($costs as $res => $amount) {
                    if ($amount <= 0) {
                        continue;
                    }
                    $neededWithMargin = (int) ceil($amount * 1.10);
                    $this->assertGreaterThanOrEqual(
                        $neededWithMargin,
                        $whCap,
                        "WH Lv".($n - 1)." ({$whCap}) cannot hold {$type} Lv{$n} {$res} ({$amount} + 10% = {$neededWithMargin})",
                    );
                }
            }
        }
    }

    public function test_item6_warehouse_protection_scales_10_to_30_percent_and_exposes_before_and_after(): void
    {
        [$token, $city] = $this->registerCity();
        $resources = app(ResourceService::class);

        // Levels 0..10: 10% of capacity, never below legacy 1500 + 1500*lvl.
        for ($lvl = 0; $lvl <= 10; $lvl++) {
            $this->assertEqualsWithDelta(0.10, GameConfig::warehouseProtectionRatio($lvl), 0.0001);
            $expected = max(1500 + $lvl * 1500, (int) round(GameConfig::capacity($lvl) * 0.10));
            $this->assertSame($expected, $resources->protectedForLevel($city, $lvl));
        }

        // Levels 11..25: ramps smoothly from 10% to 30%, strictly increasing, never below legacy.
        $prevProt = $resources->protectedForLevel($city, 10);
        for ($lvl = 11; $lvl <= 25; $lvl++) {
            $expectedRatio = 0.10 + (0.20 * ($lvl - 10) / 15.0);
            $this->assertEqualsWithDelta($expectedRatio, GameConfig::warehouseProtectionRatio($lvl), 0.0001);
            $prot = $resources->protectedForLevel($city, $lvl);
            $this->assertGreaterThan($prevProt, $prot);
            $this->assertGreaterThanOrEqual(1500 + $lvl * 1500, $prot);
            $prevProt = $prot;
        }
        $this->assertEqualsWithDelta(0.30, GameConfig::warehouseProtectionRatio(25), 0.0001);
        $this->assertSame(25_200_000, $resources->protectedForLevel($city, 25));

        // API payload exposes current and next-level protection before/after upgrade.
        $city->buildings()->updateOrCreate(['type' => 'warehouse', 'plot' => 0], ['level' => 10]);
        $payload = $this->withToken($token)->getJson('/api/v1/city')->assertOk()->json('warehouse');
        $this->assertSame(10, $payload['level']);
        $this->assertSame(600_000, $payload['capacity']);
        $this->assertSame(60_000, $payload['protected_per_resource']);
        $this->assertSame(11, $payload['next_level']);
        $this->assertSame(650_000, $payload['next_capacity']);
        $this->assertSame($resources->protectedForLevel($city, 11), $payload['next_protected_per_resource']);
    }

    public function test_item3_and_4_iron_resource_cost_from_lv16_mine_half_quarry_and_plot9_exclusive(): void
    {
        [$token, $city] = $this->registerCity('iron@andalus.test');
        $buildings = app(BuildingService::class);
        $resources = app(ResourceService::class);

        // New city starts with iron = 0.
        $this->assertSame(0, (int) CityResource::where('city_id', $city->id)->where('resource', 'iron')->value('amount'));

        // Levels 1..15 have no iron cost; Lv16..25 have iron = 10% of wood (Palace 25 ≈ 7M).
        $this->assertArrayNotHasKey('iron', $buildings->costFor('palace', 15));
        $p16 = $buildings->costFor('palace', 16);
        $this->assertSame((int) round($p16['wood'] * 0.10), $p16['iron']);
        $p25 = $buildings->costFor('palace', 25);
        $this->assertSame((int) round($p25['wood'] * 0.10), $p25['iron']);
        $this->assertGreaterThanOrEqual(6_900_000, $p25['iron']);
        $this->assertLessThanOrEqual(7_100_000, $p25['iron']);

        // Iron mine locked before palace 15.
        $city->update(['palace_level' => 14]);
        $this->withToken($token)->postJson('/api/v1/city/buildings', ['type' => 'iron_mine', 'plot' => 9])
            ->assertStatus(422)->assertJsonPath('code', 'locked');

        // At palace 15: plot 9 rejects farm/quarry, iron_mine rejects plot 3, iron_mine succeeds on plot 9.
        $city->update(['palace_level' => 15]);
        $this->withToken($token)->postJson('/api/v1/city/buildings', ['type' => 'farm', 'plot' => 9])
            ->assertStatus(422)->assertJsonPath('code', 'plot_reserved');
        $this->withToken($token)->postJson('/api/v1/city/buildings', ['type' => 'iron_mine', 'plot' => 3])
            ->assertStatus(422)->assertJsonPath('code', 'wrong_plot');

        $res = $this->withToken($token)->postJson('/api/v1/city/buildings', ['type' => 'iron_mine', 'plot' => 9])
            ->assertOk();
        $actionId = $res->json('actions.0.id');
        $this->withToken($token)->postJson("/api/v1/city/actions/{$actionId}/speedup", ['mode' => 'free'])->assertOk();

        // Iron mine production is exactly half of a quarry at the same level.
        $ironMine = Building::where('city_id', $city->id)->where('type', 'iron_mine')->firstOrFail();
        $quarry = Building::create(['city_id' => $city->id, 'type' => 'quarry', 'plot' => 3, 'level' => 1]);
        $this->assertEqualsWithDelta(
            $resources->productionOf($quarry, $city) * 0.5,
            $resources->productionOf($ironMine, $city),
            0.001,
        );

        // Migration backfills iron=0 for any pre-existing city missing the iron row.
        DB::table('city_resources')->where('city_id', $city->id)->where('resource', 'iron')->delete();
        $migration = require database_path('migrations/2026_12_27_140000_add_iron_resource_to_existing_cities.php');
        $migration->up();
        $this->assertDatabaseHas('city_resources', ['city_id' => $city->id, 'resource' => 'iron', 'amount' => 0]);

        // Iron is never sold in shop or VIP, and existing donations/tutorial/chests do not grant iron.
        $shopJson = json_encode(GameConfig::shopConfig());
        $this->assertStringNotContainsString('"iron"', (string) $shopJson);
        $this->assertArrayNotHasKey('iron', GameConfig::allianceConfig()['donations'] ?? []);
    }

    public function test_item3_iron_map_nodes_searchable_and_gatherable(): void
    {
        [$token, $city] = $this->registerCity('irongather@andalus.test');
        $city->update(['palace_level' => 15]);
        Troop::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1], ['count' => 1000, 'wounded' => 0]);

        $tile = MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => min(490, $city->x + 2),
            'y' => $city->y,
            'type' => 'resource',
            'level' => 3,
            'remaining' => 1200,
            'data' => ['resource' => 'iron'],
        ]);

        // Map search supports resource=iron.
        $search = $this->withToken($token)->getJson('/api/v1/map/search?type=resource&level=3&resource=iron')
            ->assertOk()->json('results');
        $this->assertNotEmpty($search);
        $this->assertSame($tile->x, $search[0]['x']);
        $this->assertSame('iron', $search[0]['subtype']);

        // Gathering iron adds to city's iron stock.
        $marchRes = $this->withToken($token)->postJson('/api/v1/map/march', [
            'to_x' => $tile->x,
            'to_y' => $tile->y,
            'purpose' => 'gather',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 1000]],
        ])->assertOk();
        $arrivesAt = Carbon::parse($marchRes->json('march.arrives_at'));
        Carbon::setTestNow($arrivesAt->copy()->addSeconds(60));
        app(MarchService::class)->finishDue($city);
        $city->refresh();
        $returnsAt = $city->marches()->first()?->returns_at;
        if ($returnsAt !== null) {
            Carbon::setTestNow($returnsAt->copy()->addSecond());
            app(MarchService::class)->finishDue($city);
        }

        $ironAfter = (int) CityResource::where('city_id', $city->id)->where('resource', 'iron')->value('amount');
        $this->assertGreaterThan(0, $ironAfter);
        Carbon::setTestNow();
    }
}
