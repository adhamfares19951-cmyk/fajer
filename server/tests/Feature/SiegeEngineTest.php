<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Services\BonusResolver;
use App\Game\Services\TroopService;
use App\Models\Building;
use App\Models\City;
use App\Models\EmirItem;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\Research;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class SiegeEngineTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(int $barracksLevel = 5, int $hospitalLevel = 1): City
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'مهندس الحصار',
            'email' => 'siege@andalus.test',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', 'siege@andalus.test')->firstOrFail();
        Sanctum::actingAs($user);
        $city = $user->currentCity();

        $city->buildings()->updateOrCreate(
            ['type' => 'siege_workshop', 'plot' => Building::INSIDE_WALL],
            ['level' => $barracksLevel],
        );
        $city->buildings()->updateOrCreate(
            ['type' => 'hospital', 'plot' => Building::INSIDE_WALL],
            ['level' => $hospitalLevel],
        );

        foreach (['wheat', 'wood', 'stone', 'dinar'] as $res) {
            $city->resources()->where('resource', $res)->update(['amount' => 50000]);
        }

        return $city->fresh();
    }

    public function test_siege_training_requires_research_uses_no_wheat_and_has_zero_upkeep(): void
    {
        $city = $this->createPlayer(barracksLevel: 5);

        // Training siege before researching siege_engineering Lv1 is rejected.
        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'siege',
            'tier' => 1,
            'count' => 10,
        ])->assertStatus(422)
            ->assertJsonPath('code', 'research_required');

        // Complete siege_engineering Lv1 -> training succeeds.
        Research::create([
            'city_id' => $city->id,
            'tech_key' => 'siege_engineering',
            'level' => 1,
        ]);

        $wheatBefore = (float) $city->resources()->where('resource', 'wheat')->value('amount');
        $woodBefore = (float) $city->resources()->where('resource', 'wood')->value('amount');
        $stoneBefore = (float) $city->resources()->where('resource', 'stone')->value('amount');
        $dinarBefore = (float) $city->resources()->where('resource', 'dinar')->value('amount');

        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'siege',
            'tier' => 1,
            'count' => 10,
        ])->assertOk();

        // Siege training consumes wood, stone, dinar — ZERO wheat.
        $this->assertEqualsWithDelta($wheatBefore, (float) $city->resources()->where('resource', 'wheat')->value('amount'), 1.0);
        $this->assertLessThan($woodBefore, (float) $city->resources()->where('resource', 'wood')->value('amount'));
        $this->assertLessThan($stoneBefore, (float) $city->resources()->where('resource', 'stone')->value('amount'));
        $this->assertLessThan($dinarBefore, (float) $city->resources()->where('resource', 'dinar')->value('amount'));

        // Finish training timer -> siege units added, wheat upkeep remains 0.
        Carbon::setTestNow(now()->addHours(2));
        app(TroopService::class)->finishDue($city);
        Carbon::setTestNow();

        $this->assertSame(10, (int) Troop::where('city_id', $city->id)->where('type', 'siege')->where('tier', 1)->value('count'));
        $this->assertSame(0.0, app(TroopService::class)->upkeepPerHour($city));
    }

    public function test_siege_repair_uses_hospital_queue_with_wood_and_stone_only(): void
    {
        $city = $this->createPlayer(barracksLevel: 5, hospitalLevel: 2);

        Troop::create([
            'city_id' => $city->id,
            'type' => 'siege',
            'tier' => 1,
            'count' => 10,
            'wounded' => 20,
        ]);

        $cost = app(TroopService::class)->healingCost('siege', 1, 10);
        $this->assertSame(0, $cost['wheat']);
        $this->assertSame(0, $cost['dinar']);
        $this->assertGreaterThan(0, $cost['wood']);
        $this->assertGreaterThan(0, $cost['stone']);

        $wheatBefore = (float) $city->resources()->where('resource', 'wheat')->value('amount');
        $woodBefore = (float) $city->resources()->where('resource', 'wood')->value('amount');
        $stoneBefore = (float) $city->resources()->where('resource', 'stone')->value('amount');
        $dinarBefore = (float) $city->resources()->where('resource', 'dinar')->value('amount');

        $this->postJson('/api/v1/city/troops/heal', [
            'type' => 'siege',
            'tier' => 1,
            'count' => 10,
        ])->assertOk();

        // Repair consumes ONLY wood & stone (0 wheat, 0 dinar).
        $this->assertEqualsWithDelta($wheatBefore, (float) $city->resources()->where('resource', 'wheat')->value('amount'), 1.0);
        $this->assertEqualsWithDelta($dinarBefore, (float) $city->resources()->where('resource', 'dinar')->value('amount'), 1.0);
        $this->assertEqualsWithDelta($woodBefore - $cost['wood'], (float) $city->resources()->where('resource', 'wood')->value('amount'), 1.0);
        $this->assertEqualsWithDelta($stoneBefore - $cost['stone'], (float) $city->resources()->where('resource', 'stone')->value('amount'), 1.0);

        // CityResource exposes is_machine = true and 5 Andalusian tier names.
        $cityPayload = $this->getJson('/api/v1/city')->assertOk();
        $siegeDef = collect($cityPayload->json('army.types'))->firstWhere('type', 'siege');
        $this->assertTrue($siegeDef['is_machine']);
        $this->assertSame('battering_ram', $siegeDef['tier_names']['1']);
        $this->assertSame('siege_tower', $siegeDef['tier_names']['5']);
    }

    public function test_siege_march_slows_speed_proportionally_and_increases_load(): void
    {
        $city = $this->createPlayer();
        $city->update(['palace_level' => 10]); // 3 march slots

        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 100, 'wounded' => 0]);
        Troop::create(['city_id' => $city->id, 'type' => 'siege', 'tier' => 1, 'count' => 100, 'wounded' => 0]);

        $targetX = $city->x + 20;
        $targetY = $city->y;
        MapTile::updateOrCreate(
            ['kingdom_id' => $city->kingdom_id, 'x' => $targetX, 'y' => $targetY],
            ['type' => 'resource', 'resource' => 'wood', 'level' => 3, 'remaining' => 50000],
        );

        // March 1: 50 infantry (0% siege).
        $mInf = $this->postJson('/api/v1/map/march', [
            'to_x' => $targetX,
            'to_y' => $targetY,
            'purpose' => 'gather',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk();

        // March 2: 25 infantry + 25 siege (50% siege -> ~14% slower, proportional to siege share).
        $mHalf = $this->postJson('/api/v1/map/march', [
            'to_x' => $targetX,
            'to_y' => $targetY,
            'purpose' => 'gather',
            'troops' => [
                ['type' => 'infantry', 'tier' => 1, 'count' => 25],
                ['type' => 'siege', 'tier' => 1, 'count' => 25],
            ],
        ])->assertOk();

        // March 3: 50 siege (100% siege -> ~28% slower, within 25-30%).
        $mSiege = $this->postJson('/api/v1/map/march', [
            'to_x' => $targetX,
            'to_y' => $targetY,
            'purpose' => 'gather',
            'troops' => [['type' => 'siege', 'tier' => 1, 'count' => 50]],
        ])->assertOk();

        $infSec = Carbon::parse($mInf->json('march.departs_at'))->diffInSeconds(Carbon::parse($mInf->json('march.arrives_at')));
        $halfSec = Carbon::parse($mHalf->json('march.departs_at'))->diffInSeconds(Carbon::parse($mHalf->json('march.arrives_at')));
        $siegeSec = Carbon::parse($mSiege->json('march.departs_at'))->diffInSeconds(Carbon::parse($mSiege->json('march.arrives_at')));

        $halfRatio = $halfSec / max(1, $infSec);
        $fullRatio = $siegeSec / max(1, $infSec);
        $this->assertGreaterThan($infSec, $halfSec);
        $this->assertGreaterThan($halfSec, $siegeSec);
        $this->assertGreaterThanOrEqual(1.12, $halfRatio, '50% siege march must slow proportionally (~14%).');
        $this->assertLessThanOrEqual(1.18, $halfRatio);
        $this->assertGreaterThanOrEqual(1.25, $fullRatio, 'Pure siege march must be at least 25% slower.');
        $this->assertLessThanOrEqual(1.31, $fullRatio, 'Pure siege march must be at most ~30% slower.');
    }

    public function test_siege_combat_invariants_and_bonuses_via_bonus_resolver(): void
    {
        $cfg = GameConfig::battleConfig();

        $balanced = [
            ['type' => 'infantry', 'tier' => 1, 'count' => 100],
            ['type' => 'archer', 'tier' => 1, 'count' => 100],
            ['type' => 'cavalry', 'tier' => 1, 'count' => 100],
        ];
        $siege90 = [
            ['type' => 'siege', 'tier' => 1, 'count' => 270],
            ['type' => 'infantry', 'tier' => 1, 'count' => 30],
        ];
        $siege100 = [
            ['type' => 'siege', 'tier' => 1, 'count' => 300],
        ];
        $siege25 = [
            ['type' => 'siege', 'tier' => 1, 'count' => 75],
            ['type' => 'infantry', 'tier' => 1, 'count' => 75],
            ['type' => 'archer', 'tier' => 1, 'count' => 75],
            ['type' => 'cavalry', 'tier' => 1, 'count' => 75],
        ];

        $winRate = function (array $atk, string $af, array $def, string $df, float $wall = 0.0, float $traps = 0.0) use ($cfg): array {
            $atkWins = 0;
            $defWins = 0;
            $n = 300;
            for ($i = 1; $i <= $n; $i++) {
                $r = BattleSimulator::run(
                    ['troops' => $atk, 'formation' => $af],
                    ['troops' => $def, 'formation' => $df, 'wall_bonus' => $wall, 'traps' => $traps],
                    $cfg,
                    'pvp',
                    $i,
                );
                if ($r['winner'] === 'attacker') {
                    $atkWins++;
                } elseif ($r['winner'] === 'defender') {
                    $defWins++;
                }
            }

            return [$atkWins / $n * 100, $defWins / $n * 100];
        };

        // 1) 90% siege vs balanced: loses >= 70%.
        [, $defWin90] = $winRate($siege90, 'balanced', $balanced, 'balanced');
        $this->assertGreaterThanOrEqual(70.0, $defWin90);

        // 2) Pure 100% siege alone vs balanced: loses >= 85%.
        [, $defWin100] = $winRate($siege100, 'balanced', $balanced, 'balanced');
        $this->assertGreaterThanOrEqual(85.0, $defWin100);

        // 3) 25% siege vs balanced in field: 50-60% win rate.
        [$atkWin25] = $winRate($siege25, 'balanced', $balanced, 'balanced');
        $this->assertGreaterThanOrEqual(50.0, $atkWin25);
        $this->assertLessThanOrEqual(60.0, $atkWin25);

        // 4) Against high-wall city (wall=0.30): 25% siege clearly beats no-siege army.
        [$noSiegeWall] = $winRate($balanced, 'balanced', $balanced, 'balanced', 0.30);
        [$siegeWall] = $winRate($siege25, 'balanced', $balanced, 'balanced', 0.30);
        $this->assertGreaterThan($noSiegeWall + 15.0, $siegeWall);

        // 5) Phase 2 traps hook: siege reduces trap defense compared to no-siege.
        [$noSiegeTraps] = $winRate($balanced, 'balanced', $balanced, 'balanced', 0.0, 0.25);
        [$siegeTraps] = $winRate($siege25, 'balanced', $balanced, 'balanced', 0.0, 0.25);
        $this->assertGreaterThan($noSiegeTraps, $siegeTraps);

        // 6) Siege share sweep 0%..50% (step 5%) in Field (Milestone 16c smooth curve):
        //    - NO share may exceed 60%
        //    - Peak at 20-25% (54-58%), 30% (50-54%), 35% (46-50%), 40% (42-47%), 50% (35-42%)
        //    - MANDATORY: no jump between any two adjacent 5% steps may exceed 6.0 percentage points.
        $sweepWins = [];
        for ($pct = 0; $pct <= 50; $pct += 5) {
            $sCount = (int) round(300 * ($pct / 100.0));
            $rem = 300 - $sCount;
            $inf = intdiv($rem, 3);
            $arc = intdiv($rem, 3);
            $cav = $rem - $inf - $arc;
            $mix = array_values(array_filter([
                $sCount > 0 ? ['type' => 'siege', 'tier' => 1, 'count' => $sCount] : null,
                $inf > 0 ? ['type' => 'infantry', 'tier' => 1, 'count' => $inf] : null,
                $arc > 0 ? ['type' => 'archer', 'tier' => 1, 'count' => $arc] : null,
                $cav > 0 ? ['type' => 'cavalry', 'tier' => 1, 'count' => $cav] : null,
            ]));
            $atkW = 0;
            $nSweep = 500;
            for ($i = 1; $i <= $nSweep; $i++) {
                $r = BattleSimulator::run(
                    ['troops' => $mix, 'formation' => 'balanced'],
                    ['troops' => $balanced, 'formation' => 'balanced', 'wall_bonus' => 0.0, 'traps' => 0.0],
                    $cfg,
                    'pvp',
                    $i,
                );
                if ($r['winner'] === 'attacker') {
                    $atkW++;
                }
            }
            $fieldWin = $atkW / $nSweep * 100;
            $sweepWins[$pct] = $fieldWin;
            $this->assertLessThanOrEqual(60.0, $fieldWin, "Siege share {$pct}% exceeded 60% in field ({$fieldWin}%).");
            if ($pct > 0) {
                $stepDelta = abs($fieldWin - $sweepWins[$pct - 5]);
                $this->assertLessThanOrEqual(
                    6.0,
                    $stepDelta,
                    "Jump between ".($pct - 5)."% ({$sweepWins[$pct - 5]}%) and {$pct}% ({$fieldWin}%) exceeded 6.0 pts ({$stepDelta})."
                );
            }
        }
        $this->assertGreaterThanOrEqual(53.0, $sweepWins[20]);
        $this->assertLessThanOrEqual(58.5, $sweepWins[25]);
        $this->assertGreaterThanOrEqual(54.0, $sweepWins[25]);
        $this->assertGreaterThanOrEqual(49.5, $sweepWins[30]);
        $this->assertLessThanOrEqual(54.5, $sweepWins[30]);
        $this->assertGreaterThanOrEqual(45.5, $sweepWins[35]);
        $this->assertLessThanOrEqual(50.5, $sweepWins[35]);
        $this->assertGreaterThanOrEqual(41.5, $sweepWins[40]);
        $this->assertLessThanOrEqual(47.5, $sweepWins[40]);
        $this->assertGreaterThanOrEqual(34.5, $sweepWins[50]);
        $this->assertLessThanOrEqual(42.5, $sweepWins[50]);

        // 7) Defending siege NEVER enters city/garrison defense (0 dead, 0 wounded, exact same battle outcome ±2 pts).
        $cityWithParkedSiege = array_merge($balanced, [['type' => 'siege', 'tier' => 1, 'count' => 100]]);
        [$baseFieldAtk] = $winRate($balanced, 'balanced', $balanced, 'balanced', 0.0);
        [$parkedFieldAtk] = $winRate($balanced, 'balanced', $cityWithParkedSiege, 'balanced', 0.0);
        $this->assertEqualsWithDelta($baseFieldAtk, $parkedFieldAtk, 2.0);

        [$parkedWallAtk] = $winRate($balanced, 'balanced', $cityWithParkedSiege, 'balanced', 0.30);
        $this->assertEqualsWithDelta($noSiegeWall, $parkedWallAtk, 2.0);

        // Even when the defender loses badly, parked defending siege takes 0 dead and 0 wounded.
        $overwhelmingAtk = [
            ['type' => 'infantry', 'tier' => 3, 'count' => 300],
            ['type' => 'cavalry', 'tier' => 3, 'count' => 300],
        ];
        $pvpRes = BattleSimulator::run(
            ['troops' => $overwhelmingAtk, 'formation' => 'balanced'],
            ['troops' => $cityWithParkedSiege, 'formation' => 'balanced'],
            $cfg,
            'pvp',
            42,
        );
        $this->assertSame('attacker', $pvpRes['winner']);
        $defSiegeStack = collect($pvpRes['defender']['stacks'])->firstWhere('type', 'siege');
        $this->assertNotNull($defSiegeStack);
        $this->assertSame(100, $defSiegeStack['remaining']);
        $this->assertSame(0, $defSiegeStack['wounded']);
        $this->assertSame(0, $defSiegeStack['dead']);

        // 8) Displayed power parity: siege uses exact same power = count * 2^(tier-1) as other types,
        //    and equal displayed power across tiers (150 T2 vs 300 T1) fights near parity (~45-60%).
        $siegeT2EqualPower = [
            ['type' => 'siege', 'tier' => 2, 'count' => 38],
            ['type' => 'infantry', 'tier' => 2, 'count' => 38],
            ['type' => 'archer', 'tier' => 2, 'count' => 37],
            ['type' => 'cavalry', 'tier' => 2, 'count' => 37],
        ]; // 150 * 2 = 300 power
        $sampleBattle = BattleSimulator::run(
            ['troops' => $siegeT2EqualPower, 'formation' => 'balanced'],
            ['troops' => $balanced, 'formation' => 'balanced'],
            $cfg,
            'pvp',
            1,
        );
        $this->assertSame(300, $sampleBattle['attacker']['initial_power']);
        $this->assertSame(300, $sampleBattle['defender']['initial_power']);
        [$t2ParityWin] = $winRate($siegeT2EqualPower, 'balanced', $balanced, 'balanced', 0.0);
        $this->assertGreaterThanOrEqual(40.0, $t2ParityWin);
        $this->assertLessThanOrEqual(65.0, $t2ParityWin);

        // 9) Siege bonuses from research, obsidian_siege gem, and siege_engineers set flow through BonusResolver.
        $city = $this->createPlayer();
        Research::create(['city_id' => $city->id, 'tech_key' => 'siege_engineering', 'level' => 2]); // +0.08
        $item = EmirItem::create([
            'city_id' => $city->id,
            'set_key' => 'siege_engineers',
            'slot_type' => 'weapon',
            'quality' => 'grey',
            'equipped_slot' => 'weapon',
        ]);
        $item->gems()->create(['socket' => 1, 'gem_key' => 'obsidian_siege', 'grade' => 1]); // +0.01

        $bonus = app(BonusResolver::class)->forStat($city, 'siege_attack');
        // 0.08 (research) + 0.016 (grey weapon piece) + 0.01 (grade-1 gem) = 0.106
        $this->assertEqualsWithDelta(0.106, $bonus, 0.0005);
    }
}
