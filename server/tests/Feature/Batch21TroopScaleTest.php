<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Services\AllianceService;
use App\Game\Services\MarchService;
use App\Game\Services\ResourceService;
use App\Game\Services\TroopService;
use App\Models\ArmyPreset;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\March;
use App\Models\Rally;
use App\Models\RallyParticipant;
use App\Models\TimedAction;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Database\Events\QueryExecuted;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use RuntimeException;
use Tests\TestCase;

/** Batch 21: troops ×10, each soldier ten times cheaper, and the one-time data migration. */
class Batch21TroopScaleTest extends TestCase
{
    use RefreshDatabase;

    private const MIGRATION = 'migrations/2026_12_27_130000_scale_troops_by_ten.php';

    private function city(string $name): City
    {
        Kingdom::first() ?? Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);
        $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'email' => "{$name}@example.com",
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        return User::where('email', "{$name}@example.com")->firstOrFail()->currentCity();
    }

    private function runMigration(): void
    {
        (require database_path(self::MIGRATION))->up();
    }

    /** The test database was migrated while empty; forget that so the migration runs on real rows. */
    private function forgetMarker(): void
    {
        DB::table('data_migrations')->delete();
    }

    /** @param array<string, mixed> $extra */
    private function march(City $city, string $status, array $troops, array $extra = []): March
    {
        return March::create($extra + [
            'city_id' => $city->id,
            'purpose' => 'gather',
            'formation' => 'balanced',
            'from_x' => 1, 'from_y' => 1, 'to_x' => 2, 'to_y' => 2,
            'troops' => $troops,
            'departs_at' => now(),
            'arrives_at' => now()->addMinutes(5),
            'returns_at' => now()->addMinutes(10),
            'status' => $status,
        ]);
    }

    /** @return array{0: City, 1: Rally, 2: Rally} */
    private function seedOldWorld(): array
    {
        $city = $this->city('leader');
        $ally = $this->city('ally');
        $alliance = app(AllianceService::class)->create($city, 'Alliance', 'ALL', 'falcon');

        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 123, 'wounded' => 7]);
        Troop::create(['city_id' => $city->id, 'type' => 'siege', 'tier' => 3, 'count' => 11, 'wounded' => 0]);
        Troop::create(['city_id' => $ally->id, 'type' => 'archer', 'tier' => 5, 'count' => 1, 'wounded' => 2]);

        $stack = [['type' => 'infantry', 'tier' => 1, 'count' => 21]];
        $this->march($city, March::STATUS_MARCHING, $stack);
        $this->march($city, March::STATUS_RETURNING, $stack, ['loot' => ['resources' => ['wheat' => 777], 'xp' => 35]]);
        $this->march($ally, March::STATUS_GARRISONED, [['type' => 'archer', 'tier' => 2, 'count' => 9, 'wounded' => 4]], [
            'purpose' => 'reinforce', 'target_city_id' => $city->id,
        ]);
        $this->march($city, March::STATUS_DONE, $stack);

        $rallies = [];
        foreach ([Rally::STATUS_GATHERING, Rally::STATUS_RESOLVED] as $status) {
            $rally = Rally::create([
                'kingdom_id' => $city->kingdom_id, 'alliance_id' => $alliance->id, 'leader_city_id' => $city->id,
                'target_type' => Rally::TARGET_BIG_RAIDER_CAMP, 'target_x' => 5, 'target_y' => 5, 'target_label' => 'Camp',
                'formation' => 'balanced', 'leader_name' => 'leader', 'leader_x' => 1, 'leader_y' => 1,
                'duration_minutes' => 5, 'max_troops' => 5000, 'status' => $status, 'launches_at' => now()->addMinutes(5),
            ]);
            $active = $status === Rally::STATUS_GATHERING;
            $m = $this->march($city, $active ? March::STATUS_RALLY_WAITING : March::STATUS_DONE, $stack, [
                'purpose' => March::PURPOSE_RALLY, 'rally_id' => $rally->id,
            ]);
            RallyParticipant::create([
                'rally_id' => $rally->id, 'city_id' => $city->id, 'march_id' => $m->id, 'is_leader' => true,
                'status' => $active ? RallyParticipant::STATUS_ARRIVED : RallyParticipant::STATUS_DONE,
                'troops' => $stack, 'troops_count' => 21, 'joined_at' => now(), 'arrives_at_leader' => now(),
            ]);
            $rallies[] = $rally;
        }

        foreach ([
            [TroopService::TRAIN_ACTION, 'pending', ['troop_type' => 'infantry', 'tier' => 1, 'count' => 13]],
            [TroopService::TRAIN_ACTION, 'done', ['troop_type' => 'infantry', 'tier' => 1, 'count' => 13]],
            [TroopService::HEAL_ACTION, 'pending', ['troop_type' => 'mixed', 'tier' => 1, 'count' => 8, 'stacks' => [
                ['troop_type' => 'infantry', 'tier' => 1, 'count' => 5],
                ['troop_type' => 'archer', 'tier' => 2, 'count' => 3],
            ]]],
            ['building_upgrade', 'pending', ['building_id' => 1, 'to_level' => 2, 'count' => 3]],
        ] as [$type, $status, $payload]) {
            TimedAction::create([
                'city_id' => $city->id, 'type' => $type, 'payload' => $payload, 'status' => $status,
                'started_at' => now(), 'finishes_at' => now()->addSeconds(600),
            ]);
        }

        ArmyPreset::create(['city_id' => $city->id, 'slot' => 1, 'name' => 'A', 'troops' => $stack]);
        BattleReport::create([
            'attacker_city_id' => $city->id, 'mode' => 'pve', 'target_label' => 'old', 'seed' => 1, 'winner' => 'attacker',
            'input' => ['troops' => $stack], 'result' => ['attacker' => ['stacks' => $stack]], 'round_log' => [],
        ]);

        $this->forgetMarker();

        return [$city, $rallies[0], $rallies[1]];
    }

    /** Total soldiers in every live place, plus the totals of what must never change. */
    private function snapshot(): array
    {
        $sum = fn (iterable $rows, string $key = 'count') => collect($rows)
            ->sum(fn ($stacks) => collect($stacks)->sum(fn ($s) => (int) ($s[$key] ?? 0)));
        $live = March::whereIn('status', March::ACTIVE_STATUSES)->get()->pluck('troops');
        $open = Rally::whereIn('status', Rally::ACTIVE_STATUSES);
        $timer = fn (string $type) => TimedAction::where('type', $type)->where('status', 'pending')->firstOrFail()->payload;

        return [
            'scaled' => [
                'troops' => (int) Troop::sum('count'),
                'wounded' => (int) Troop::sum('wounded'),
                'marches' => $sum($live),
                'march_wounded' => $sum($live, 'wounded'),
                'rally_capacity' => (int) (clone $open)->sum('max_troops'),
                'rally_count' => (int) RallyParticipant::whereIn('rally_id', (clone $open)->select('id'))->sum('troops_count'),
                'rally_stacks' => $sum(RallyParticipant::whereIn('rally_id', (clone $open)->select('id'))->get()->pluck('troops')),
                'training' => $timer(TroopService::TRAIN_ACTION)['count'],
                'healing' => $timer(TroopService::HEAL_ACTION)['count'],
                'healing_stacks' => $sum([$timer(TroopService::HEAL_ACTION)['stacks']]),
                'presets' => $sum(ArmyPreset::all()->pluck('troops')),
            ],
            'same' => [
                'timers' => DB::table('timed_actions')->orderBy('id')->get(['id', 'started_at', 'finishes_at'])->toJson(),
                'other_timers' => DB::table('timed_actions')
                    ->where(fn ($q) => $q->where('status', 'done')->orWhere('type', 'building_upgrade'))->pluck('payload')->all(),
                'march_times' => DB::table('marches')->orderBy('id')->get(['arrives_at', 'returns_at', 'loot'])->toJson(),
                'done_marches' => DB::table('marches')->where('status', 'done')->pluck('troops')->all(),
                'closed_rallies' => DB::table('rallies')->where('status', 'resolved')->pluck('max_troops')->all(),
                'closed_participants' => DB::table('rally_participants')->where('status', 'done')->get(['troops', 'troops_count'])->toJson(),
                'reports' => DB::table('battle_reports')->get()->toJson(),
                'resources' => DB::table('city_resources')->orderBy('id')->get()->toJson(),
            ],
        ];
    }

    public function test_migration_multiplies_every_live_troop_count_by_exactly_ten_and_only_once(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        $this->seedOldWorld();
        $before = $this->snapshot();
        foreach ($before['scaled'] as $place => $total) {
            $this->assertGreaterThan(0, $total, "The seed must cover {$place}.");
        }

        $this->runMigration();
        $after = $this->snapshot();

        $this->assertSame(array_map(fn (int $n) => $n * 10, $before['scaled']), $after['scaled']);
        $this->assertSame($before['same'], $after['same']);

        $this->runMigration();
        $this->assertSame($after, $this->snapshot(), 'A second run must not multiply again.');
    }

    public function test_migration_rolls_everything_back_when_one_step_fails(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-27 10:00:00'));
        $this->seedOldWorld();
        $before = $this->snapshot();

        $fail = true;
        DB::listen(function (QueryExecuted $query) use (&$fail) {
            if ($fail && preg_match('/^update\s+[`"]?timed_actions[`"]?\b/i', $query->sql) === 1) {
                throw new RuntimeException('boom');
            }
        });

        try {
            $this->runMigration();
            $this->fail('The migration must fail.');
        } catch (RuntimeException $e) {
            $this->assertStringContainsString('boom', $e->getMessage());
        }
        $this->assertSame($before, $this->snapshot());

        // The marker rolled back too, so the next try does the whole job.
        $fail = false;
        $this->runMigration();
        $this->assertSame(array_map(fn (int $n) => $n * 10, $before['scaled']), $this->snapshot()['scaled']);
    }

    public function test_splitting_a_batch_never_saves_resources_or_time(): void
    {
        $service = app(TroopService::class);
        foreach (GameConfig::troopTypes() as $type) {
            foreach (range(1, 5) as $tier) {
                foreach ([[1, 1], [1, 9], [3, 4], [7, 93], [333, 667]] as [$a, $b]) {
                    foreach (['trainingCost', 'healingCost'] as $method) {
                        $whole = $service->{$method}($type, $tier, $a + $b);
                        $partA = $service->{$method}($type, $tier, $a);
                        $partB = $service->{$method}($type, $tier, $b);
                        foreach ($whole as $res => $amount) {
                            $this->assertLessThanOrEqual($partA[$res] + $partB[$res], $amount, "{$method} {$type} T{$tier} {$a}+{$b} {$res}");
                        }
                    }
                    foreach (['trainingSeconds', 'healingSeconds'] as $method) {
                        $this->assertLessThanOrEqual(
                            $service->{$method}($tier, $a) + $service->{$method}($tier, $b),
                            $service->{$method}($tier, $a + $b),
                        );
                    }
                }
            }
        }
    }

    public function test_fractions_round_up_once_on_the_batch_without_float_noise(): void
    {
        $service = app(TroopService::class);

        // 3.5 wood × 3 = 10.5 -> 11; 4 × 2.2 × 10 is 88.00000000000001 in floats and must stay 88.
        $this->assertSame(['wheat' => 18, 'wood' => 11, 'stone' => 0, 'dinar' => 0], $service->trainingCost('cavalry', 1, 3));
        $this->assertSame(88, $service->trainingCost('archer', 2, 10)['wheat']);
        // Ten new soldiers cost what one old soldier did; Batch 23 scales training seconds by ×2.2 (2.6/4.8/8.8/15.8/28.6).
        $this->assertSame(['wheat' => 0, 'wood' => 85, 'stone' => 75, 'dinar' => 35], $service->trainingCost('siege', 1, 10));
        $this->assertSame([26, 48, 88, 158, 286], array_map(fn (int $t) => $service->trainingSeconds($t, 10), range(1, 5)));
        // One soldier: 2.6 s rounds up to 3, and nothing is ever below one second.
        $this->assertSame(3, $service->trainingSeconds(1, 1));
        $this->assertSame(1, $service->healingSeconds(1, 1));
    }

    public function test_power_load_and_upkeep_accept_fractions(): void
    {
        $service = app(TroopService::class);
        foreach ([1 => 1, 2 => 2, 3 => 4, 4 => 8, 5 => 16] as $tier => $points) {
            $this->assertSame($points, $service->stacksPower([['tier' => $tier, 'count' => 10]]));
        }
        $this->assertSame(0, $service->stacksPower([['tier' => 1, 'count' => 9]]));
        // Fractions of different stacks add up before rounding: 0.5 + 0.6 = 1.1.
        $this->assertSame(1, $service->stacksPower([['tier' => 1, 'count' => 5], ['tier' => 2, 'count' => 3]]));

        $marches = app(MarchService::class);
        $this->assertSame(7, $marches->armyLoad([['type' => 'infantry', 'tier' => 1, 'count' => 3]]));
        $this->assertSame(25, $marches->armyLoad([['type' => 'infantry', 'tier' => 1, 'count' => 10]]));
        $this->assertSame(45, $marches->armyLoad([['type' => 'siege', 'tier' => 1, 'count' => 10]]));

        $city = $this->city('upkeep');
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 15, 'wounded' => 0]);
        $this->assertEqualsWithDelta(0.3, $service->upkeepPerHour($city), 0.00001);
    }

    public function test_city_power_and_wheat_rate_are_the_same_before_and_after_the_migration(): void
    {
        $city = $this->city('stable');
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 137, 'wounded' => 0]);
        Troop::create(['city_id' => $city->id, 'type' => 'cavalry', 'tier' => 4, 'count' => 9, 'wounded' => 0]);
        $this->forgetMarker();

        // Old rules: 137 × 1 + 9 × 8 points, and 137 × 0.2 + 9 × 0.8 wheat per hour.
        $this->runMigration();

        $this->assertSame(209, app(TroopService::class)->troopPower($city));
        // Batch 22a: T4 upkeep lowered from 0.08 to 0.07 -> 1370 * 0.02 + 90 * 0.07 = 33.7.
        $this->assertEqualsWithDelta(33.7, app(TroopService::class)->upkeepPerHour($city), 0.0001);
        app(ResourceService::class)->recalculate($city);
        $this->assertGreaterThan(0, (float) $city->resources()->where('resource', 'wheat')->value('rate_per_hour'));
    }

    public function test_rewards_xp_and_loot_limits_did_not_grow_with_the_armies(): void
    {
        $march = GameConfig::map()['march'];
        $this->assertSame([25000, 0.25, 1500, 1500], [
            $march['pvp_max_loot_per_attack'], $march['pvp_loot_ratio'],
            $march['warehouse_protected_base'], $march['warehouse_protected_per_level'],
        ]);
        $this->assertSame(50000, GameConfig::rallyConfig()['pvp_max_loot']);

        $enemies = GameConfig::map()['enemies'];
        $this->assertSame([120, 35, 35], [$enemies['bandits']['dinar_per_level'], $enemies['bandits']['xp_per_level'], $enemies['bandits']['gem_chance']]);
        $this->assertSame([100, 40], [$enemies['mountain_raiders']['dinar_per_level'], $enemies['mountain_raiders']['xp_per_level']]);

        $camp = GameConfig::rallyConfig()['big_raider_camp']['rewards_by_level'];
        $this->assertSame(['wheat' => 1500, 'wood' => 1500, 'stone' => 800, 'dinar' => 600], $camp[1]['resources']);
        $this->assertSame([120, 220, 350], [$camp[1]['xp'], $camp[2]['xp'], $camp[3]['xp']]);

        // A full march carries what it did: 5,000 soldiers now, 500 × 25 before.
        $this->assertSame(12500, app(MarchService::class)->armyLoad([['type' => 'infantry', 'tier' => 1, 'count' => (int) $march['march_cap_base']]]));
    }
}
