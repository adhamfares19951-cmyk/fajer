<?php

namespace Tests\Feature;

use App\Game\Services\AntiCheatService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\AntiCheatAuditLog;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ShopVipComplianceTest extends TestCase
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

    private function registerPlayer(string $name, string $email, ?string $deviceId = null, string $ip = '198.51.100.10'): array
    {
        $this->ensureKingdom();

        $payload = [
            'name' => $name,
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ];
        if ($deviceId !== null) {
            $payload['device_id'] = $deviceId;
        }

        $res = $this->withServerVariables(['REMOTE_ADDR' => $ip])
            ->postJson('/api/v1/auth/register', $payload);

        return [$res, User::where('email', $email)->first()];
    }

    public function test_fake_billing_purchase_vip_comfort_idempotency_and_monthly_cap(): void
    {
        [$res, $user] = $this->registerPlayer('تاجر الأندلس', 'shop@andalus.test', 'dev-shop-1');
        $res->assertCreated();
        Sanctum::actingAs($user);

        config()->set('game.shop.billing_enabled', true);
        config()->set('game.shop.billing_mode', 'fake');

        // Shop catalog exposes fake billing mode & privacy URL.
        $this->getJson('/api/v1/shop')
            ->assertOk()
            ->assertJsonPath('billing_mode', 'fake')
            ->assertJsonPath('vip.level', 0);

        // Invalid fake token is rejected.
        $this->postJson('/api/v1/shop/verify', [
            'product_id' => 'gold_pouch_100',
            'purchase_token' => 'invalid_token_123',
        ])->assertStatus(422)->assertJsonPath('code', 'invalid_receipt');

        // Valid fake token grants gold + VIP points and raises VIP level.
        $goldBefore = (int) $user->wallet->fresh()->gold;
        $this->postJson('/api/v1/shop/verify', [
            'product_id' => 'gold_chest_500',
            'purchase_token' => 'fake_tok_chest_001',
        ])->assertOk()
            ->assertJsonPath('purchase.platform', 'fake')
            ->assertJsonPath('purchase.gold_granted', 550)
            ->assertJsonPath('purchase.vip_points_granted', 500)
            ->assertJsonPath('shop.vip.level', 2);

        $this->assertSame($goldBefore + 550, (int) $user->wallet->fresh()->gold);

        // Replaying the same purchase_token is rejected (idempotency).
        $this->postJson('/api/v1/shop/verify', [
            'product_id' => 'gold_chest_500',
            'purchase_token' => 'fake_tok_chest_001',
        ])->assertStatus(422)->assertJsonPath('code', 'duplicate_receipt');

        // Monthly cap = 1 on cosmetic frame_alhambra_gold.
        $this->postJson('/api/v1/shop/verify', [
            'product_id' => 'frame_alhambra_gold',
            'purchase_token' => 'fake_tok_frame_001',
        ])->assertOk();

        $this->postJson('/api/v1/shop/verify', [
            'product_id' => 'frame_alhambra_gold',
            'purchase_token' => 'fake_tok_frame_002',
        ])->assertStatus(422)->assertJsonPath('code', 'monthly_cap_reached');

        // Equip unlocked cosmetic frame; reject locked castle skin.
        $this->postJson('/api/v1/vip/cosmetics/equip', [
            'frame' => 'alhambra_gold',
            'castle_skin' => null,
        ])->assertOk()->assertJsonPath('shop.vip.cosmetics.equipped_frame', 'alhambra_gold');

        $this->postJson('/api/v1/vip/cosmetics/equip', [
            'frame' => 'alhambra_gold',
            'castle_skin' => 'zahra_marble',
        ])->assertStatus(422)->assertJsonPath('code', 'cosmetic_locked');

        // Switching to google_play mode without configured service account fails cleanly.
        config()->set('game.shop.billing_enabled', true);
        config()->set('game.shop.billing_mode', 'google_play');
        config()->set('game.shop.google_play.enabled', false);
        $this->postJson('/api/v1/shop/verify', [
            'product_id' => 'gold_pouch_100',
            'purchase_token' => 'gp_tok_unconfigured',
        ])->assertStatus(422)->assertJsonPath('code', 'google_play_not_configured');
    }

    public function test_daily_vip_claim_once_per_day(): void
    {
        [$res, $user] = $this->registerPlayer('نجمVIP', 'vip@andalus.test', 'dev-vip-1');
        $res->assertCreated();
        Sanctum::actingAs($user);

        Carbon::setTestNow(Carbon::create(2026, 6, 10, 12, 0, 0, 'UTC'));

        $this->postJson('/api/v1/vip/daily')
            ->assertOk()
            ->assertJsonPath('vip_claim.points_gained', 25);

        $this->postJson('/api/v1/vip/daily')
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');

        Carbon::setTestNow();
    }

    public function test_anti_cheat_allows_shared_ip_but_enforces_device_limit_and_passive_ip_audit(): void
    {
        $sharedIp = '203.0.113.55';

        // 5 different devices behind the SAME shared IP (e.g. Gaza / CGNAT / Wi-Fi) MUST ALL SUCCEED.
        $users = [];
        for ($i = 1; $i <= 5; $i++) {
            [$r, $u] = $this->registerPlayer("لاعب{$i}", "gaza{$i}@andalus.test", "unique-dev-{$i}", $sharedIp);
            $r->assertCreated();
            $users[] = $u;
        }

        // Same device_id is limited strictly to max_accounts_per_device (default 3).
        for ($i = 1; $i <= 3; $i++) {
            [$r] = $this->registerPlayer("جهاز{$i}", "same_dev_{$i}@andalus.test", 'shared-device-X', "198.51.100.{$i}");
            $r->assertCreated();
        }
        [$blocked] = $this->registerPlayer('جهاز4', 'same_dev_4@andalus.test', 'shared-device-X', '198.51.100.99');
        $blocked->assertStatus(422)->assertJsonPath('code', 'device_account_limit');

        // Repeated PvP between two shared-IP accounts logs a manual-review flag without banning either user.
        $antiCheat = app(AntiCheatService::class);
        $cityA = $users[0]->currentCity();
        $cityB = $users[1]->currentCity();

        $this->assertFalse($antiCheat->recordSharedIpInteraction($cityA, $cityB, 'pvp_loot'));
        $this->assertFalse($antiCheat->recordSharedIpInteraction($cityA, $cityB, 'pvp_loot'));
        $this->assertTrue($antiCheat->recordSharedIpInteraction($cityA, $cityB, 'pvp_loot'));

        $this->assertDatabaseHas('anti_cheat_audit_logs', [
            'user_id' => $users[0]->id,
            'target_user_id' => $users[1]->id,
            'ip_address' => $sharedIp,
            'event_type' => 'pvp_loot',
            'severity' => AntiCheatAuditLog::SEVERITY_FLAG,
        ]);
    }

    public function test_fcm_token_privacy_policy_delete_account_and_progression_command(): void
    {
        [$res, $user] = $this->registerPlayer('حساب مؤقت', 'delete@andalus.test', 'dev-del-1');
        $res->assertCreated();

        // Public privacy endpoint works without auth.
        $this->getJson('/api/v1/privacy')
            ->assertOk()
            ->assertJsonPath('data_deletion_supported', true);

        Sanctum::actingAs($user);

        // Register FCM push token.
        $this->postJson('/api/v1/devices/fcm-token', [
            'device_id' => 'dev-del-1',
            'fcm_token' => 'fcm_sample_token_xyz',
            'platform' => 'android',
        ])->assertOk()->assertJsonPath('registered', true);

        // Wrong password cannot delete account.
        $this->deleteJson('/api/v1/account', ['password' => 'wrongpass'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'invalid_password');

        // Correct password deletes account & cascades city.
        $userId = $user->id;
        $this->deleteJson('/api/v1/account', ['password' => 'password123'])
            ->assertOk()
            ->assertJsonPath('deleted', true);

        $this->assertDatabaseMissing('users', ['id' => $userId]);

        // Progression sanity command passes.
        $this->artisan('game:progression')->assertExitCode(0);
    }

    public function test_fake_billing_is_strictly_forbidden_in_production(): void
    {
        [$res, $user] = $this->registerPlayer('إنتاج', 'prod@andalus.test', 'dev-prod-1');
        $res->assertCreated();
        Sanctum::actingAs($user);

        config()->set('game.shop.billing_enabled', true);
        config()->set('game.shop.billing_mode', 'fake');
        $originalEnv = $this->app['env'];
        $this->app['env'] = 'production';

        try {
            $this->postJson('/api/v1/shop/verify', [
                'product_id' => 'gold_pouch_100',
                'purchase_token' => 'fake_prod_attempt_1',
            ])->assertStatus(422)
                ->assertJsonPath('code', 'fake_billing_forbidden_in_production');
        } finally {
            $this->app['env'] = $originalEnv;
        }
    }

    public function test_blade_privacy_and_account_delete_web_pages_and_alliance_leadership_transfer(): void
    {
        // Bilingual HTML pages for Google Play Store listing (work even without login / after uninstall).
        $this->get('/privacy')
            ->assertOk()
            ->assertSee('سياسة الخصوصية')
            ->assertSee('Privacy Policy');

        $this->get('/account/delete')
            ->assertOk()
            ->assertSee('طلب حذف الحساب')
            ->assertSee('7 days');

        $this->post('/account/delete', [
            'email' => 'uninstalled@andalus.test',
            'player_name' => 'أمير محذوف',
            'reason' => 'No longer playing',
        ])->assertRedirect(route('compliance.account-delete'));

        $this->assertDatabaseHas('account_deletion_requests', [
            'email' => 'uninstalled@andalus.test',
            'player_name' => 'أمير محذوف',
            'status' => 'pending',
        ]);

        // Deleting an Alliance R5 leader transfers leadership to the next R4 member & anonymizes audit PII.
        [$r1, $leader] = $this->registerPlayer('قائد التحالف', 'leader@andalus.test', 'dev-lead-1', '203.0.113.77');
        [$r2, $officer] = $this->registerPlayer('نائب القائد', 'officer@andalus.test', 'dev-off-1', '203.0.113.77');
        $r1->assertCreated();
        $r2->assertCreated();

        $leaderCity = $leader->currentCity();
        $officerCity = $officer->currentCity();

        $alliance = Alliance::create([
            'kingdom_id' => $leaderCity->kingdom_id,
            'name' => 'فرسان قرطبة',
            'tag' => 'CRD',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'leader_city_id' => $leaderCity->id,
            'power' => $leaderCity->power + $officerCity->power,
        ]);

        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $leaderCity->id,
            'rank' => AllianceMember::RANK_R5,
            'last_active_at' => now(),
            'joined_at' => now()->subDays(5),
        ]);
        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $officerCity->id,
            'rank' => AllianceMember::RANK_R4,
            'last_active_at' => now(),
            'joined_at' => now()->subDays(3),
        ]);

        $log = AntiCheatAuditLog::create([
            'user_id' => $leader->id,
            'device_id' => 'dev-lead-1',
            'ip_address' => '203.0.113.77',
            'event_type' => 'pvp_loot',
            'severity' => AntiCheatAuditLog::SEVERITY_INFO,
        ]);

        Sanctum::actingAs($leader);
        $this->deleteJson('/api/v1/account', ['password' => 'password123'])
            ->assertOk()
            ->assertJsonPath('deleted', true);

        // Alliance leadership cleanly transferred to officerCity (R5).
        $this->assertSame($officerCity->id, (int) $alliance->fresh()->leader_city_id);
        $this->assertSame(
            AllianceMember::RANK_R5,
            (int) AllianceMember::where('city_id', $officerCity->id)->value('rank'),
        );

        // Audit log PII stripped.
        $log->refresh();
        $this->assertNull($log->user_id);
        $this->assertNull($log->device_id);
        $this->assertNull($log->ip_address);
    }
}
