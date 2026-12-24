<?php

namespace Tests\Feature;

use App\Console\Commands\CheckProgression;
use App\Game\Config\GameConfig;
use App\Game\Services\ContentModerationService;
use App\Game\Services\EventService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\Building;
use App\Models\City;
use App\Models\CityPetState;
use App\Models\ContentReport;
use App\Models\HeroRecruitState;
use App\Models\Kingdom;
use App\Models\PlayerHero;
use App\Models\Purchase;
use App\Models\SignInState;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Milestone15bComplianceTest extends TestCase
{
    use RefreshDatabase;

    private function ensureKingdom(): void
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);
    }

    private function registerPlayer(string $name, string $email, ?string $cityName = null): array
    {
        $this->ensureKingdom();
        $payload = [
            'name' => $name,
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ];
        if ($cityName !== null) {
            $payload['city_name'] = $cityName;
        }

        $res = $this->postJson('/api/v1/auth/register', $payload);

        return [$res, User::where('email', $email)->first()];
    }

    /**
     * Requirement 1: No shop product (nor any chest/bundle/VIP level) may grant summon_seal,
     * hero shards, universal shards, or heroes — directly or indirectly.
     */
    public function test_no_shop_product_or_vip_grants_summon_seals_heroes_or_shards_directly_or_indirectly(): void
    {
        $forbidden = [
            'summon_seal',
            'summon_seals',
            'hero',
            'heroes',
            'hero_shard',
            'hero_shards',
            'universal_shard',
            'universal_shards',
            'recruit_ticket',
        ];

        $checkTree = function (mixed $node, string $path) use (&$checkTree, $forbidden): void {
            if (! is_array($node)) {
                if (is_string($node)) {
                    $this->assertNotContains(strtolower($node), $forbidden, "Forbidden hero/seal value found at {$path}");
                }

                return;
            }
            foreach ($node as $k => $v) {
                if (is_string($k)) {
                    $this->assertNotContains(strtolower($k), $forbidden, "Forbidden hero/seal key [{$k}] found at {$path}");
                }
                $checkTree($v, "{$path}.{$k}");
            }
        };

        $shopCfg = GameConfig::shopConfig();
        $checkTree($shopCfg['products'] ?? [], 'shop.products');
        $checkTree($shopCfg['vip']['levels'] ?? [], 'shop.vip.levels');

        // Runtime verification: purchasing EVERY SKU in the shop never changes seals, shards, or heroes.
        [$res, $user] = $this->registerPlayer('مشتري عادل', 'fairbuyer@andalus.test');
        $res->assertCreated();
        Sanctum::actingAs($user);
        config()->set('game.shop.billing_enabled', true);
        config()->set('game.shop.billing_mode', 'fake');

        $city = $user->currentCity();
        $sealsBefore = (int) HeroRecruitState::where('city_id', $city->id)->value('summon_seals');
        $universalBefore = (int) HeroRecruitState::where('city_id', $city->id)->value('universal_shards');
        $heroesBefore = PlayerHero::where('city_id', $city->id)->count();

        foreach (array_keys($shopCfg['products']) as $idx => $sku) {
            $this->postJson('/api/v1/shop/verify', [
                'product_id' => $sku,
                'purchase_token' => "fake_fair_check_{$idx}_{$sku}",
            ])->assertOk();
        }

        $this->assertSame($sealsBefore, (int) HeroRecruitState::where('city_id', $city->id)->value('summon_seals'));
        $this->assertSame($universalBefore, (int) HeroRecruitState::where('city_id', $city->id)->value('universal_shards'));
        $this->assertSame($heroesBefore, PlayerHero::where('city_id', $city->id)->count());
    }

    /**
     * Requirement 1: Summon seals are earned strictly from gameplay sources:
     * daily quests, events/sign-in, daily hunt shop, and alliance shop.
     */
    public function test_summon_seals_earned_from_all_gameplay_sources_and_alliance_weekly_cap_isolated(): void
    {
        [$res, $user] = $this->registerPlayer('جامع الأختام', 'seals@andalus.test');
        $res->assertCreated();
        Sanctum::actingAs($user);
        $city = $user->currentCity();

        HeroRecruitState::where('city_id', $city->id)->update(['summon_seals' => 0]);

        // 1) Daily Quest Chest (100 pts) -> +1 summon_seal.
        $events = app(EventService::class);
        foreach (['upgrade_building', 'train_troops', 'start_research', 'alliance_action'] as $q) {
            $events->recordProgress($city, $q, 1, 50);
        }
        $this->postJson('/api/v1/events/daily/chest', ['threshold' => 100])
            ->assertOk()
            ->assertJsonPath('reward.summon_seals', 1);
        $this->assertSame(1, (int) HeroRecruitState::where('city_id', $city->id)->value('summon_seals'));

        // 2) 7-Day Sign-In Day 7 -> +2 summon_seals.
        SignInState::updateOrCreate(
            ['city_id' => $city->id],
            ['streak_day' => 6, 'last_claimed_day' => null, 'total_days' => 6],
        );
        $this->postJson('/api/v1/events/sign-in')
            ->assertOk()
            ->assertJsonPath('sign_in_claim.day', 7)
            ->assertJsonPath('sign_in_claim.reward.summon_seals', 2);
        $this->assertSame(3, (int) HeroRecruitState::where('city_id', $city->id)->value('summon_seals'));

        // 3) Daily Hunt Shop (summon_seal_pack) -> +1 summon_seal.
        Building::create([
            'city_id' => $city->id,
            'type' => 'mews',
            'plot' => Building::INSIDE_WALL,
            'level' => 1,
        ]);
        CityPetState::updateOrCreate(
            ['city_id' => $city->id],
            ['pet_food' => 0, 'hunt_tokens' => 100, 'arrows_used_today' => 0],
        );
        $this->postJson('/api/v1/pets/shop/buy', ['item_key' => 'summon_seal_pack'])
            ->assertOk()
            ->assertJsonPath('shop_purchase.granted.summon_seals', 1);
        $this->assertSame(4, (int) HeroRecruitState::where('city_id', $city->id)->value('summon_seals'));

        // 4) Alliance Shop (summon_seal, weekly_cap = 2) -> +2 seals, 3rd rejected; universal_shard cap remains independent.
        $alliance = Alliance::create([
            'kingdom_id' => $city->kingdom_id,
            'name' => 'أخوة قرطبة',
            'tag' => 'QRT',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'leader_city_id' => $city->id,
            'power' => $city->power,
        ]);
        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $city->id,
            'rank' => AllianceMember::RANK_R5,
            'honor_points' => 5000,
            'last_active_at' => now(),
            'joined_at' => now(),
        ]);

        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'summon_seal'])
            ->assertOk()
            ->assertJsonPath('purchase.reward.summon_seals', 1);
        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'summon_seal'])
            ->assertOk()
            ->assertJsonPath('purchase.reward.summon_seals', 1);
        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'summon_seal'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'weekly_shop_limit');

        // Buying universal_shard still works independently!
        $this->postJson('/api/v1/alliance/shop/buy', ['item_key' => 'universal_shard'])
            ->assertOk()
            ->assertJsonPath('purchase.reward.universal_shards', 1);

        $this->assertSame(6, (int) HeroRecruitState::where('city_id', $city->id)->value('summon_seals'));

        // F2P simulation sanity + progression command passes.
        $sim = CheckProgression::simulateMonthlyF2pSummons();
        $this->assertGreaterThanOrEqual(15, $sim['active']['total_advanced_pulls']);
        $this->assertLessThanOrEqual(24, $sim['active']['total_advanced_pulls']);
        $this->artisan('game:progression')->assertExitCode(0);
    }

    /**
     * Requirement 2: Arabic & English profanity filter + player/alliance reports + `game:moderate` CLI.
     */
    public function test_ugc_profanity_filter_reports_endpoint_and_artisan_moderator_command(): void
    {
        $mod = app(ContentModerationService::class);

        // Arabic & English obfuscations caught; normal words pass cleanly.
        $this->assertTrue($mod->containsBlockedWord('شـرْمُوطة'));
        $this->assertTrue($mod->containsBlockedWord('F.u.c.k you'));
        $this->assertTrue($mod->containsBlockedWord('Sh1tLord'));
        $this->assertFalse($mod->containsBlockedWord('فرسان الأندلس'));
        $this->assertFalse($mod->containsBlockedWord('Classic Alhambra Guard'));

        // Registering with offensive player or city name is blocked.
        [$badUser] = $this->registerPlayer('sh1tplayer', 'bad1@andalus.test');
        $badUser->assertStatus(422)->assertJsonPath('code', 'inappropriate_content');

        [$badCity] = $this->registerPlayer('أمير صالح', 'bad2@andalus.test', 'مدينة الكسمك');
        $badCity->assertStatus(422)->assertJsonPath('code', 'inappropriate_content');

        // Clean registrations succeed.
        [$r1, $reporter] = $this->registerPlayer('المبلغ الأمين', 'rep@andalus.test', 'غرناطة');
        [$r2, $offender] = $this->registerPlayer('لاعب آخر', 'off@andalus.test', 'مدينة مشبوهة');
        $r1->assertCreated();
        $r2->assertCreated();

        $offenderCity = $offender->currentCity();
        $reporterCity = $reporter->currentCity();

        // Alliance creation rejects offensive name or description.
        Sanctum::actingAs($offender);
        $offenderCity->resources()->where('resource', 'dinar')->update(['amount' => 5000]);

        $this->postJson('/api/v1/alliances', [
            'name' => 'تحالف ابن الكلب',
            'tag' => 'BAD',
            'emblem' => 'crescent',
            'join_mode' => 'open',
        ])->assertStatus(422)->assertJsonPath('code', 'inappropriate_content');

        $this->postJson('/api/v1/alliances', [
            'name' => 'تحالف نظيف',
            'tag' => 'CLN',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'description' => 'We are badass fuckers',
        ])->assertStatus(422)->assertJsonPath('code', 'inappropriate_content');

        // Clean alliance creation succeeds.
        $this->postJson('/api/v1/alliances', [
            'name' => 'فرسان إشبيلية',
            'tag' => 'SHB',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'description' => 'وصف يحتاج مراجعة',
        ])->assertCreated();

        $alliance = Alliance::where('tag', 'SHB')->firstOrFail();

        // Reporter files reports against player city & alliance.
        Sanctum::actingAs($reporter);

        // Cannot self-report.
        $this->postJson('/api/v1/reports', [
            'target_type' => 'player',
            'target_id' => $reporterCity->id,
            'reason' => 'offensive_name',
        ])->assertStatus(422)->assertJsonPath('code', 'cannot_report_self');

        $repPlayer = $this->postJson('/api/v1/reports', [
            'target_type' => 'player',
            'target_id' => $offenderCity->id,
            'reason' => 'offensive_name',
            'details' => 'اسم غير لائق',
        ])->assertCreated();

        // Duplicate open report blocked.
        $this->postJson('/api/v1/reports', [
            'target_type' => 'player',
            'target_id' => $offenderCity->id,
            'reason' => 'offensive_name',
        ])->assertStatus(422)->assertJsonPath('code', 'already_reported');

        $repAlliance = $this->postJson('/api/v1/reports', [
            'target_type' => 'alliance',
            'target_id' => $alliance->id,
            'reason' => 'offensive_description',
        ])->assertCreated();

        $playerReportId = (int) $repPlayer->json('report.id');
        $allianceReportId = (int) $repAlliance->json('report.id');

        // Moderator CLI lists open reports.
        $this->artisan('game:moderate')
            ->expectsOutputToContain('offensive_name')
            ->assertExitCode(0);

        // Moderator CLI resets offending player city name.
        $this->artisan('game:moderate', [
            '--reset-name' => $playerReportId,
            '--note' => 'Reset city name',
        ])->assertExitCode(0);

        $this->assertSame("مدينة الأندلس #{$offenderCity->id}", $offenderCity->fresh()->name);
        $this->assertSame(ContentReport::STATUS_RESOLVED, ContentReport::find($playerReportId)->status);

        // Moderator CLI resets offending alliance name & description.
        $this->artisan('game:moderate', [
            '--reset-all' => $allianceReportId,
            '--note' => 'Cleared alliance name & desc',
        ])->assertExitCode(0);

        $alliance->refresh();
        $this->assertSame("تحالف الأندلس #{$alliance->id}", $alliance->name);
        $this->assertNull($alliance->description);
        $this->assertSame(ContentReport::STATUS_RESOLVED, ContentReport::find($allianceReportId)->status);
    }

    /**
     * Requirement 3: Account deletion anonymizes purchases (user_id = null, payload = null)
     * while preserving product_id, amount_cents, currency, order_id, and created_at.
     */
    public function test_account_deletion_preserves_anonymized_purchase_record(): void
    {
        [$res, $user] = $this->registerPlayer('مشتري سيحذف', 'buyer_del@andalus.test');
        $res->assertCreated();
        Sanctum::actingAs($user);
        config()->set('game.shop.billing_enabled', true);
        config()->set('game.shop.billing_mode', 'fake');

        $buy = $this->postJson('/api/v1/shop/verify', [
            'product_id' => 'gold_chest_500',
            'purchase_token' => 'fake_anon_retention_001',
        ])->assertOk();

        $purchaseId = (int) $buy->json('purchase.purchase_id');
        $orderId = (string) $buy->json('purchase.order_id');
        $this->assertNotEmpty($orderId);

        $createdAtBefore = Purchase::findOrFail($purchaseId)->created_at->toIso8601String();

        // Delete account.
        $this->deleteJson('/api/v1/account', ['password' => 'password123'])
            ->assertOk()
            ->assertJsonPath('deleted', true);

        $this->assertDatabaseMissing('users', ['id' => $user->id]);

        // Purchase row MUST still exist, unlinked from user, with billing fields intact.
        $purchase = Purchase::find($purchaseId);
        $this->assertNotNull($purchase);
        $this->assertNull($purchase->user_id);
        $this->assertNull($purchase->payload);
        $this->assertSame('gold_chest_500', $purchase->product_id);
        $this->assertSame(499, $purchase->amount_cents);
        $this->assertSame('USD', $purchase->currency);
        $this->assertSame($orderId, $purchase->order_id);
        $this->assertSame($createdAtBefore, $purchase->created_at->toIso8601String());
    }
}
