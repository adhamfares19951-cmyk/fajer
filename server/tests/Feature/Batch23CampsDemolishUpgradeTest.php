<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Services\BonusResolver;
use App\Game\Services\BuildingService;
use App\Game\Services\CityPowerService;
use App\Game\Services\TroopService;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Kingdom;
use App\Models\Research;
use App\Models\TimedAction;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Batch23CampsDemolishUpgradeTest extends TestCase
{
    use RefreshDatabase;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    /** @return array{user: User, city: City} */
    private function createPlayer(string $email = 'b23@andalus.test', int $palace = 10): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'قائد المعسكرات',
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);
        $city = $user->currentCity();

        $city->palace_level = $palace;
        $city->save();
        Building::where('city_id', $city->id)->where('type', 'palace')->update(['level' => $palace]);
        CityResource::where('city_id', $city->id)->update(['amount' => 5_000_000, 'capacity' => 10_000_000]);

        return ['user' => $user, 'city' => $city->fresh()];
    }

    public function test_migration_splits_legacy_barracks_into_four_camps_with_zero_power_jump_and_zero_loss(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));
        ['city' => $city] = $this->createPlayer('migrate@andalus.test', 12);

        // Simulate a legacy pre-Batch-23 city: single barracks Lv11, existing troops, running train & upgrade.
        Building::where('city_id', $city->id)->whereIn('type', GameConfig::campTypes())->delete();
        $barracksId = DB::table('buildings')->insertGetId([
            'city_id' => $city->id,
            'type' => 'barracks',
            'plot' => 0,
            'level' => 11,
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 2, 'count' => 500, 'wounded' => 20]);
        $trainFinish = now()->addMinutes(15);
        $trainTimer = TimedAction::create([
            'city_id' => $city->id,
            'type' => TroopService::TRAIN_ACTION,
            'payload' => ['troop_type' => 'cavalry', 'tier' => 2, 'count' => 300],
            'bonus_snapshot' => ['training_speed' => 0.0],
            'started_at' => now(),
            'finishes_at' => $trainFinish,
            'status' => TimedAction::STATUS_PENDING,
        ]);
        $upgradeTimer = TimedAction::create([
            'city_id' => $city->id,
            'type' => BuildingService::ACTION_TYPE,
            'payload' => ['building_id' => $barracksId, 'building_type' => 'barracks', 'to_level' => 12],
            'bonus_snapshot' => ['construction_speed' => 0.0],
            'started_at' => now(),
            'finishes_at' => now()->addHours(2),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        // Legacy barracks power at Lv11 = 10 * 11^2 = 1210.
        $legacyCampPower = Formulas::power(10, 11);

        // Remove marker so we can run the migration cleanly in test.
        DB::table('data_migrations')->where('key', 'batch23_split_barracks_into_four_camps')->delete();
        $migration = require database_path('migrations/2026_12_31_100000_split_barracks_into_four_camps.php');
        $migration->up();

        // All 4 camps exist at level 11, infantry_camp kept original id, no legacy barracks left.
        $this->assertDatabaseMissing('buildings', ['city_id' => $city->id, 'type' => 'barracks']);
        foreach (GameConfig::campTypes() as $campType) {
            $b = Building::where('city_id', $city->id)->where('type', $campType)->first();
            $this->assertNotNull($b, "Missing {$campType}");
            $this->assertSame(11, (int) $b->level);
        }
        $this->assertSame($barracksId, (int) Building::where('city_id', $city->id)->where('type', 'infantry_camp')->value('id'));

        // Exact zero power jump across every single level 1..25 (3+3+2+2 = 10), with the weights
        // and the level² curve of that batch. Batch 23b-1 then moved to its own curve.
        $batch23Weights = ['infantry_camp' => 3, 'archery_camp' => 2, 'cavalry_camp' => 3, 'siege_workshop' => 2];
        $this->assertEqualsCanonicalizing(GameConfig::campTypes(), array_keys($batch23Weights));
        for ($lvl = 1; $lvl <= 25; $lvl++) {
            $sum4 = array_sum(array_map(
                fn (string $t) => Formulas::power($batch23Weights[$t], $lvl),
                GameConfig::campTypes(),
            ));
            $this->assertSame(Formulas::power(10, $lvl), $sum4, "Power jump at level {$lvl}");
        }
        $migratedCampPower = Building::where('city_id', $city->id)
            ->whereIn('type', GameConfig::campTypes())
            ->get()
            ->sum(fn (Building $b) => Formulas::power($batch23Weights[$b->type], $b->level));
        $this->assertSame($legacyCampPower, $migratedCampPower);

        // Troops and running training timer untouched; barracks upgrade points to infantry_camp.
        $this->assertSame(500, (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 2)->value('count'));
        $this->assertSame($trainFinish->timestamp, $trainTimer->fresh()->finishes_at->timestamp);
        $this->assertSame('infantry_camp', $upgradeTimer->fresh()->payload['building_type']);

        // Re-running migration is idempotent.
        $migration->up();
        $this->assertSame(4, Building::where('city_id', $city->id)->whereIn('type', GameConfig::campTypes())->count());
    }

    public function test_four_parallel_camps_train_simultaneously_and_camp_speed_bonus_applies_only_to_own_type(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));
        ['city' => $city] = $this->createPlayer('parallel@andalus.test', 15);

        // Set distinct levels: infantry_camp Lv10 (+10% speed), archery_camp Lv1 (+1%), cavalry_camp Lv5 (+5%), siege_workshop Lv5 (+5%).
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 10]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'archery_camp', 'plot' => 0], ['level' => 1]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'cavalry_camp', 'plot' => 0], ['level' => 5]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'siege_workshop', 'plot' => 0], ['level' => 5]);
        Research::create(['city_id' => $city->id, 'tech_key' => 'siege_engineering', 'level' => 1]);

        $bonuses = app(BonusResolver::class);
        $this->assertEqualsWithDelta(0.10, $bonuses->forStat($city, 'training_speed', ['troop_type' => 'infantry']), 0.0001);
        $this->assertEqualsWithDelta(0.01, $bonuses->forStat($city, 'training_speed', ['troop_type' => 'archer']), 0.0001);
        $this->assertEqualsWithDelta(0.05, $bonuses->forStat($city, 'training_speed', ['troop_type' => 'cavalry']), 0.0001);
        // Zero combat bonus from camps.
        $this->assertSame(0.0, $bonuses->forStat($city, 'infantry_attack', ['troop_type' => 'infantry']));
        $this->assertSame(0.0, $bonuses->forStat($city, 'infantry_defense', ['troop_type' => 'infantry']));

        // Train all 4 types in parallel -> all 4 succeed!
        foreach (['infantry', 'archer', 'cavalry', 'siege'] as $type) {
            $this->postJson('/api/v1/city/troops/train', [
                'type' => $type,
                'tier' => 1,
                'count' => 100,
            ])->assertOk();
        }

        // A second queue in the same camp (infantry) is rejected.
        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 1,
            'count' => 50,
        ])->assertStatus(422)->assertJsonPath('code', 'training_busy');

        $cityPayload = $this->getJson('/api/v1/city')->assertOk()->json();
        $this->assertCount(4, $cityPayload['army']['train_actions']);

        // Verify infantry (Lv10, +10% speed) finishes faster than archer (Lv1, +1% speed) for identical 100 T1 count.
        $infAction = collect($cityPayload['army']['train_actions'])->firstWhere('troop_type', 'infantry');
        $arcAction = collect($cityPayload['army']['train_actions'])->firstWhere('troop_type', 'archer');
        $infSec = (int) round(Carbon::parse($infAction['started_at'])->diffInSeconds(Carbon::parse($infAction['finishes_at'])));
        $arcSec = (int) round(Carbon::parse($arcAction['started_at'])->diffInSeconds(Carbon::parse($arcAction['finishes_at'])));
        // Base 100 * 2.6 = 260s -> infantry ceil(260/1.10)=237s, archer ceil(260/1.01)=258s.
        $this->assertSame(237, $infSec);
        $this->assertSame(258, $arcSec);
    }

    public function test_palace_prerequisite_accepts_any_single_camp_at_previous_level(): void
    {
        ['city' => $city] = $this->createPlayer('palacecamp@andalus.test', 7);

        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'wall', 'plot' => 0], ['level' => 7]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 1]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'cavalry_camp', 'plot' => 0], ['level' => 7]);

        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();

        // Even though infantry_camp is only Lv1, cavalry_camp Lv7 satisfies `any_camp => 7`!
        $this->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")->assertOk();
    }

    public function test_troop_upgrade_costs_difference_only_is_faster_and_reserves_lower_tier_troops(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));
        ['city' => $city] = $this->createPlayer('upgrade@andalus.test', 12);

        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 10]); // unlocks T1..T3
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 300, 'wounded' => 50]);

        $troops = app(TroopService::class);
        $expectedCost = $troops->upgradeCost('infantry', 1, 2, 100);
        $t2Cost = $troops->trainingCost('infantry', 2, 100);
        $t1Cost = $troops->trainingCost('infantry', 1, 100);
        $this->assertSame($t2Cost['wheat'] - $t1Cost['wheat'], $expectedCost['wheat']);
        $this->assertSame($t2Cost['wood'] - $t1Cost['wood'], $expectedCost['wood']);

        // Upgrade time is the exact difference: (4.8 - 2.6) * 100 = 220s base, /1.10 = 200s.
        $upgradeSec = $troops->upgradeSeconds(1, 2, 100, $city, 'infantry');
        $freshT2Sec = $troops->trainingSeconds(2, 100, $city, 'infantry');
        $this->assertSame(200, $upgradeSec);
        $this->assertLessThan($freshT2Sec, $upgradeSec);

        // Rejects locked tier (T4 requires camp Lv16) and invalid tier direction.
        $this->postJson('/api/v1/city/troops/upgrade', [
            'type' => 'infantry', 'from_tier' => 1, 'to_tier' => 4, 'count' => 50,
        ])->assertStatus(422)->assertJsonPath('code', 'barracks_too_low');
        $this->postJson('/api/v1/city/troops/upgrade', [
            'type' => 'infantry', 'from_tier' => 2, 'to_tier' => 2, 'count' => 50,
        ])->assertStatus(422)->assertJsonPath('code', 'invalid_upgrade_tier');

        // Rejects upgrading more than living troops in city (300 living; 50 wounded don't count).
        $this->postJson('/api/v1/city/troops/upgrade', [
            'type' => 'infantry', 'from_tier' => 1, 'to_tier' => 2, 'count' => 301,
        ])->assertStatus(422)->assertJsonPath('code', 'not_enough_troops');

        $wheatBefore = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $woodBefore = (int) CityResource::where('city_id', $city->id)->where('resource', 'wood')->value('amount');

        $res = $this->postJson('/api/v1/city/troops/upgrade', [
            'type' => 'infantry',
            'from_tier' => 1,
            'to_tier' => 2,
            'count' => 100,
        ])->assertOk()->json();

        // Paid exact difference only; 100 T1 immediately reserved (300 -> 200); camp queue busy for infantry.
        $this->assertSame($wheatBefore - $expectedCost['wheat'], (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));
        $this->assertSame($woodBefore - $expectedCost['wood'], (int) CityResource::where('city_id', $city->id)->where('resource', 'wood')->value('amount'));
        $this->assertSame(200, (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count'));
        $this->assertCount(1, $res['army']['upgrade_actions']);

        // Cannot train in infantry_camp while it is upgrading infantry.
        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry', 'tier' => 1, 'count' => 10,
        ])->assertStatus(422)->assertJsonPath('code', 'training_busy');

        // Advance past upgrade time -> 100 T2 arrive, power increases.
        Carbon::setTestNow(now()->addSeconds(210));
        $after = $this->getJson('/api/v1/city')->assertOk()->json();
        $this->assertCount(0, $after['army']['upgrade_actions']);
        $this->assertSame(200, (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count'));
        $this->assertSame(100, (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 2)->value('count'));
        $this->assertSame(app(CityPowerService::class)->totalPower($city->fresh()), (int) $city->fresh()->power);
    }

    public function test_training_low_and_upgrading_never_beats_training_directly(): void
    {
        $troops = app(TroopService::class);
        $count = 1000;
        $top = max(array_map('intval', array_keys(config('game.troops.tiers'))));
        $this->assertSame(5, $top);

        foreach (GameConfig::troopTypes() as $type) {
            for ($from = 1; $from < $top; $from++) {
                for ($to = $from + 1; $to <= $top; $to++) {
                    $directSeconds = $troops->trainingSeconds($to, $count);
                    $directCost = $troops->trainingCost($type, $to, $count);

                    // One jump, then tier by tier.
                    foreach ([[$from, $to], range($from, $to)] as $path) {
                        $seconds = $troops->trainingSeconds($from, $count);
                        $cost = $troops->trainingCost($type, $from, $count);
                        for ($i = 1; $i < count($path); $i++) {
                            $seconds += $troops->upgradeSeconds($path[$i - 1], $path[$i], $count);
                            foreach ($troops->upgradeCost($type, $path[$i - 1], $path[$i], $count) as $res => $amount) {
                                $cost[$res] += $amount;
                            }
                        }

                        $label = "{$type} T{$from} -> T{$to} via ".implode(',', $path);
                        $this->assertGreaterThanOrEqual($directSeconds, $seconds, $label);
                        foreach ($directCost as $res => $amount) {
                            $this->assertGreaterThanOrEqual($amount, $cost[$res], "{$label} {$res}");
                        }
                    }
                }
            }
        }
    }

    public function test_demolish_enforces_protections_caps_time_at_30min_and_refunds_properly(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-31 12:00:00'));
        ['city' => $city] = $this->createPlayer('demolish@andalus.test', 20);

        $palace = Building::where('city_id', $city->id)->where('type', 'palace')->firstOrFail();
        $infCamp = Building::where('city_id', $city->id)->where('type', 'infantry_camp')->firstOrFail();
        $wall = Building::create(['city_id' => $city->id, 'type' => 'wall', 'plot' => 0, 'level' => 5]);
        $warehouse = Building::create(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0, 'level' => 5]);
        $ironMine = Building::create(['city_id' => $city->id, 'type' => 'iron_mine', 'plot' => 9, 'level' => 3]);

        // Protected buildings cannot be demolished.
        foreach ([$palace, $infCamp, $wall, $warehouse, $ironMine] as $protected) {
            $this->postJson("/api/v1/city/buildings/{$protected->id}/demolish")
                ->assertStatus(422)
                ->assertJsonPath('code', 'protected_building');
        }

        // Busy camp cannot be demolished.
        $archery = Building::create(['city_id' => $city->id, 'type' => 'archery_camp', 'plot' => 0, 'level' => 5]);
        $this->postJson('/api/v1/city/troops/train', ['type' => 'archer', 'tier' => 1, 'count' => 10])->assertOk();
        $this->postJson("/api/v1/city/buildings/{$archery->id}/demolish")
            ->assertStatus(422)
            ->assertJsonPath('code', 'building_busy');

        // Resource building (farm Lv1 -> Lv0 deleted): 0% refund, plot becomes free, production drops.
        $farm = Building::where('city_id', $city->id)->where('type', 'farm')->firstOrFail();
        $wheatBefore = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $demolishFarm = $this->postJson("/api/v1/city/buildings/{$farm->id}/demolish")->assertOk()->json();
        $farmAction = collect($demolishFarm['actions'])->firstWhere('type', BuildingService::DEMOLISH_ACTION);
        $this->assertNotNull($farmAction);
        $this->assertSame(0, $farmAction['to_level']);

        Carbon::setTestNow(Carbon::parse($farmAction['finishes_at'])->addSecond());
        $afterFarm = $this->getJson('/api/v1/city')->assertOk()->json();
        $this->assertDatabaseMissing('buildings', ['id' => $farm->id]);
        // Plot 1 is now free.
        $plot1 = collect($afterFarm['plots'])->firstWhere('plot', 1);
        $this->assertNull($plot1['building_id']);
        // 0% refund for resource buildings (no resource_ledger demolish credit).
        $this->assertDatabaseMissing('resource_ledger', ['city_id' => $city->id, 'reason' => 'building_demolish']);
        $this->assertGreaterThanOrEqual($wheatBefore, (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));

        // Non-resource high-level building (market Lv20 -> Lv19): 50% time capped at 30 min (1800s), 10% refund!
        $market = Building::create(['city_id' => $city->id, 'type' => 'market', 'plot' => 0, 'level' => 20]);
        $buildings = app(BuildingService::class);
        $expectedRefund = $buildings->demolishRefundFor('market', 20);
        $this->assertGreaterThan(0, $expectedRefund['wood'] ?? 0);

        $woodBefore = (int) CityResource::where('city_id', $city->id)->where('resource', 'wood')->value('amount');
        $demolishMarket = $this->postJson("/api/v1/city/buildings/{$market->id}/demolish")->assertOk()->json();
        $mAction = collect($demolishMarket['actions'])->firstWhere('type', BuildingService::DEMOLISH_ACTION);
        $mDuration = Carbon::parse($mAction['started_at'])->diffInSeconds(Carbon::parse($mAction['finishes_at']));
        $this->assertLessThanOrEqual(1800, $mDuration);
        $this->assertSame(19, $mAction['to_level']);

        Carbon::setTestNow(Carbon::parse($mAction['finishes_at'])->addSecond());
        $this->getJson('/api/v1/city')->assertOk();
        $this->assertSame(19, (int) $market->fresh()->level);
        $this->assertDatabaseHas('resource_ledger', [
            'city_id' => $city->id,
            'resource' => 'wood',
            'reason' => 'building_demolish',
            'delta' => $expectedRefund['wood'],
        ]);
        $this->assertGreaterThanOrEqual($woodBefore + $expectedRefund['wood'], (int) CityResource::where('city_id', $city->id)->where('resource', 'wood')->value('amount'));
    }
}
