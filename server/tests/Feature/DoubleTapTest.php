<?php

namespace Tests\Feature;

use App\Game\Services\GiftCodeService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\BattleReport;
use App\Models\Building;
use App\Models\City;
use App\Models\InventoryItem;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\PlayerHero;
use App\Models\TimedAction;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * Night 4 / stage 2: the same tap twice.
 *
 * A second tap must never grant twice, and must never spend twice for the same benefit. PHPUnit runs
 * one request at a time inside one process, so this is the sequential half of the check; the other
 * half is LockOrderTest, which reads the services themselves and proves the decision is made after
 * the row is locked and inside the transaction.
 */
class DoubleTapTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        // Frozen time: resource production must not move the numbers between the two taps.
        Carbon::setTestNow(Carbon::parse('2026-12-26 12:00:00'));
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function city(string $email = 'tap@andalus.test'): City
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير '.substr(md5($email), 0, 6),
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-'.md5($email),
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);

        return $user->currentCity();
    }

    private function quantity(City $city, string $itemKey): int
    {
        return (int) InventoryItem::query()
            ->where('city_id', $city->id)
            ->where('item_key', $itemKey)
            ->value('quantity');
    }

    private function startPalaceUpgrade(City $city): int
    {
        $palace = Building::query()->where('city_id', $city->id)->where('type', 'palace')->firstOrFail();

        $this->postJson('/api/v1/city/buildings/'.$palace->id.'/upgrade')->assertOk();

        $actionId = (int) TimedAction::query()
            ->where('city_id', $city->id)
            ->where('status', TimedAction::STATUS_PENDING)
            ->value('id');

        $this->assertGreaterThan(0, $actionId, 'The upgrade did not open a timer.');

        return $actionId;
    }

    public function test_a_second_tap_on_hero_books_cannot_spend_the_same_books_again(): void
    {
        $city = $this->city('tap-books@andalus.test');

        Building::create([
            'city_id' => $city->id,
            'type' => 'hero_hall',
            'plot' => Building::INSIDE_WALL,
            'level' => 10,
        ]);
        PlayerHero::create([
            'city_id' => $city->id,
            'hero_key' => 'tariq_ibn_ziyad',
            'recruited' => true,
            'level' => 1,
            'stars' => 1,
            'xp' => 0,
            'shards' => 0,
        ]);
        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'hero_book_small', 'quantity' => 1]);

        $first = $this->postJson('/api/v1/city/heroes/tariq_ibn_ziyad/books', ['items' => ['hero_book_small' => 1]])
            ->assertOk();
        $levelAfter = (int) $first->json('books.level_after');

        $this->assertGreaterThan(1, $levelAfter);
        $this->assertSame(0, $this->quantity($city, 'hero_book_small'));

        $this->postJson('/api/v1/city/heroes/tariq_ibn_ziyad/books', ['items' => ['hero_book_small' => 1]])
            ->assertStatus(422)
            ->assertJsonPath('code', 'not_enough_items');

        $this->assertSame($levelAfter, (int) PlayerHero::query()
            ->where('city_id', $city->id)
            ->where('hero_key', 'tariq_ibn_ziyad')
            ->value('level'));
    }

    public function test_a_second_tap_on_a_gift_code_pays_once(): void
    {
        $city = $this->city('tap-gift@andalus.test');
        app(GiftCodeService::class)->create(['gold' => 100], 'TAPONCE', 0);

        $user = User::where('email', 'tap-gift@andalus.test')->firstOrFail();
        $goldBefore = (int) ($user->fresh()->wallet->gold ?? 0);

        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'TAPONCE'])->assertOk();

        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'TAPONCE'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'gift_code_used');

        $this->assertSame($goldBefore + 100, (int) ($user->fresh()->wallet->gold ?? 0));
        $this->assertSame(1, (int) DB::table('gold_ledger')
            ->where('user_id', $user->id)
            ->where('reason', 'gift_code')
            ->count());
    }

    public function test_a_second_tap_on_mail_claim_pays_once(): void
    {
        $city = $this->city('tap-mail@andalus.test');

        $mailId = (int) $this->getJson('/api/v1/mail')->assertOk()->json('mails.0.id');
        $this->assertGreaterThan(0, $mailId, 'A new city has no claimable mail.');

        $this->postJson('/api/v1/mail/'.$mailId.'/claim')->assertOk();
        $afterFirst = $this->getJson('/api/v1/city')->assertOk()->json('resources');

        $this->postJson('/api/v1/mail/'.$mailId.'/claim')
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');

        $this->assertSame($afterFirst, $this->getJson('/api/v1/city')->assertOk()->json('resources'));
    }

    public function test_a_second_tap_on_the_emir_daily_chest_opens_it_once(): void
    {
        $this->city('tap-chest@andalus.test');

        $this->postJson('/api/v1/city/emir/chest/daily')->assertOk();

        $this->postJson('/api/v1/city/emir/chest/daily')
            ->assertStatus(422)
            ->assertJsonPath('code', 'daily_chest_not_ready');
    }

    public function test_a_second_tap_on_the_daily_rewards_pays_once(): void
    {
        $this->city('tap-daily@andalus.test');

        $this->postJson('/api/v1/vip/daily')->assertOk();
        $this->postJson('/api/v1/vip/daily')
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');

        $this->postJson('/api/v1/events/sign-in')->assertOk();
        $this->postJson('/api/v1/events/sign-in')
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_signed_in');
    }

    public function test_a_cancelled_upgrade_cannot_also_finish(): void
    {
        $city = $this->city('tap-cancel@andalus.test');
        $actionId = $this->startPalaceUpgrade($city);

        $this->postJson('/api/v1/city/actions/'.$actionId.'/cancel')->assertOk();

        $refunds = (int) DB::table('resource_ledger')->where('reason', 'building_upgrade_cancel')->count();
        $this->assertGreaterThan(0, $refunds, 'Cancelling paid nothing back.');

        // The second tap is refused, and the refund is not paid twice.
        $this->postJson('/api/v1/city/actions/'.$actionId.'/cancel')
            ->assertStatus(422)
            ->assertJsonPath('code', 'action_done');

        // And the timer never completes afterwards, so the upgrade cannot land on top of the refund.
        $this->travel(10)->minutes();
        $this->getJson('/api/v1/city')->assertOk();

        $this->assertSame(
            $refunds,
            (int) DB::table('resource_ledger')->where('reason', 'building_upgrade_cancel')->count(),
        );
        $this->assertSame(
            TimedAction::STATUS_CANCELLED,
            (string) TimedAction::query()->whereKey($actionId)->value('status'),
        );
        $this->assertSame(1, (int) Building::query()
            ->where('city_id', $city->id)
            ->where('type', 'palace')
            ->value('level'));
    }

    public function test_a_finished_upgrade_cannot_be_cancelled(): void
    {
        $city = $this->city('tap-finish@andalus.test');
        $actionId = $this->startPalaceUpgrade($city);

        $this->travel(10)->minutes();
        $this->getJson('/api/v1/city')->assertOk();

        $this->assertSame(2, (int) Building::query()
            ->where('city_id', $city->id)
            ->where('type', 'palace')
            ->value('level'));

        $this->postJson('/api/v1/city/actions/'.$actionId.'/cancel')
            ->assertStatus(422)
            ->assertJsonPath('code', 'action_done');
    }

    public function test_a_second_tap_on_smart_speedup_cannot_spend_the_same_item_twice(): void
    {
        $city = $this->city('tap-speed@andalus.test');
        $actionId = $this->startPalaceUpgrade($city);

        InventoryItem::create(['city_id' => $city->id, 'item_key' => 'speedup_15m', 'quantity' => 2]);

        $this->postJson('/api/v1/city/actions/'.$actionId.'/smart-speedup')->assertOk();
        $this->assertSame(1, $this->quantity($city, 'speedup_15m'));

        // The timer is now finished: the second tap must be refused, not spend the second item.
        $this->postJson('/api/v1/city/actions/'.$actionId.'/smart-speedup')
            ->assertStatus(422)
            ->assertJsonPath('code', 'action_done');

        $this->assertSame(1, $this->quantity($city, 'speedup_15m'));
    }

    public function test_a_second_tap_on_share_posts_one_message(): void
    {
        $city = $this->city('tap-share@andalus.test');

        $alliance = Alliance::create([
            'kingdom_id' => $city->kingdom_id,
            'name' => 'أنصار الليل',
            'tag' => 'TAP',
            'join_mode' => Alliance::JOIN_OPEN,
            'leader_city_id' => $city->id,
        ]);
        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $city->id,
            'rank' => AllianceMember::RANK_R4,
            'joined_at' => now(),
        ]);

        $report = BattleReport::create([
            'attacker_city_id' => $city->id,
            'defender_city_id' => null,
            'mode' => 'pve',
            'target_label' => 'قطاع طرق',
            'seed' => 7,
            'winner' => 'attacker',
            'input' => [],
            'result' => ['attacker' => ['losses' => 3], 'defender' => ['losses' => 9]],
            'round_log' => [],
        ]);
        $mail = Mail::create([
            'city_id' => $city->id,
            'category' => Mail::CATEGORY_BATTLE,
            'title' => 'تقرير معركة',
            'body' => 'تقرير',
            'battle_report_id' => $report->id,
            'expires_at' => now()->addDays(7),
        ]);

        // A member of an alliance can share the report once (the route answers 201).
        $this->postJson('/api/v1/mail/'.$mail->id.'/share')->assertCreated();

        $this->postJson('/api/v1/mail/'.$mail->id.'/share')
            ->assertStatus(422)
            ->assertJsonPath('code', 'report_already_shared');

        $this->assertSame(1, (int) DB::table('alliance_messages')->where('alliance_id', $alliance->id)->count());
    }
}
