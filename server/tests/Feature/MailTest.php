<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSummary;
use App\Game\Services\MailService;
use App\Game\Services\MarchService;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\MapTile;
use App\Models\PlayerHero;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * Batch 10: Mailbox (battle / scout / system tabs, unread badge, claim all, expiry, reasons).
 */
class MailTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $name, string $email): array
    {
        Kingdom::firstOrCreate(
            ['slug' => 'cordoba'],
            ['name' => 'قرطبة', 'map_size' => 500, 'timezone' => 'Asia/Riyadh', 'open_for_signup' => true],
        );

        $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'email' => $email,
            'password' => 'secret1234',
            'device_name' => 'phpunit',
            'city_name' => "مدينة {$name}",
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $city = $user->cities()->firstOrFail();
        Sanctum::actingAs($user);

        return [$user, $city];
    }

    public function test_new_city_receives_welcome_mail_with_badge_and_claimable_attachments(): void
    {
        [, $city] = $this->createPlayer('المأمون', 'mamun@andalus.test');

        // Unread badge reflects the welcome mail.
        $this->getJson('/api/v1/city')
            ->assertOk()
            ->assertJsonPath('badges.mail_unread', 1);

        $res = $this->getJson('/api/v1/mail?category=system')->assertOk();
        $res->assertJsonPath('unread.total', 1)
            ->assertJsonPath('unread.system', 1)
            ->assertJsonPath('unclaimed_count', 1);

        $mailId = $res->json('mails.0.id');
        $wheatBefore = (int) $city->resources()->where('resource', 'wheat')->value('amount');

        // Claiming grants resources, marks read & claimed, drops unread badge to 0.
        $claim = $this->postJson("/api/v1/mail/{$mailId}/claim")->assertOk();
        $claim->assertJsonPath('reward.resources.wheat', 300)
            ->assertJsonPath('badges.mail_unread', 0);

        $wheatAfter = (int) $city->resources()->where('resource', 'wheat')->value('amount');
        $this->assertGreaterThanOrEqual($wheatBefore + 300, $wheatAfter);

        // Second claim is rejected cleanly.
        $this->postJson("/api/v1/mail/{$mailId}/claim")
            ->assertUnprocessable()
            ->assertJsonPath('code', 'already_claimed');
    }

    public function test_claim_all_aggregates_attachments_and_is_idempotent(): void
    {
        [, $city] = $this->createPlayer('الحكم', 'hakam@andalus.test');
        $mailService = app(MailService::class);

        $mailService->sendSystemMail(
            $city,
            title: 'منحة أولى',
            body: 'مكافأة',
            attachments: ['resources' => ['dinar' => 250], 'gold' => 40, 'summon_seals' => 2],
        );
        $mailService->sendSystemMail(
            $city,
            title: 'منحة ثانية',
            body: 'مكافأة إضافية',
            attachments: ['resources' => ['dinar' => 150], 'gold' => 10, 'universal_shards' => 3],
        );

        // Welcome mail (100 dinar + 300 wheat + 300 wood) + two system mails = 3 claimable mails.
        $claimAll = $this->postJson('/api/v1/mail/claim-all')->assertOk();
        $claimAll->assertJsonPath('claimed_count', 3)
            ->assertJsonPath('reward.resources.dinar', 500)
            ->assertJsonPath('reward.gold', 50)
            ->assertJsonPath('reward.summon_seals', 2)
            ->assertJsonPath('reward.universal_shards', 3)
            ->assertJsonPath('badges.mail_unread', 0);

        // Calling claim-all again does nothing.
        $this->postJson('/api/v1/mail/claim-all')
            ->assertOk()
            ->assertJsonPath('claimed_count', 0);
    }

    public function test_scout_report_is_saved_to_scout_tab_and_mark_read_and_delete_work(): void
    {
        [, $defender] = $this->createPlayer('المدافع', 'def@andalus.test');
        $defender->update(['shield_until' => null, 'newbie_shield' => false]);

        [$atkUser, $attacker] = $this->createPlayer('المستطلع', 'scout@andalus.test');
        Sanctum::actingAs($atkUser);

        $tile = MapTile::query()
            ->where('kingdom_id', $defender->kingdom_id)
            ->where('owner_city_id', $defender->id)
            ->firstOrFail();

        $this->postJson('/api/v1/map/scout', ['tile_id' => $tile->id])->assertOk();

        $scoutList = $this->getJson('/api/v1/mail?category=scout')->assertOk();
        $scoutList->assertJsonPath('unread.scout', 1)
            ->assertJsonPath('mails.0.data.city_name', $defender->name)
            ->assertJsonPath('mails.0.data.x', $defender->x)
            ->assertJsonPath('mails.0.data.y', $defender->y);

        $scoutMailId = $scoutList->json('mails.0.id');

        // Mark read drops scout unread count.
        $this->postJson("/api/v1/mail/{$scoutMailId}/read")
            ->assertOk()
            ->assertJsonPath('unread.scout', 0);

        // Another player cannot read or delete this mail.
        Sanctum::actingAs($defender->user);
        $this->postJson("/api/v1/mail/{$scoutMailId}/read")
            ->assertUnprocessable()
            ->assertJsonPath('code', 'mail_not_found');
        $this->deleteJson("/api/v1/mail/{$scoutMailId}")
            ->assertUnprocessable()
            ->assertJsonPath('code', 'mail_not_found');

        // Owner can delete.
        Sanctum::actingAs($atkUser);
        $this->deleteJson("/api/v1/mail/{$scoutMailId}")->assertOk();
        $this->assertDatabaseMissing('mails', ['id' => $scoutMailId]);
    }

    public function test_pvp_battle_delivers_separate_reports_with_armies_losses_loot_and_reasons(): void
    {
        [$defUser, $defender] = $this->createPlayer('قرطبة_المدافعة', 'pvp_def@andalus.test');
        $defender->update(['shield_until' => null, 'newbie_shield' => false]);
        Troop::create(['city_id' => $defender->id, 'type' => 'cavalry', 'tier' => 1, 'count' => 25, 'wounded' => 0]);
        $defender->resources()->where('resource', 'wheat')->update(['amount' => 12000]);

        [$atkUser, $attacker] = $this->createPlayer('طارق_المهاجم', 'pvp_atk@andalus.test');
        Troop::create(['city_id' => $attacker->id, 'type' => 'infantry', 'tier' => 1, 'count' => 80, 'wounded' => 0]);
        $hero = PlayerHero::create([
            'city_id' => $attacker->id,
            'hero_key' => 'tariq_ibn_ziyad',
            'recruited' => true,
            'level' => 10,
            'stars' => 2,
            'shards' => 0,
        ]);

        Sanctum::actingAs($atkUser);
        $this->postJson('/api/v1/map/march', [
            'to_x' => $defender->x,
            'to_y' => $defender->y,
            'purpose' => 'attack_city',
            'formation' => 'shield_wall',
            'hero_id' => $hero->id,
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 80]],
        ])->assertOk();

        // Advance time past arrival and resolve the battle.
        app(MarchService::class)->finishDue($attacker, now()->addHours(2));

        // Attacker receives battle mail with armies, losses, loot, and short reasons.
        $atkMail = $this->getJson('/api/v1/mail?category=battle')->assertOk();
        $atkMail->assertJsonPath('unread.battle', 1)
            ->assertJsonPath('mails.0.data.side', 'attacker')
            ->assertJsonPath('mails.0.data.outcome', 'victory')
            ->assertJsonPath('mails.0.data.attacker_hero_key', 'tariq_ibn_ziyad');

        $reasons = $atkMail->json('mails.0.data.reasons');
        $this->assertNotEmpty($reasons);
        $codes = array_column($reasons, 'code');
        $this->assertTrue(
            in_array('type_counter', $codes, true) || in_array('heroes', $codes, true),
            'Expected type_counter or heroes reason, got: '.json_encode($codes),
        );
        $this->assertGreaterThan(0, (int) $atkMail->json('mails.0.data.attacker.initial_total'));
        $this->assertGreaterThan(0, (int) $atkMail->json('mails.0.data.defender.initial_total'));
        $this->assertGreaterThan(0, (int) ($atkMail->json('mails.0.data.loot.wheat') ?? 0));

        // Defender independently receives their own copy with side=defender & outcome=defeat.
        Sanctum::actingAs($defUser);
        $defMail = $this->getJson('/api/v1/mail?category=battle')->assertOk();
        $defMail->assertJsonPath('unread.battle', 1)
            ->assertJsonPath('mails.0.data.side', 'defender')
            ->assertJsonPath('mails.0.data.outcome', 'defeat');

        // Deleting attacker's mail does not touch defender's copy.
        $atkMailId = $atkMail->json('mails.0.id');
        Sanctum::actingAs($atkUser);
        $this->deleteJson("/api/v1/mail/{$atkMailId}")->assertOk();
        $this->assertDatabaseHas('mails', ['city_id' => $defender->id, 'category' => Mail::CATEGORY_BATTLE]);
    }

    public function test_expired_mails_are_excluded_and_pruned_using_config_retention(): void
    {
        [, $city] = $this->createPlayer('الناصر', 'nasir@andalus.test');
        $retention = (int) GameConfig::mailConfig()['retention_days']['system'];
        $this->assertGreaterThan(0, $retention);

        $expired = Mail::create([
            'city_id' => $city->id,
            'category' => Mail::CATEGORY_SYSTEM,
            'title' => 'رسالة قديمة',
            'expires_at' => now()->subMinute(),
        ]);

        // Unread badge ignores expired mail immediately (only welcome mail counts).
        $this->getJson('/api/v1/city')
            ->assertOk()
            ->assertJsonPath('badges.mail_unread', 1);

        // Listing prunes expired rows.
        $this->getJson('/api/v1/mail?category=system')->assertOk();
        $this->assertDatabaseMissing('mails', ['id' => $expired->id]);

        // Also verify scheduled command prunes expired mails globally.
        $expired2 = Mail::create([
            'city_id' => $city->id,
            'category' => Mail::CATEGORY_SCOUT,
            'title' => 'استطلاع قديم',
            'expires_at' => now()->subHour(),
        ]);
        Artisan::call('game:finish-actions');
        $this->assertDatabaseMissing('mails', ['id' => $expired2->id]);
    }

    public function test_battle_summary_identifies_type_counter_formation_and_heroes(): void
    {
        $battleCfg = GameConfig::battleConfig();
        $thresholds = GameConfig::mailConfig()['reason_thresholds'];

        $reasons = BattleSummary::reasons(
            [
                'formation' => 'spearhead',
                'initial_power' => 100,
                'stacks' => [['type' => 'infantry', 'tier' => 1, 'initial' => 100]],
            ],
            [
                'formation' => 'skirmish',
                'initial_power' => 100,
                'stacks' => [['type' => 'cavalry', 'tier' => 1, 'initial' => 100]],
            ],
            [
                'winner' => 'attacker',
                'attacker_hero_key' => 'tariq_ibn_ziyad',
            ],
            $battleCfg,
            $thresholds,
        );

        $codes = array_column($reasons, 'code');
        $this->assertContains('type_counter', $codes);
        $this->assertContains('formation', $codes);
        $this->assertContains('heroes', $codes);
    }

    public function test_a_battle_report_is_found_by_id_even_when_older_than_the_list_and_only_in_own_mailbox(): void
    {
        [$owner, $city] = $this->createPlayer('طارق', 'report-owner@andalus.test');
        [$other] = $this->createPlayer('زياد', 'report-other@andalus.test');

        $report = BattleReport::create([
            'attacker_city_id' => $city->id,
            'mode' => 'pve',
            'target_label' => 'bandits',
            'seed' => 1,
            'winner' => 'attacker',
            'input' => [],
            'result' => [],
            'round_log' => [],
        ]);
        app(MailService::class)->sendBattleMail($city, $report, 'attacker');
        $limit = (int) GameConfig::mailConfig()['list_limit'];
        for ($i = 0; $i < $limit; $i++) {
            Mail::create([
                'city_id' => $city->id,
                'category' => 'system',
                'title' => "رسالة {$i}",
                'expires_at' => now()->addDay(),
            ]);
        }

        Sanctum::actingAs($owner);
        $this->assertNotContains($report->id, $this->getJson('/api/v1/mail')->assertOk()->json('mails.*.battle_report_id'));
        $this->getJson("/api/v1/mail?battle_report_id={$report->id}")
            ->assertOk()
            ->assertJsonCount(1, 'mails')
            ->assertJsonPath('mails.0.battle_report_id', $report->id);
        $this->getJson('/api/v1/mail?battle_report_id=abc')->assertStatus(422);

        Sanctum::actingAs($other);
        $this->getJson("/api/v1/mail?battle_report_id={$report->id}")->assertOk()->assertJsonCount(0, 'mails');
    }
}
