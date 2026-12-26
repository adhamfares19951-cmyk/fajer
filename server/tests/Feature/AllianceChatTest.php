<?php

namespace Tests\Feature;

use App\Game\Services\AccountDeletionService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\AllianceMessage;
use App\Models\ContentReport;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\RateLimiter;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class AllianceChatTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $name, string $email, int $dinar = 5000): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $city = $user->currentCity();
        $city->resources()->where('resource', 'dinar')->update(['amount' => $dinar, 'rate_per_hour' => 0]);

        return [$user, $city];
    }

    private function createAlliance(User $leader, string $name, string $tag): Alliance
    {
        Sanctum::actingAs($leader);
        $this->postJson('/api/v1/alliances', [
            'name' => $name,
            'tag' => $tag,
            'emblem' => 'crescent',
            'join_mode' => 'open',
        ])->assertCreated();

        return Alliance::where('tag', $tag)->firstOrFail();
    }

    public function test_membership_required_and_revoked_immediately_on_leave_or_kick(): void
    {
        [$u1] = $this->createPlayer('Leader', 'l1@chat.test');
        [$u2, $c2] = $this->createPlayer('Member', 'm1@chat.test');
        [$u3] = $this->createPlayer('Outsider', 'o1@chat.test');

        $alliance = $this->createAlliance($u1, 'فرسان قرطبة', 'QRT');

        // Outsider cannot read or send.
        Sanctum::actingAs($u3);
        $this->getJson('/api/v1/alliance/chat')->assertStatus(403)->assertJsonPath('code', 'not_in_alliance');
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'مرحبا',
            'client_message_id' => 'out-1',
        ])->assertStatus(403)->assertJsonPath('code', 'not_in_alliance');

        // Member joins and can send/read.
        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'السلام عليكم',
            'client_message_id' => 'm1-1',
        ])->assertCreated();
        $this->getJson('/api/v1/alliance/chat')->assertOk()->assertJsonCount(1, 'messages');

        // Kick member -> immediately blocked from reading and sending.
        $memberRow = AllianceMember::where('city_id', $c2->id)->firstOrFail();
        Sanctum::actingAs($u1);
        $this->postJson("/api/v1/alliance/members/{$memberRow->id}/kick")->assertOk();

        Sanctum::actingAs($u2);
        $this->getJson('/api/v1/alliance/chat')->assertStatus(403)->assertJsonPath('code', 'not_in_alliance');
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'بعد الطرد',
            'client_message_id' => 'm1-2',
        ])->assertStatus(403)->assertJsonPath('code', 'not_in_alliance');

        // Leader leaves (dissolves alliance) -> also blocked immediately.
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliance/leave')->assertOk();
        $this->getJson('/api/v1/alliance/chat')->assertStatus(403)->assertJsonPath('code', 'not_in_alliance');
    }

    public function test_client_message_id_prevents_duplicates_on_retry(): void
    {
        [$u1] = $this->createPlayer('Leader', 'idemp@chat.test');
        $this->createAlliance($u1, 'أبطال الأندلس', 'IDM');

        Sanctum::actingAs($u1);
        $first = $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة واحدة فقط',
            'client_message_id' => 'uuid-retry-001',
        ])->assertCreated();

        $retry = $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة واحدة فقط',
            'client_message_id' => 'uuid-retry-001',
        ])->assertOk();

        $this->assertSame($first->json('message.id'), $retry->json('message.id'));
        $this->assertSame(1, AllianceMessage::count());
    }

    public function test_new_member_sees_only_messages_from_joined_at_onward(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-26 10:00:00'));

        [$u1] = $this->createPlayer('Leader', 'join-l@chat.test');
        [$u2] = $this->createPlayer('Newbie', 'join-m@chat.test');
        $alliance = $this->createAlliance($u1, 'صقور إشبيلية', 'SVL');

        Sanctum::actingAs($u1);
        $oldMsg = $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة قديمة قبل الانضمام',
            'client_message_id' => 'old-1',
        ])->assertCreated();

        // 10 minutes later, Newbie joins.
        Carbon::setTestNow(Carbon::parse('2026-12-26 10:10:00'));
        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();

        // 1 minute after joining, Leader sends a new message.
        Carbon::setTestNow(Carbon::parse('2026-12-26 10:11:00'));
        Sanctum::actingAs($u1);
        $newMsg = $this->postJson('/api/v1/alliance/chat', [
            'body' => 'أهلاً بالعضو الجديد',
            'client_message_id' => 'new-1',
        ])->assertCreated();

        // Newbie only sees the post-join message.
        Sanctum::actingAs($u2);
        $list = $this->getJson('/api/v1/alliance/chat')->assertOk();
        $ids = collect($list->json('messages'))->pluck('id')->all();
        $this->assertSame([$newMsg->json('message.id')], $ids);

        // Newbie cannot report the pre-join message they cannot see.
        $this->postJson('/api/v1/reports', [
            'message_id' => $oldMsg->json('message.id'),
            'reason' => 'harassment',
        ])->assertStatus(422)->assertJsonPath('code', 'target_not_found');

        Carbon::setTestNow();
    }

    public function test_blocked_messages_advance_cursor_without_stalling_or_losing_messages(): void
    {
        [$u1] = $this->createPlayer('Viewer', 'blk-v@chat.test');
        [$u2, $c2] = $this->createPlayer('Spammer', 'blk-s@chat.test');
        [$u3] = $this->createPlayer('Friend', 'blk-f@chat.test');

        $alliance = $this->createAlliance($u1, 'حرس غرناطة', 'GRN');

        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();
        Sanctum::actingAs($u3);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();

        // Viewer blocks Spammer.
        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/settings/blocks', ['city_id' => $c2->id])->assertOk();

        // Spammer sends 4 messages, then Friend sends 1 visible message.
        Sanctum::actingAs($u2);
        for ($i = 1; $i <= 4; $i++) {
            $this->postJson('/api/v1/alliance/chat', [
                'body' => "مزعج {$i}",
                'client_message_id' => "spam-{$i}",
            ])->assertCreated();
        }

        Sanctum::actingAs($u3);
        $friendMsg = $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة الصديق الظاهرة',
            'client_message_id' => 'friend-1',
        ])->assertCreated();

        // Page 1 of polling (limit=3): all 3 messages are blocked, yet cursor advances & has_more=true.
        Sanctum::actingAs($u1);
        $p1 = $this->getJson('/api/v1/alliance/chat?after_id=0&limit=3')->assertOk();
        $p1->assertJsonCount(0, 'messages');
        $p1->assertJsonPath('has_more', true);
        $cursor = (int) $p1->json('last_scanned_id');
        $this->assertGreaterThan(0, $cursor);

        // Page 2 using last_scanned_id catches Friend's visible message.
        $p2 = $this->getJson("/api/v1/alliance/chat?after_id={$cursor}&limit=3")->assertOk();
        $p2->assertJsonCount(1, 'messages');
        $p2->assertJsonPath('messages.0.id', $friendMsg->json('message.id'));
        $p2->assertJsonPath('has_more', false);

        // Also verify before_id pagination advances next_before_id across an all-blocked page.
        $older = $this->getJson("/api/v1/alliance/chat?before_id={$friendMsg->json('message.id')}&limit=2")->assertOk();
        $older->assertJsonCount(0, 'messages');
        $older->assertJsonPath('has_more', true);
        $this->assertNotNull($older->json('next_before_id'));
        $this->assertLessThan($friendMsg->json('message.id'), (int) $older->json('next_before_id'));
    }

    public function test_utf8_character_length_profanity_filter_and_rate_limit(): void
    {
        [$u1] = $this->createPlayer('Speaker', 'lim@chat.test');
        $this->createAlliance($u1, 'أهل طليطلة', 'TLD');

        Sanctum::actingAs($u1);
        RateLimiter::clear("alliance_chat:{$u1->id}");

        // 300 Arabic characters (= 600 UTF-8 bytes) must be accepted.
        $exact300 = str_repeat('أ', 300);
        $this->assertSame(600, strlen($exact300));
        $this->assertSame(300, mb_strlen($exact300, 'UTF-8'));
        $this->postJson('/api/v1/alliance/chat', [
            'body' => $exact300,
            'client_message_id' => 'len-300',
        ])->assertCreated();

        // 301 Arabic characters must be rejected.
        $this->postJson('/api/v1/alliance/chat', [
            'body' => str_repeat('أ', 301),
            'client_message_id' => 'len-301',
        ])->assertStatus(422)->assertJsonPath('code', 'message_too_long');

        // Whitespace-only rejected.
        $this->postJson('/api/v1/alliance/chat', [
            'body' => '   ',
            'client_message_id' => 'len-empty',
        ])->assertStatus(422)->assertJsonPath('code', 'empty_message');

        // Profanity filter (Arabic with diacritics + English leetspeak).
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'أنت شَـرمُـوط يا فلان',
            'client_message_id' => 'bad-ar',
        ])->assertStatus(422)->assertJsonPath('code', 'inappropriate_content');

        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'what the f u c k',
            'client_message_id' => 'bad-en',
        ])->assertStatus(422)->assertJsonPath('code', 'inappropriate_content');

        // Rate limit: 1 already sent above; send 11 more (total 12), 13th returns 429.
        for ($i = 2; $i <= 12; $i++) {
            $this->postJson('/api/v1/alliance/chat', [
                'body' => "رسالة {$i}",
                'client_message_id' => "rate-{$i}",
            ])->assertCreated();
        }

        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة زائدة',
            'client_message_id' => 'rate-13',
        ])->assertStatus(429)->assertJsonPath('code', 'chat_rate_limited');

        // Retrying an existing client_message_id still succeeds even when rate-limited.
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة 12',
            'client_message_id' => 'rate-12',
        ])->assertOk();
    }

    public function test_message_report_snapshots_server_copy_blocks_cross_alliance_and_survives_deletion(): void
    {
        [$u1] = $this->createPlayer('AlphaLeader', 'rep-a1@chat.test');
        [$u2] = $this->createPlayer('AlphaMember', 'rep-a2@chat.test');
        [$u3] = $this->createPlayer('BetaLeader', 'rep-b1@chat.test');

        $alpha = $this->createAlliance($u1, 'حلف ألفا', 'ALP');
        $this->createAlliance($u3, 'حلف بيتا', 'BET');

        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alpha->id}/join")->assertOk();

        $msg = $this->postJson('/api/v1/alliance/chat', [
            'body' => 'كلام مزعج للتجربة',
            'client_message_id' => 'rep-msg-1',
        ])->assertCreated();
        $msgId = (int) $msg->json('message.id');

        // Cross-alliance player CANNOT report Alpha's message.
        Sanctum::actingAs($u3);
        $this->postJson('/api/v1/reports', [
            'message_id' => $msgId,
            'reason' => 'harassment',
        ])->assertStatus(422)->assertJsonPath('code', 'target_not_found');

        // Self-report rejected.
        Sanctum::actingAs($u2);
        $this->postJson('/api/v1/reports', [
            'message_id' => $msgId,
            'reason' => 'harassment',
        ])->assertStatus(422)->assertJsonPath('code', 'cannot_report_self');

        // Same-alliance member reports using message_id only; forged details are ignored.
        Sanctum::actingAs($u1);
        $rep = $this->postJson('/api/v1/reports', [
            'message_id' => $msgId,
            'reason' => 'harassment',
            'details' => 'نص مزور من العميل',
        ])->assertCreated();

        $report = ContentReport::findOrFail($rep->json('report.id'));
        $this->assertSame(ContentReport::TARGET_ALLIANCE_MESSAGE, $report->target_type);
        $this->assertSame($msgId, $report->target_id);
        $this->assertNull($report->details);
        $this->assertSame('كلام مزعج للتجربة', $report->target_snapshot['body']);
        $this->assertSame($u2->id, $report->target_snapshot['sender_user_id']);
        $this->assertNotEmpty($report->target_snapshot['sent_at']);

        // Delete sender's account -> messages cascade-deleted, but report snapshot remains intact!
        app(AccountDeletionService::class)->deleteUser($u2);
        $this->assertSame(0, AllianceMessage::where('id', $msgId)->count());

        $report->refresh();
        $this->assertSame('كلام مزعج للتجربة', $report->target_snapshot['body']);
        $this->assertSame($u2->id, $report->target_snapshot['sender_user_id']);
    }

    public function test_retention_hides_and_prunes_messages_older_than_14_days(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-01 12:00:00'));
        [$u1] = $this->createPlayer('Archivist', 'ret@chat.test');
        $this->createAlliance($u1, 'حفظة التاريخ', 'ARC');

        Sanctum::actingAs($u1);
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة قديمة جداً',
            'client_message_id' => 'ret-old',
        ])->assertCreated();

        Carbon::setTestNow(Carbon::parse('2026-12-16 12:00:01'));
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة جديدة',
            'client_message_id' => 'ret-new',
        ])->assertCreated();

        $list = $this->getJson('/api/v1/alliance/chat')->assertOk();
        $list->assertJsonCount(1, 'messages');
        $list->assertJsonPath('messages.0.body', 'رسالة جديدة');

        $this->artisan('game:prune-chat')->assertSuccessful();
        $this->assertSame(1, AllianceMessage::count());

        Carbon::setTestNow();
    }

    public function test_chat_filter_allows_normal_sentences_while_blocking_obfuscated_profanity(): void
    {
        [$u1] = $this->createPlayer('CleanChat', 'clean@chat.test');
        $this->createAlliance($u1, 'حوار الأندلس', 'CLN');

        Sanctum::actingAs($u1);
        RateLimiter::clear("alliance_chat:{$u1->id}");

        // Normal sentences that previously false-positived when squashing across word boundaries.
        $allowed = [
            'من يكون معي بالهجوم',
            'من يكتب الخطة',
            'this is my city',
            'crisis in the city',
            'لا للتحقير بين الحلفاء',
        ];
        foreach ($allowed as $idx => $body) {
            $this->postJson('/api/v1/alliance/chat', [
                'body' => $body,
                'client_message_id' => "clean-{$idx}",
            ])->assertCreated();
        }

        // Obfuscated and inflected/prefixed profanity inside a single word must be blocked.
        $blocked = [
            'f u c k',
            'ش ر م و ط',
            'شَـرمُـوط',
            'الشرموط',
            'يا شرموطين',
            'والمنيوك',
            'fucking',
            'motherfucker',
            'و ش ر م و ط',
            'crisis fucking',
        ];
        foreach ($blocked as $idx => $body) {
            $this->postJson('/api/v1/alliance/chat', [
                'body' => $body,
                'client_message_id' => "blocked-{$idx}",
            ])->assertStatus(422)->assertJsonPath('code', 'inappropriate_content');
        }
    }

    public function test_lock_timeout_returns_chat_rate_limited_instead_of_500(): void
    {
        [$u1] = $this->createPlayer('LockUser', 'lock@chat.test');
        $this->createAlliance($u1, 'حلف القفل', 'LCK');

        Sanctum::actingAs($u1);
        RateLimiter::clear("alliance_chat:{$u1->id}");

        $fakeLock = \Mockery::mock(\Illuminate\Contracts\Cache\Lock::class);
        $fakeLock->shouldReceive('block')
            ->once()
            ->andThrow(new \Illuminate\Contracts\Cache\LockTimeoutException);

        \Illuminate\Support\Facades\Cache::shouldReceive('lock')
            ->with("alliance_chat_send:{$u1->id}", 5)
            ->once()
            ->andReturn($fakeLock);

        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'اختبار القفل',
            'client_message_id' => 'lock-1',
        ])->assertStatus(429)->assertJsonPath('code', 'chat_rate_limited');
    }

    public function test_game_moderate_displays_and_deletes_reported_message_and_rejects_reset(): void
    {
        [$u1] = $this->createPlayer('ModLead', 'mod-l@chat.test');
        [$u2] = $this->createPlayer('ModSender', 'mod-s@chat.test');
        $alliance = $this->createAlliance($u1, 'حلف الإشراف', 'MOD');

        Sanctum::actingAs($u2);
        $this->postJson("/api/v1/alliances/{$alliance->id}/join")->assertOk();
        $msg = $this->postJson('/api/v1/alliance/chat', [
            'body' => 'رسالة مخالفة للحذف',
            'client_message_id' => 'mod-msg-1',
        ])->assertCreated();
        $msgId = (int) $msg->json('message.id');

        Sanctum::actingAs($u1);
        $rep = $this->postJson('/api/v1/reports', [
            'message_id' => $msgId,
            'reason' => 'harassment',
        ])->assertCreated();
        $reportId = (int) $rep->json('report.id');

        // Listing reports shows sender name and message text from target_snapshot.
        $this->artisan('game:moderate')
            ->expectsOutputToContain('رسالة مخالفة للحذف')
            ->assertSuccessful();

        // Reset options must be rejected on alliance_message reports and leave status open.
        $this->artisan("game:moderate --reset-name={$reportId}")->assertFailed();
        $this->assertSame(ContentReport::STATUS_OPEN, ContentReport::findOrFail($reportId)->status);

        // --delete-message deletes the message, records the action, and keeps snapshot intact.
        $this->artisan("game:moderate --delete-message={$reportId} --note=\"removed\"")
            ->assertSuccessful();

        $this->assertSame(0, AllianceMessage::where('id', $msgId)->count());
        $report = ContentReport::findOrFail($reportId);
        $this->assertSame(ContentReport::STATUS_RESOLVED, $report->status);
        $this->assertSame('delete_message', $report->moderator_action);
        $this->assertSame('رسالة مخالفة للحذف', $report->target_snapshot['body']);
    }

    public function test_rate_limit_reserves_slot_before_insert_and_keeps_retry_free(): void
    {
        [$u1] = $this->createPlayer('AtomRate', 'atom@chat.test');
        $this->createAlliance($u1, 'حلف السرعة', 'ATM');

        Sanctum::actingAs($u1);
        RateLimiter::clear("alliance_chat:{$u1->id}");

        $attemptsDuringInsert = null;
        AllianceMessage::creating(function () use ($u1, &$attemptsDuringInsert) {
            $attemptsDuringInsert = RateLimiter::attempts("alliance_chat:{$u1->id}");
        });

        try {
            $this->postJson('/api/v1/alliance/chat', [
                'body' => 'اختبار الحجز الذري',
                'client_message_id' => 'atom-1',
            ])->assertCreated();
        } finally {
            AllianceMessage::flushEventListeners();
        }

        // Slot must already be reserved (>= 1) BEFORE the DB insert runs.
        $this->assertSame(1, $attemptsDuringInsert);

        // Retrying the same client_message_id must NOT increment attempts.
        $this->postJson('/api/v1/alliance/chat', [
            'body' => 'اختبار الحجز الذري',
            'client_message_id' => 'atom-1',
        ])->assertOk();
        $this->assertSame(1, RateLimiter::attempts("alliance_chat:{$u1->id}"));
    }
}
