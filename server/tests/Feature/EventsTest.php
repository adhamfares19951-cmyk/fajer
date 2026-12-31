<?php

namespace Tests\Feature;

use App\Game\Services\BonusResolver;
use App\Game\Services\EventService;
use App\Models\Kingdom;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class EventsTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $email = 'events@andalus.test'): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'صاحب المهام',
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);

        return [$user, $user->currentCity()];
    }

    public function test_daily_quests_reset_in_kingdom_timezone_and_grant_milestone_chests(): void
    {
        [$user, $city] = $this->createPlayer();

        // Day 1 at 23:30 Asia/Riyadh (20:30 UTC): login quest gives 20 points automatically.
        Carbon::setTestNow(Carbon::create(2026, 6, 10, 20, 30, 0, 'UTC'));

        $show = $this->getJson('/api/v1/events')->assertOk();
        $this->assertSame('2026-06-10', $show->json('day'));
        $this->assertSame(20, $show->json('daily.points'));

        // Claim 20-point chest (wheat +1500, wood +1500).
        $wheatBefore = (int) $city->resources()->where('resource', 'wheat')->value('amount');
        $this->postJson('/api/v1/events/daily/chest', ['threshold' => 20])->assertOk();
        $this->assertGreaterThanOrEqual($wheatBefore + 1500, (int) $city->resources()->where('resource', 'wheat')->value('amount'));

        // Cannot claim same chest twice on same kingdom day.
        $this->postJson('/api/v1/events/daily/chest', ['threshold' => 20])
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');

        // 45 minutes later -> 00:15 next day in Asia/Riyadh (still 21:15 UTC on June 10!): resets!
        Carbon::setTestNow(Carbon::create(2026, 6, 10, 21, 15, 0, 'UTC'));
        $nextDay = $this->getJson('/api/v1/events')->assertOk();
        $this->assertSame('2026-06-11', $nextDay->json('day'));
        $this->postJson('/api/v1/events/daily/chest', ['threshold' => 20])->assertOk();

        Carbon::setTestNow();
    }

    public function test_sign_in_7_day_cycle_and_single_claim_per_day(): void
    {
        [$user, $city] = $this->createPlayer('signin@andalus.test');
        Carbon::setTestNow(Carbon::create(2026, 6, 1, 12, 0, 0, 'UTC'));

        // Day 1 claim succeeds
        $this->postJson('/api/v1/events/sign-in')
            ->assertOk()
            ->assertJsonPath('sign_in_claim.day', 1);

        // Second claim same day fails
        $this->postJson('/api/v1/events/sign-in')
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_signed_in');

        // Advance 6 more days -> Day 7 grants universal shards + gold + gem
        $goldBefore = (int) $user->wallet->fresh()->gold;
        for ($d = 2; $d <= 7; $d++) {
            Carbon::setTestNow(Carbon::create(2026, 6, $d, 12, 0, 0, 'UTC'));
            $res = $this->postJson('/api/v1/events/sign-in')->assertOk();
            $this->assertSame($d, $res->json('sign_in_claim.day'));
        }

        $this->assertGreaterThan($goldBefore, (int) $user->wallet->fresh()->gold);
        $this->assertGreaterThan(0, (int) $city->gems()->sum('quantity'));

        Carbon::setTestNow();
    }

    public function test_achievement_unlocks_title_and_equipped_title_passes_through_bonus_resolver(): void
    {
        [$user, $city] = $this->createPlayer('title@andalus.test');

        // Meet lord_of_hosts requirement (1,000 troops)
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 1200, 'wounded' => 0]);

        // Cannot equip locked title before claiming achievement
        $this->postJson('/api/v1/events/titles/equip', ['title_key' => 'sword_of_andalus'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'title_locked');

        // Claim achievement -> unlocks sword_of_andalus (+4% all_attack)
        $this->postJson('/api/v1/events/achievements/claim', ['achievement_key' => 'lord_of_hosts'])
            ->assertOk()
            ->assertJsonPath('achievement_claim.title_unlocked', 'sword_of_andalus');

        // Equip title -> BonusResolver returns +0.04 all_attack
        $equipped = fn ($answer) => collect($answer->assertOk()->json('events.titles'))
            ->where('equipped', true)->pluck('key')->all();
        // The answer itself already says what is worn; the app draws it.
        $this->assertSame(['sword_of_andalus'], $equipped(
            $this->postJson('/api/v1/events/titles/equip', ['title_key' => 'sword_of_andalus'])));
        $bonus = app(BonusResolver::class)->forStat($city->fresh(), 'all_attack');
        $this->assertEqualsWithDelta(0.04, $bonus, 0.0001);

        $this->assertSame([], $equipped($this->postJson('/api/v1/events/titles/equip', ['title_key' => null])));
    }

    public function test_weekly_race_and_date_toggled_ramadan_eid_events(): void
    {
        [$user, $city] = $this->createPlayer('cal@andalus.test');

        // Monday 2026-03-02 (during Ramadan 2026-02-18 .. 2026-03-19) -> Zahra Architecture race day!
        Carbon::setTestNow(Carbon::create(2026, 3, 2, 10, 0, 0, 'UTC'));

        $show = $this->getJson('/api/v1/events')->assertOk();
        $this->assertSame('zahra_architecture', $show->json('weekly_race.today_key'));

        // Record upgrade_building progress -> earns 60 race points -> claim 50-point milestone
        app(EventService::class)->recordProgress($city, 'upgrade_building', 1, 60);
        $this->postJson('/api/v1/events/race/claim', ['milestone' => 50])->assertOk();

        // Ramadan is active on 2026-03-02 -> can claim daily gift; Eid al-Fitr is NOT active -> rejected
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'ramadan'])->assertOk();
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'eid_al_fitr'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'event_not_active');

        // Move to Eid al-Fitr 1447 (2026-03-20) -> Eid al-Fitr is active, Ramadan ended
        Carbon::setTestNow(Carbon::create(2026, 3, 20, 10, 0, 0, 'UTC'));
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'eid_al_fitr'])->assertOk();
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'ramadan'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'event_not_active');

        Carbon::setTestNow();
    }

    public function test_hijri_ramadan_and_eid_dates_shift_automatically_across_two_different_years(): void
    {
        [$user, $city] = $this->createPlayer('hijri2y@andalus.test');

        // Year 1: 2026 (Hijri 1447) — Ramadan starts 2026-02-18, Eid al-Fitr 2026-03-20, Eid al-Adha 2026-05-27.
        Carbon::setTestNow(Carbon::create(2026, 2, 18, 10, 0, 0, 'UTC'));
        $y2026 = collect($this->getJson('/api/v1/events')->assertOk()->json('seasonal'))->keyBy('key');
        $this->assertSame('2026-02-18', $y2026['ramadan']['starts_at']);
        $this->assertSame(1447, $y2026['ramadan']['hijri_year']);
        $this->assertTrue($y2026['ramadan']['active']);
        $this->assertSame('2026-03-20', $y2026['eid_al_fitr']['starts_at']);
        $this->assertSame('2026-05-27', $y2026['eid_al_adha']['starts_at']);
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'ramadan'])->assertOk();

        // Year 2: 2027 (Hijri 1448) — Ramadan shifts ~10 days earlier to 2027-02-08, Eid al-Fitr 2027-03-09, Eid al-Adha 2027-05-16.
        Carbon::setTestNow(Carbon::create(2027, 2, 8, 10, 0, 0, 'UTC'));
        $y2027 = collect($this->getJson('/api/v1/events')->assertOk()->json('seasonal'))->keyBy('key');
        $this->assertSame('2027-02-08', $y2027['ramadan']['starts_at']);
        $this->assertSame(1448, $y2027['ramadan']['hijri_year']);
        $this->assertTrue($y2027['ramadan']['active']);
        $this->assertSame('2027-03-09', $y2027['eid_al_fitr']['starts_at']);
        $this->assertSame('2027-05-16', $y2027['eid_al_adha']['starts_at']);
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'ramadan'])->assertOk();

        // 2027-03-09 is Eid al-Fitr 1448 -> active; whereas 2027-03-20 (last year's date) is NOT active!
        Carbon::setTestNow(Carbon::create(2027, 3, 9, 10, 0, 0, 'UTC'));
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'eid_al_fitr'])->assertOk();

        Carbon::setTestNow(Carbon::create(2027, 3, 20, 10, 0, 0, 'UTC'));
        $this->postJson('/api/v1/events/seasonal/claim', ['event_key' => 'eid_al_fitr'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'event_not_active');

        Carbon::setTestNow();
    }
}
