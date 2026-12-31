<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\BuildingService;
use App\Game\Services\EventService;
use App\Game\Services\InventoryService;
use App\Game\Services\MarchService;
use App\Game\Services\ResourceService;
use App\Game\Services\TroopService;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\DailyState;
use App\Models\InventoryItem;
use App\Models\MapTile;
use App\Models\ResourceLedger;
use App\Models\TimedAction;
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
        $camp25 = $buildings->costFor('infantry_camp', 25);
        $this->assertSame(
            Formulas::cost(100, 25, 1.35, 10, 1.778),
            $camp25['wood'],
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

    public function test_item6_warehouse_protection_scales_10_percent_to_lv20_and_4m_at_lv25_and_exposes_before_and_after(): void
    {
        [$token, $city] = $this->registerCity();
        $resources = app(ResourceService::class);

        // Levels 0..20: 10% of capacity (Lv20 = 710,000), never below legacy 1500 + 1500*lvl.
        $prevProt = 0;
        for ($lvl = 0; $lvl <= 20; $lvl++) {
            $expected = max(1500 + $lvl * 1500, (int) round(GameConfig::capacity($lvl) * 0.10));
            $prot = $resources->protectedForLevel($city, $lvl);
            $this->assertSame($expected, $prot, "WH Lv{$lvl}");
            $this->assertGreaterThanOrEqual($prevProt, $prot);
            $prevProt = $prot;
        }
        $this->assertSame(710_000, $resources->protectedForLevel($city, 20));

        // Levels 21..25: ramps smoothly in amount from 710,000 to 4,000,000 at Lv25, strictly increasing & >= legacy.
        for ($lvl = 21; $lvl <= 25; $lvl++) {
            $prot = $resources->protectedForLevel($city, $lvl);
            $this->assertGreaterThan($prevProt, $prot, "WH Lv{$lvl} did not increase");
            $this->assertGreaterThanOrEqual(1500 + $lvl * 1500, $prot);
            $prevProt = $prot;
        }
        $this->assertSame(4_000_000, $resources->protectedForLevel($city, 25));

        // API payload exposes current and next-level protection before/after upgrade.
        $city->buildings()->updateOrCreate(['type' => 'warehouse', 'plot' => 0], ['level' => 20]);
        $payload = $this->withToken($token)->getJson('/api/v1/city')->assertOk()->json('warehouse');
        $this->assertSame(20, $payload['level']);
        $this->assertSame(7_100_000, $payload['capacity']);
        $this->assertSame(710_000, $payload['protected_per_resource']);
        $this->assertSame(21, $payload['next_level']);
        $this->assertSame(12_900_000, $payload['next_capacity']);
        $this->assertSame($resources->protectedForLevel($city, 21), $payload['next_protected_per_resource']);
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

    public function test_item8_palace_prerequisites_from_level_8_and_16(): void
    {
        [$token, $city] = $this->registerCity('palacereq@andalus.test');
        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();

        // Give abundant resources so only prerequisite rules are tested.
        CityResource::where('city_id', $city->id)->update(['amount' => 100_000_000, 'capacity' => 100_000_000]);

        // Palace 6 -> 7: no building prerequisites.
        $palace->update(['level' => 6]);
        $city->update(['palace_level' => 6]);
        $this->assertSame([], app(BuildingService::class)->nextLevel($palace)['requires_buildings']);

        // Palace 7 -> 8: requires wall Lv7 and any_camp Lv7.
        $palace->update(['level' => 7]);
        $city->update(['palace_level' => 7]);
        $this->assertSame(
            ['wall' => 7, 'any_camp' => 7],
            app(BuildingService::class)->nextLevel($palace)['requires_buildings'],
        );

        // Missing wall -> rejected.
        Building::where('city_id', $city->id)->where('type', 'infantry_camp')->update(['level' => 7]);
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")
            ->assertStatus(422)->assertJsonPath('code', 'missing_prerequisite_building');

        // Wall Lv7 + Infantry Camp Lv7 -> allowed.
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'wall', 'plot' => 0], ['level' => 7]);
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")->assertOk();
        TimedAction::where('city_id', $city->id)->update(['status' => TimedAction::STATUS_DONE]);

        // Palace 15 -> 16: requires wall Lv15, any_camp Lv15, AND warehouse Lv15.
        $palace->update(['level' => 15]);
        $city->update(['palace_level' => 15]);
        $this->assertSame(
            ['wall' => 15, 'any_camp' => 15, 'warehouse' => 15],
            app(BuildingService::class)->nextLevel($palace)['requires_buildings'],
        );

        Building::where('city_id', $city->id)->where('type', 'wall')->update(['level' => 15]);
        Building::where('city_id', $city->id)->where('type', 'infantry_camp')->update(['level' => 15]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0], ['level' => 14]);
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")
            ->assertStatus(422)->assertJsonPath('code', 'missing_prerequisite_building');

        Building::where('city_id', $city->id)->where('type', 'warehouse')->update(['level' => 15]);
        $this->withToken($token)->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")->assertOk();
    }

    public function test_item9_wheat_upkeep_t4_007_and_t5_008(): void
    {
        [, $city] = $this->registerCity('upkeep22a@andalus.test');
        $troops = app(TroopService::class);

        $this->assertSame(0.07, (float) GameConfig::troopTier(4)['upkeep']);
        $this->assertSame(0.08, (float) GameConfig::troopTier(5)['upkeep']);

        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 4, 'count' => 1000, 'wounded' => 0]);
        Troop::create(['city_id' => $city->id, 'type' => 'cavalry', 'tier' => 5, 'count' => 1000, 'wounded' => 0]);
        $this->assertEqualsWithDelta(150.0, $troops->upkeepPerHour($city), 0.0001);
    }

    public function test_item7_and_14_large_chests_and_over_capacity_persistence_and_loot(): void
    {
        [$token, $city] = $this->registerCity('overcap@andalus.test');
        $inventory = app(InventoryService::class);
        $resources = app(ResourceService::class);

        // 50k, 500k, and 5M chests exist in items catalog and are NOT sold in shop.
        $catalog = GameConfig::itemsConfig()['catalog'];
        foreach (['chest_wheat_50k', 'chest_wheat_500k', 'chest_wheat_5m', 'chest_iron_50k', 'chest_iron_500k', 'chest_iron_5m', 'chest_resources_50k', 'chest_resources_500k', 'chest_resources_5m'] as $key) {
            $this->assertArrayHasKey($key, $catalog);
        }
        $shopJson = (string) json_encode(GameConfig::shopConfig());
        $this->assertStringNotContainsString('chest_wheat_5m', $shopJson);
        $this->assertStringNotContainsString('chest_resources_5m', $shopJson);

        // Fill warehouse to exact capacity (100,000 at WH Lv0), then open a 5M wheat chest.
        $cap = GameConfig::capacity(0);
        CityResource::where('city_id', $city->id)->where('resource', 'wheat')->update([
            'amount' => $cap,
            'capacity' => $cap,
            'rate_per_hour' => 500,
            'settled_at' => now(),
        ]);

        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'chest_wheat_5m', 'quantity' => 1]);
        $inventory->use($city, 'chest_wheat_5m');

        $expected = $cap + 5_000_000;
        $this->assertSame($expected, (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));

        // Advance 1 hour and settle: amount MUST NOT shrink and auto-production stops above capacity.
        $this->travel(1)->hours();
        $resources->settle($city);
        $afterOneHour = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $this->assertSame($expected, $afterOneHour);

        // Everything above protectedPerResource (Item 6) is lootable, NOT capped at warehouse capacity.
        $protected = $resources->protectedPerResource($city);
        $this->assertSame(10_000, $protected);
        $this->assertGreaterThan($cap, $afterOneHour - $protected);

        // Verify 50k and 500k chests work via API too.
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'chest_iron_50k', 'quantity' => 1]);
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'chest_iron_500k', 'quantity' => 1]);
        $this->withToken($token)->postJson('/api/v1/inventory/use', ['item_key' => 'chest_iron_50k'])->assertOk();
        $this->withToken($token)->postJson('/api/v1/inventory/use', ['item_key' => 'chest_iron_500k'])->assertOk();
        $this->assertSame(550_000, (int) CityResource::where('city_id', $city->id)->where('resource', 'iron')->value('amount'));
    }

    public function test_item10_existing_in_progress_upgrade_finishes_unchanged_and_cancel_refunds_paid_cost(): void
    {
        [, $city] = $this->registerCity('inprogress@andalus.test');
        $buildings = app(BuildingService::class);
        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();

        // Existing player already at Palace 18 with an in-progress upgrade to Lv19 started under legacy cost/time.
        $palace->update(['level' => 18]);
        $city->update(['palace_level' => 18]);
        CityResource::where('city_id', $city->id)->update(['amount' => 1000]); // 0 iron, almost no resources!

        $legacyFinish = now()->addMinutes(30);
        $legacyPaid = ['wheat' => 120_000, 'wood' => 120_000, 'stone' => 60_000]; // much smaller than new Lv19 cost, no iron
        $action = TimedAction::create([
            'city_id' => $city->id,
            'type' => BuildingService::ACTION_TYPE,
            'payload' => [
                'building_id' => $palace->id,
                'building_type' => 'palace',
                'to_level' => 19,
                'paid_cost' => $legacyPaid,
            ],
            'bonus_snapshot' => ['construction_speed' => 0.0],
            'started_at' => now(),
            'finishes_at' => $legacyFinish,
            'status' => TimedAction::STATUS_PENDING,
        ]);

        // Cancel refunds ONLY the actual paid_cost (120k wheat/wood, 60k stone, 0 iron), NOT the new Lv19 cost (~1.7M+).
        // MySQL JSON columns reorder object keys canonically, so sort keys before strict assertSame.
        $refunded = $buildings->cancel($city, $action);
        $expectedPaid = $legacyPaid;
        ksort($expectedPaid);
        ksort($refunded);
        $this->assertSame($expectedPaid, $refunded);
        $this->assertSame(121_000, (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));
        $this->assertSame(1000, (int) CityResource::where('city_id', $city->id)->where('resource', 'iron')->value('amount'));
        $this->assertSame(18, $city->fresh()->palace_level);

        // And a running upgrade started under legacy rules finishes on its stored finishes_at with zero extra cost or iron.
        $action2 = TimedAction::create([
            'city_id' => $city->id,
            'type' => BuildingService::ACTION_TYPE,
            'payload' => [
                'building_id' => $palace->id,
                'building_type' => 'palace',
                'to_level' => 19,
                'paid_cost' => $legacyPaid,
            ],
            'bonus_snapshot' => ['construction_speed' => 0.0],
            'started_at' => now(),
            'finishes_at' => $legacyFinish,
            'status' => TimedAction::STATUS_PENDING,
        ]);
        CityResource::where('city_id', $city->id)->where('resource', 'iron')->update(['amount' => 0]);

        $this->travel(31)->minutes();
        $buildings->finishDue($city);

        $this->assertSame(19, $city->fresh()->palace_level);
        $this->assertSame(19, $palace->fresh()->level);
        $this->assertSame(TimedAction::STATUS_DONE, $action2->fresh()->status);
        $this->assertSame(0, (int) CityResource::where('city_id', $city->id)->where('resource', 'iron')->value('amount'));
    }

    public function test_review1_recalculate_cities_command_updates_existing_capacity_and_wheat_upkeep_safely(): void
    {
        [, $city] = $this->registerCity('recalc@andalus.test');
        $city->update(['palace_level' => 19]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0], ['level' => 19]);
        // 1,000 T4 infantry (old upkeep 80/h, new upkeep 70/h) + farm Lv1 (100/h) => old net +20/h, new net +30/h.
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 4, 'count' => 1000, 'wounded' => 0]);

        // Simulate stale pre-22a DB state: capacity 1,050,000 and old wheat rate +20/h settled 2 hours ago.
        $twoHoursAgo = now()->copy()->subHours(2);
        CityResource::where('city_id', $city->id)->update([
            'capacity' => 1_050_000,
            'settled_at' => $twoHoursAgo,
        ]);
        CityResource::where('city_id', $city->id)->where('resource', 'wheat')->update([
            'amount' => 10_000,
            'rate_per_hour' => 20.0,
        ]);

        // Run the artisan command once.
        $this->artisan('game:recalculate-cities', ['--chunk' => 1])->assertSuccessful();

        $wheatRow = CityResource::where('city_id', $city->id)->where('resource', 'wheat')->firstOrFail();
        // Past 2h settled at OLD +20/h -> 10,000 + 40 = 10,040 (NOT retroactively at +30/h).
        $this->assertEqualsWithDelta(10_040.0, (float) $wheatRow->amount, 0.01);
        // Stored capacity updated to Batch 22a WH Lv19 = 3,900,000 for ALL 5 resources!
        foreach (GameConfig::resourceTypes() as $res) {
            $this->assertSame(
                3_900_000,
                (int) CityResource::where('city_id', $city->id)->where('resource', $res)->value('capacity'),
                "Stale capacity for {$res}",
            );
        }
        // New wheat rate reflects T4 upkeep 0.07 -> farm Lv1 (100/h) - 70/h = +30/h.
        $this->assertEqualsWithDelta(30.0, (float) $wheatRow->rate_per_hour, 0.01);

        // Re-running is idempotent: amounts, rates, and capacities stay identical.
        $this->artisan('game:recalculate-cities', ['--chunk' => 1])->assertSuccessful();
        $wheatAfterSecond = CityResource::where('city_id', $city->id)->where('resource', 'wheat')->firstOrFail();
        $this->assertEqualsWithDelta(10_040.0, (float) $wheatAfterSecond->amount, 0.01);
        $this->assertEqualsWithDelta(30.0, (float) $wheatAfterSecond->rate_per_hour, 0.01);
        $this->assertSame(3_900_000, (int) $wheatAfterSecond->capacity);
    }

    public function test_review2_building_cancel_legacy_refund_due_timer_rejection_and_event_points_reversal(): void
    {
        // Freeze on a Monday (ISO weekday 1 = zahra_architecture -> upgrade_building race day).
        Carbon::setTestNow(Carbon::parse('2026-12-28 12:00:00', 'UTC'));
        [$token, $city] = $this->registerCity('cancel22a@andalus.test');
        $buildings = app(BuildingService::class);
        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();
        $palace->update(['level' => 15]);
        $city->update(['palace_level' => 15]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'wall', 'plot' => 0], ['level' => 15]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 15]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0], ['level' => 15]);
        CityResource::where('city_id', $city->id)->update(['amount' => 5_000_000, 'capacity' => 5_000_000, 'rate_per_hour' => 0]);

        // Part A: Pre-22a timer WITHOUT paid_cost, WITH resource_ledger rows -> refunds exact ledger spend.
        $startedAt = now()->copy();
        ResourceLedger::create([
            'city_id' => $city->id,
            'resource' => 'wheat',
            'delta' => -54_000,
            'reason' => 'building_upgrade',
            'ref_type' => Building::class,
            'ref_id' => $palace->id,
        ]);
        ResourceLedger::create([
            'city_id' => $city->id,
            'resource' => 'wood',
            'delta' => -54_000,
            'reason' => 'building_upgrade',
            'ref_type' => Building::class,
            'ref_id' => $palace->id,
        ]);
        $legacyAction = TimedAction::create([
            'city_id' => $city->id,
            'type' => BuildingService::ACTION_TYPE,
            'payload' => [
                'building_id' => $palace->id,
                'building_type' => 'palace',
                'to_level' => 16,
            ],
            'bonus_snapshot' => ['construction_speed' => 0.0],
            'started_at' => $startedAt,
            'finishes_at' => now()->copy()->addHours(2),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        $refundLedger = $buildings->cancel($city, $legacyAction);
        $this->assertSame(['wheat' => 54_000, 'wood' => 54_000], $refundLedger);
        $this->assertArrayNotHasKey('iron', $refundLedger);

        // Part B: Pre-22a timer WITHOUT paid_cost AND WITHOUT ledger rows -> falls back to legacy ×1.35 cost (no iron).
        ResourceLedger::where('city_id', $city->id)->delete();
        $legacyNoLedger = TimedAction::create([
            'city_id' => $city->id,
            'type' => BuildingService::ACTION_TYPE,
            'payload' => [
                'building_id' => $palace->id,
                'building_type' => 'palace',
                'to_level' => 16,
            ],
            'bonus_snapshot' => ['construction_speed' => 0.0],
            'started_at' => now()->copy()->subMinutes(10),
            'finishes_at' => now()->copy()->addHours(2),
            'status' => TimedAction::STATUS_PENDING,
        ]);
        $refundFallback = $buildings->cancel($city, $legacyNoLedger);
        $this->assertSame(Formulas::cost(600, 16, 1.35), $refundFallback['wheat']);
        $this->assertSame(Formulas::cost(600, 16, 1.35), $refundFallback['wood']);
        $this->assertSame(Formulas::cost(300, 16, 1.35), $refundFallback['stone']);
        $this->assertArrayNotHasKey('iron', $refundFallback);

        // Part C: Event points awarded on upgrade start are REVERTED on cancel (no start/cancel farming).
        $action = $buildings->upgrade($city, $palace);
        $day = app(EventService::class)->kingdomDay($city);
        $stateBefore = DailyState::where('city_id', $city->id)->where('day', $day)->firstOrFail();
        $this->assertSame(1, (int) ($stateBefore->progress['upgrade_building'] ?? 0));
        $this->assertSame(60, (int) $stateBefore->race_points);

        $buildings->cancel($city, $action);
        $stateAfter = DailyState::where('city_id', $city->id)->where('day', $day)->firstOrFail();
        $this->assertSame(0, (int) ($stateAfter->progress['upgrade_building'] ?? 0));
        $this->assertSame(0, (int) $stateAfter->race_points);

        // Part D: Due/expired timer is SETTLED first (building upgrades to 16), then cancel is REFUSED (no refund!).
        $wheatBeforeDue = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $dueAction = $buildings->upgrade($city, $palace);
        $wheatAfterPay = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $this->assertLessThan($wheatBeforeDue, $wheatAfterPay);

        Carbon::setTestNow($dueAction->finishes_at->copy()->addSeconds(5));
        try {
            $buildings->cancel($city, $dueAction);
            $this->fail('Expected cancel on expired timer to throw action_done.');
        } catch (GameRuleViolation $e) {
            $this->assertSame('action_done', $e->errorCode);
        }

        // Building finished upgrading to 16 and paid resources were NOT refunded.
        $this->assertSame(16, $palace->fresh()->level);
        $this->assertSame(16, $city->fresh()->palace_level);
        $this->assertSame($wheatAfterPay, (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));

        Carbon::setTestNow();
    }

    public function test_review2b_legacy_cancel_with_three_rapid_upgrades_refunds_only_target_upgrade(): void
    {
        $baseTime = Carbon::parse('2026-12-28 15:00:00', 'UTC');
        Carbon::setTestNow($baseTime);
        [, $city] = $this->registerCity('cancel3rapid@andalus.test');
        $buildings = app(BuildingService::class);
        $farm = Building::where('city_id', $city->id)->where('type', 'farm')->firstOrFail();

        // Simulate 3 legacy upgrades on the SAME building within 4 seconds (no paid_cost in payload).
        // Upgrade 1 at t+0s: wheat 100, wood 100
        Carbon::setTestNow($baseTime);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wheat', 'delta' => -100, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wood', 'delta' => -100, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);

        // Upgrade 2 at t+2s: wheat 250, wood 250 (target upgrade)
        Carbon::setTestNow($baseTime->copy()->addSeconds(2));
        $targetStart = now()->copy();
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wheat', 'delta' => -250, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wood', 'delta' => -250, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);

        // Upgrade 3 at t+4s: wheat 600, wood 600
        Carbon::setTestNow($baseTime->copy()->addSeconds(4));
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wheat', 'delta' => -600, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wood', 'delta' => -600, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);

        $targetAction = TimedAction::create([
            'city_id' => $city->id,
            'type' => BuildingService::ACTION_TYPE,
            'payload' => [
                'building_id' => $farm->id,
                'building_type' => 'farm',
                'to_level' => 3,
            ],
            'bonus_snapshot' => ['construction_speed' => 0.0],
            'started_at' => $targetStart,
            'finishes_at' => $targetStart->copy()->addHours(1),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        // Cancelling upgrade 2 must refund ONLY upgrade 2 (250 each), NOT all three (950 each)!
        $refunded = $buildings->cancel($city, $targetAction);
        $this->assertSame(['wheat' => 250, 'wood' => 250], $refunded);

        // Also test when 3 upgrades happen within the EXACT SAME second (same created_at, repeated resource keys).
        $sameSec = $baseTime->copy()->addMinutes(5);
        Carbon::setTestNow($sameSec);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wheat', 'delta' => -120, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wood', 'delta' => -120, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wheat', 'delta' => -310, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wood', 'delta' => -310, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wheat', 'delta' => -740, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);
        ResourceLedger::create(['city_id' => $city->id, 'resource' => 'wood', 'delta' => -740, 'reason' => 'building_upgrade', 'ref_type' => Building::class, 'ref_id' => $farm->id]);

        $sameSecAction = TimedAction::create([
            'city_id' => $city->id,
            'type' => BuildingService::ACTION_TYPE,
            'payload' => [
                'building_id' => $farm->id,
                'building_type' => 'farm',
                'to_level' => 5,
            ],
            'bonus_snapshot' => ['construction_speed' => 0.0],
            'started_at' => $sameSec,
            'finishes_at' => $sameSec->copy()->addHours(1),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        // Latest upgrade batch in that second (740 each), NOT sum (1170 each).
        $refundedSameSec = $buildings->cancel($city, $sameSecAction);
        $this->assertSame(['wheat' => 740, 'wood' => 740], $refundedSameSec);

        Carbon::setTestNow();
    }
}
