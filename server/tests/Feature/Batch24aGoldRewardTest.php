<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\EventService;
use App\Game\Services\GoldService;
use App\Game\Services\RewardService;
use App\Models\City;
use App\Models\CityResource;
use App\Models\GoldLedger;
use App\Models\HeroRecruitState;
use App\Models\InventoryItem;
use App\Models\Material;
use App\Models\PlayerGem;
use App\Models\RewardGrant;
use App\Models\User;
use App\Models\UserWallet;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class Batch24aGoldRewardTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->freezeSecond();
        $this->seed(KingdomSeeder::class);
    }

    private function registerCity(string $email): array
    {
        $res = $this->postJson('/api/v1/auth/register', [
            'email' => $email,
            'password' => 'password123',
            'name' => 'Emir'.substr(md5($email), 0, 5),
            'device_name' => 'pixel-7',
        ])->assertCreated();

        $token = (string) $res->json('token');
        $city = City::query()->findOrFail((int) $res->json('city.id'));
        $user = User::query()->findOrFail($city->user_id);

        return [$token, $city, $user];
    }

    public function test_static_guard_forbids_direct_gold_mutations_outside_gold_service(): void
    {
        $appPath = base_path('app');
        $iterator = new \RecursiveIteratorIterator(new \RecursiveDirectoryIterator($appPath));
        $violations = [];

        foreach ($iterator as $file) {
            if (! $file->isFile() || $file->getExtension() !== 'php') {
                continue;
            }

            $normalized = str_replace('\\', '/', $file->getPathname());
            if (
                str_ends_with($normalized, '/app/Game/Services/GoldService.php')
                || str_ends_with($normalized, '/app/Models/UserWallet.php')
                || str_ends_with($normalized, '/app/Models/User.php')
            ) {
                continue;
            }

            $code = (string) file_get_contents($file->getPathname());
            $patterns = [
                '/\bUserWallet\b/',
                '/->increment\s*\(\s*[\'"]gold[\'"]/',
                '/->decrement\s*\(\s*[\'"]gold[\'"]/',
                '/->gold\s*[+\-]?=/',
            ];

            foreach ($patterns as $pattern) {
                if (preg_match($pattern, $code) === 1) {
                    $violations[] = basename($normalized)." matched {$pattern}";
                }
            }
        }

        $this->assertSame([], $violations, 'Direct gold mutation found outside GoldService: '.implode(', ', $violations));
    }

    public function test_gold_service_init_credit_debit_idempotency_and_insufficient_balance(): void
    {
        [, , $user] = $this->registerCity('b24a_gold@andalus.test');
        $gold = app(GoldService::class);
        $starting = GameConfig::startingGold();

        // Founding already wrote the starting grant ledger row.
        $this->assertSame($starting, (int) $user->wallet->fresh()->gold);
        $this->assertSame(1, GoldLedger::query()->where('user_id', $user->id)->count());

        // Re-running initWallet is a no-op.
        $gold->initWallet($user, $starting);
        $this->assertSame($starting, (int) $user->wallet->fresh()->gold);
        $this->assertSame(1, GoldLedger::query()->where('user_id', $user->id)->count());

        // Repeated credit with the same idempotency_key applies only once.
        $c1 = $gold->credit($user, 250, 'test_credit', "test:credit:{$user->id}:1");
        $c2 = $gold->credit($user, 250, 'test_credit', "test:credit:{$user->id}:1");
        $this->assertSame($c1->id, $c2->id);
        $this->assertSame($starting + 250, (int) $user->wallet->fresh()->gold);

        // Repeated debit with the same idempotency_key applies only once.
        $d1 = $gold->debit($user, 100, 'test_debit', "test:debit:{$user->id}:1");
        $d2 = $gold->debit($user, 100, 'test_debit', "test:debit:{$user->id}:1");
        $this->assertSame($d1->id, $d2->id);
        $this->assertSame($starting + 150, (int) $user->wallet->fresh()->gold);
        $this->assertSame($starting + 150, (int) $d1->balance_after);

        // Over-debit fails cleanly without altering wallet or ledger.
        $beforeCount = GoldLedger::query()->where('user_id', $user->id)->count();
        try {
            $gold->debit($user, $starting + 99999, 'test_overdraft', "test:debit:{$user->id}:over");
            $this->fail('Expected GameRuleViolation not_enough_gold');
        } catch (GameRuleViolation $e) {
            $this->assertSame('not_enough_gold', $e->errorCode);
        }
        $this->assertSame($starting + 150, (int) $user->wallet->fresh()->gold);
        $this->assertSame($beforeCount, GoldLedger::query()->where('user_id', $user->id)->count());

        $this->artisan('game:audit-gold')->assertExitCode(0);
    }

    public function test_audit_gold_detects_mismatch_without_mutating_data(): void
    {
        [, , $user] = $this->registerCity('b24a_audit@andalus.test');
        $original = (int) $user->wallet->fresh()->gold;

        // Tamper directly in DB to simulate drift.
        DB::table('user_wallets')->where('user_id', $user->id)->update(['gold' => $original + 777]);

        $this->artisan('game:audit-gold', ['--user' => $user->id])
            ->assertExitCode(1);

        // Wallet remains untouched (read-only audit).
        $this->assertSame($original + 777, (int) DB::table('user_wallets')->where('user_id', $user->id)->value('gold'));
    }

    public function test_opening_balance_backfill_is_idempotent(): void
    {
        $user = User::factory()->create();
        DB::table('user_wallets')->insert([
            'user_id' => $user->id,
            'gold' => 1234,
            'vip_points' => 0,
            'vip_level' => 0,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $row = [
            'user_id' => $user->id,
            'delta' => 1234,
            'balance_after' => 1234,
            'reason' => 'opening_balance',
            'idempotency_key' => "opening_balance:{$user->id}",
            'created_at' => now(),
        ];
        DB::table('gold_ledger')->insertOrIgnore([$row]);
        DB::table('gold_ledger')->insertOrIgnore([$row]);

        $this->assertSame(1, GoldLedger::query()->where('user_id', $user->id)->count());
        $this->artisan('game:audit-gold', ['--user' => $user->id])->assertExitCode(0);
    }

    public function test_reward_service_grants_atomically_deduplicates_and_rolls_back_on_error(): void
    {
        [, $city, $user] = $this->registerCity('b24a_reward@andalus.test');
        $rewards = app(RewardService::class);

        $wheatBefore = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $goldBefore = (int) $user->wallet->fresh()->gold;
        $recruitBefore = HeroRecruitState::where('city_id', $city->id)->firstOrFail();
        $sealsBefore = (int) $recruitBefore->summon_seals;
        $shardsBefore = (int) $recruitBefore->universal_shards;

        $bundle = [
            'resources' => ['wheat' => 500],
            'gold' => 120,
            'materials' => [['material_key' => 'map_scroll', 'quality' => 'grey', 'quantity' => 2]],
            'gems' => [['gem_key' => 'ruby_infantry', 'grade' => 1, 'quantity' => 1]],
            'summon_seals' => 3,
            'universal_shards' => 4,
            'items' => ['shield_8h' => 1, 'speedup_15m' => 2],
        ];

        // First call grants every component once.
        $g1 = $rewards->grant($city, $bundle, 'test_bundle', "test:bundle:{$city->id}:1");
        // Replay with identical idempotency_key returns saved result without granting again.
        $g2 = $rewards->grant($city, $bundle, 'test_bundle', "test:bundle:{$city->id}:1");

        $this->assertSame($g1, $g2);
        $this->assertSame($wheatBefore + 500, (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));
        $this->assertSame($goldBefore + 120, (int) $user->wallet->fresh()->gold);
        $this->assertSame($sealsBefore + 3, (int) $recruitBefore->fresh()->summon_seals);
        $this->assertSame($shardsBefore + 4, (int) $recruitBefore->fresh()->universal_shards);
        $this->assertSame(1, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'shield_8h')->value('quantity'));
        $this->assertSame(2, (int) InventoryItem::where('city_id', $city->id)->where('item_key', 'speedup_15m')->value('quantity'));
        $this->assertSame(1, RewardGrant::where('idempotency_key', "test:bundle:{$city->id}:1")->count());

        // Mid-grant failure on unknown item MUST roll back resources, gold, materials, gems, seals, shards, and grant record.
        $wheatMid = (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount');
        $goldMid = (int) $user->wallet->fresh()->gold;
        $sealsMid = (int) $recruitBefore->fresh()->summon_seals;
        $shardsMid = (int) $recruitBefore->fresh()->universal_shards;
        $matsMid = (int) Material::where('city_id', $city->id)->sum('quantity');
        $gemsMid = (int) PlayerGem::where('city_id', $city->id)->sum('quantity');

        $badBundle = $bundle;
        $badBundle['items'] = ['non_existent_item_xyz' => 1];
        try {
            $rewards->grant($city, $badBundle, 'test_bad', "test:bundle:{$city->id}:bad");
            $this->fail('Expected GameRuleViolation unknown_item');
        } catch (GameRuleViolation $e) {
            $this->assertSame('unknown_item', $e->errorCode);
        }

        $this->assertSame($wheatMid, (int) CityResource::where('city_id', $city->id)->where('resource', 'wheat')->value('amount'));
        $this->assertSame($goldMid, (int) $user->wallet->fresh()->gold);
        $this->assertSame($sealsMid, (int) $recruitBefore->fresh()->summon_seals);
        $this->assertSame($shardsMid, (int) $recruitBefore->fresh()->universal_shards);
        $this->assertSame($matsMid, (int) Material::where('city_id', $city->id)->sum('quantity'));
        $this->assertSame($gemsMid, (int) PlayerGem::where('city_id', $city->id)->sum('quantity'));
        $this->assertSame(0, RewardGrant::where('idempotency_key', "test:bundle:{$city->id}:bad")->count());

        $this->artisan('game:audit-gold')->assertExitCode(0);
    }

    public function test_sign_in_uses_unified_reward_and_account_deletion_cascades(): void
    {
        [, $city, $user] = $this->registerCity('b24a_cascade@andalus.test');

        app(EventService::class)->claimSignIn($city);

        $this->assertTrue(RewardGrant::where('city_id', $city->id)->exists());
        $this->assertTrue(GoldLedger::where('user_id', $user->id)->exists());
        $this->artisan('game:audit-gold')->assertExitCode(0);

        $userId = $user->id;
        $cityId = $city->id;
        $user->delete();

        $this->assertSame(0, GoldLedger::where('user_id', $userId)->count());
        $this->assertSame(0, RewardGrant::where('city_id', $cityId)->count());
    }

    public function test_probability_tables_sum_to_10000_and_api_keeps_percentages(): void
    {
        [$token] = $this->registerCity('b24a_odds@andalus.test');

        foreach (GameConfig::heroBanners() as $bannerKey => $def) {
            GameConfig::assertProbabilityTable($def['odds'], "heroes.banners.{$bannerKey}.odds");
            $this->assertSame(10000, array_sum($def['odds']));
        }

        $animalWeights = [];
        foreach (GameConfig::petsConfig()['hunt']['animals'] as $animalKey => $def) {
            $animalWeights[(string) $animalKey] = (int) $def['weight'];
        }
        GameConfig::assertProbabilityTable($animalWeights, 'pets.hunt.animals');
        $this->assertSame(10000, array_sum($animalWeights));

        // API still sends whole percentages for Flutter compatibility.
        $banners = $this->withToken($token)->getJson('/api/v1/city')->assertOk()->json('heroes.recruit.banners');
        $byKey = collect($banners)->keyBy('key');
        $this->assertSame(['common' => 75, 'rare' => 22, 'legendary' => 3], $byKey['basic']['odds']);
        $this->assertSame(['common' => 45, 'rare' => 45, 'legendary' => 10], $byKey['advanced']['odds']);

        // Invalid sums or negative weights MUST throw.
        foreach ([
            ['a' => 9999],
            ['a' => 5000, 'b' => 5001],
            ['a' => -10, 'b' => 10010],
        ] as $bad) {
            try {
                GameConfig::assertProbabilityTable($bad, 'test_bad');
                $this->fail('Expected InvalidArgumentException for invalid probability table');
            } catch (\InvalidArgumentException) {
                $this->addToAssertionCount(1);
            }
        }
    }
}
