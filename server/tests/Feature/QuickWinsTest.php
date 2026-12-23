<?php

namespace Tests\Feature;

use App\Game\Services\AccountDeletionService;
use App\Game\Services\NotificationService;
use App\Models\AllianceJoinRequest;
use App\Models\Building;
use App\Models\City;
use App\Models\DailyState;
use App\Models\DeviceToken;
use App\Models\Kingdom;
use App\Models\PlayerBlock;
use App\Models\TimedAction;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Batch 9: heal all, red badges, chest contents, settings and the block list. */
class QuickWinsTest extends TestCase
{
    use RefreshDatabase;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    /** @return array{0: User, 1: City} */
    private function player(string $name): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500,
        ]);
        $email = strtolower($name).'@andalus.test';
        $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit-'.$name,
        ])->assertCreated();
        $user = User::where('email', $email)->firstOrFail();
        $city = $user->currentCity();
        $city->resources()->update(['amount' => 9000, 'capacity' => 100000, 'rate_per_hour' => 0]);

        return [$user, $city];
    }

    private function wound(City $city, string $type, int $tier, int $count): void
    {
        Troop::query()->updateOrCreate(
            ['city_id' => $city->id, 'type' => $type, 'tier' => $tier],
            ['count' => 0, 'wounded' => $count],
        );
    }

    private function hospital(City $city): void
    {
        Building::create([
            'city_id' => $city->id, 'type' => 'hospital', 'plot' => Building::INSIDE_WALL, 'level' => 1,
        ]);
    }

    public function test_heal_all_costs_the_same_as_healing_each_stack_and_returns_everyone(): void
    {
        Carbon::setTestNow('2026-12-23 09:00:00');
        $stacks = [['infantry', 1, 40], ['cavalry', 1, 25], ['siege', 1, 6]];

        // One player heals stack by stack, the other heals all in one go.
        [$slow, $slowCity] = $this->player('Slow');
        [$quick, $quickCity] = $this->player('Quick');
        foreach ([$slowCity, $quickCity] as $city) {
            $this->hospital($city);
            foreach ($stacks as [$type, $tier, $count]) {
                $this->wound($city, $type, $tier, $count);
            }
        }

        Sanctum::actingAs($slow);
        $seconds = 0;
        foreach ($stacks as [$type, $tier, $count]) {
            $this->postJson('/api/v1/city/troops/heal', compact('type', 'tier', 'count'))->assertOk();
            $action = TimedAction::where('city_id', $slowCity->id)->latest('id')->first();
            $seconds += $action->started_at->diffInSeconds($action->finishes_at);
            $action->update(['status' => TimedAction::STATUS_DONE]);
        }

        Sanctum::actingAs($quick);
        $res = $this->postJson('/api/v1/city/troops/heal-all')->assertOk();
        $res->assertJsonPath('army.heal_actions.0.troop_type', 'mixed')
            ->assertJsonPath('army.heal_actions.0.count', 71);
        $action = TimedAction::where('city_id', $quickCity->id)->firstOrFail();
        $this->assertEqualsWithDelta($seconds, $action->started_at->diffInSeconds($action->finishes_at), 3);

        foreach (['wheat', 'wood', 'stone', 'dinar'] as $resource) {
            $this->assertEqualsWithDelta(
                (float) $slowCity->resources()->where('resource', $resource)->value('amount'),
                (float) $quickCity->resources()->where('resource', $resource)->value('amount'),
                0.01,
                $resource,
            );
        }
        $this->assertSame(0, (int) Troop::where('city_id', $quickCity->id)->sum('wounded'));

        // The queue is taken, and there is nobody left to heal.
        $this->postJson('/api/v1/city/troops/heal-all')
            ->assertStatus(422)->assertJsonPath('code', 'healing_busy');

        Carbon::setTestNow($action->finishes_at->copy()->addSecond());
        $this->getJson('/api/v1/city')->assertOk();
        foreach ($stacks as [$type, $tier, $count]) {
            $this->assertSame($count, (int) Troop::where('city_id', $quickCity->id)
                ->where('type', $type)->where('tier', $tier)->value('count'));
        }
        $this->postJson('/api/v1/city/troops/heal-all')
            ->assertStatus(422)->assertJsonPath('code', 'not_enough_wounded');
    }

    public function test_heal_all_takes_nothing_when_the_city_cannot_pay(): void
    {
        [$user, $city] = $this->player('Poor');
        $this->hospital($city);
        $this->wound($city, 'infantry', 1, 200);
        $this->wound($city, 'cavalry', 1, 200);
        $city->resources()->update(['amount' => 1]);

        Sanctum::actingAs($user);
        $this->postJson('/api/v1/city/troops/heal-all')->assertStatus(422);

        $this->assertSame(400, (int) Troop::where('city_id', $city->id)->sum('wounded'));
        $this->assertSame(0, TimedAction::where('city_id', $city->id)->count());
    }

    public function test_badges_agree_with_the_events_screen_and_drop_after_claiming(): void
    {
        [$user, $city] = $this->player('Badges');
        Sanctum::actingAs($user);

        $before = DailyState::count();
        $badges = $this->getJson('/api/v1/city')->assertOk()->json('badges');
        $this->assertSame($before, DailyState::count(), 'reading badges must not write');
        $this->assertSame(1, $badges['sign_in']);
        $this->assertSame(0, $badges['alliance_helps']);

        $events = $this->getJson('/api/v1/events')->assertOk()->json();
        $ready = array_filter($events['daily']['chests'], fn ($c) => $c['ready'] && ! $c['claimed']);
        $this->assertCount($badges['daily_chests'], $ready);

        $this->postJson('/api/v1/events/sign-in')->assertOk()->assertJsonPath('badges.sign_in', 0);
    }

    public function test_alliance_badges_count_helps_and_skip_requests_from_blocked_players(): void
    {
        [$leader, $leaderCity] = $this->player('Leader');
        [$mate, $mateCity] = $this->player('Mate');
        [, $rudeCity] = $this->player('Rude');

        Sanctum::actingAs($leader);
        $this->postJson('/api/v1/alliances', [
            'name' => 'صقور الأندلس', 'tag' => 'FLK', 'emblem' => 'falcon', 'join_mode' => 'approval',
        ])->assertSuccessful();
        $allianceId = $leaderCity->fresh()->allianceMember->alliance_id;

        Sanctum::actingAs($mate);
        $this->postJson("/api/v1/alliances/{$allianceId}/join")->assertOk();
        AllianceJoinRequest::create([
            'alliance_id' => $allianceId, 'city_id' => $rudeCity->id, 'status' => AllianceJoinRequest::STATUS_PENDING,
        ]);

        Sanctum::actingAs($leader);
        $this->getJson('/api/v1/city')->assertJsonPath('badges.alliance_requests', 2);
        $this->postJson('/api/v1/settings/blocks', ['city_id' => $rudeCity->id])->assertOk();
        $this->getJson('/api/v1/city')->assertJsonPath('badges.alliance_requests', 1);

        $request = AllianceJoinRequest::where('city_id', $mateCity->id)->firstOrFail();
        $this->postJson("/api/v1/alliance/requests/{$request->id}/respond", ['approve' => true])->assertOk();
        TimedAction::create([
            'city_id' => $mateCity->id,
            'type' => 'research',
            'payload' => ['tech_key' => 'x'],
            'started_at' => now(),
            'finishes_at' => now()->addHour(),
            'status' => TimedAction::STATUS_PENDING,
        ]);
        $this->getJson('/api/v1/city')->assertJsonPath('badges.alliance_helps', 1);
        $this->postJson('/api/v1/alliance/help-all')->assertOk();
        $this->getJson('/api/v1/city')->assertJsonPath('badges.alliance_helps', 0);
    }

    public function test_free_chests_answer_with_the_same_amounts_the_preview_promised(): void
    {
        [$user] = $this->player('Chests');
        Sanctum::actingAs($user);
        $preview = $this->getJson('/api/v1/city')->json('emir.chest_previews');

        foreach (['starter', 'daily'] as $chest) {
            $reward = $this->postJson("/api/v1/city/emir/chest/{$chest}")->assertOk()->json('reward');
            $this->assertSame($preview[$chest]['materials'], array_sum(array_column($reward['materials'], 'quantity')));
            $this->assertSame($preview[$chest]['gems'], array_sum(array_column($reward['gems'], 'quantity')));
        }
    }

    public function test_muted_notifications_are_not_sent(): void
    {
        config(['game.shop.fcm.enabled' => false]);
        [$user] = $this->player('Quiet');
        DeviceToken::query()->where('user_id', $user->id)->delete();
        DeviceToken::create([
            'user_id' => $user->id, 'fcm_token' => 'fcm-1', 'device_id' => 'phone', 'platform' => 'android',
        ]);
        Sanctum::actingAs($user);

        $this->getJson('/api/v1/settings')->assertOk()
            ->assertJsonPath('settings.notifications.attacks', true)
            ->assertJsonPath('settings.blocked', []);
        $send = fn (string $type) => app(NotificationService::class)->sendToUser($user->fresh(), $type, 't', 'b');
        $this->assertSame(1, $send('attacks'));

        $this->putJson('/api/v1/settings/notifications', ['notifications' => ['attacks' => false, 'made_up' => false]])
            ->assertOk()
            ->assertJsonPath('settings.notifications.attacks', false)
            ->assertJsonPath('settings.notifications.timers', true)
            ->assertJsonMissingPath('settings.notifications.made_up');
        $this->assertSame(0, $send('attacks'));
        $this->assertSame(1, $send('timers'));

        $this->putJson('/api/v1/settings/notifications', ['notifications' => ['attacks' => true]])->assertOk();
        $this->assertSame(1, $send('attacks'));
    }

    public function test_block_list_rules_and_account_deletion(): void
    {
        [$me, $myCity] = $this->player('Myself');
        [$other, $otherCity] = $this->player('Other');
        [, $thirdCity] = $this->player('Third');
        Sanctum::actingAs($me);

        $this->postJson('/api/v1/settings/blocks', ['city_id' => $myCity->id])
            ->assertStatus(422)->assertJsonPath('code', 'cannot_block_self');
        $this->postJson('/api/v1/settings/blocks', ['city_id' => 999999])
            ->assertStatus(422)->assertJsonPath('code', 'unknown_player');

        $this->postJson('/api/v1/settings/blocks', ['city_id' => $otherCity->id])->assertOk();
        $this->postJson('/api/v1/settings/blocks', ['city_id' => $otherCity->id])->assertOk()
            ->assertJsonCount(1, 'settings.blocked')
            ->assertJsonPath('settings.blocked.0.city_name', $otherCity->name);

        config(['game.settings.max_blocks' => 1]);
        $this->postJson('/api/v1/settings/blocks', ['city_id' => $thirdCity->id])
            ->assertStatus(422)->assertJsonPath('code', 'block_list_full');

        // The list is private to its owner.
        Sanctum::actingAs($other);
        $this->getJson('/api/v1/settings')->assertJsonPath('settings.blocked', []);
        $this->deleteJson("/api/v1/settings/blocks/{$otherCity->id}")->assertOk();
        $this->assertSame(1, PlayerBlock::count());

        Sanctum::actingAs($me);
        $this->deleteJson("/api/v1/settings/blocks/{$otherCity->id}")->assertOk()->assertJsonPath('settings.blocked', []);

        $this->postJson('/api/v1/settings/blocks', ['city_id' => $otherCity->id])->assertOk();
        app(AccountDeletionService::class)->deleteUser($me->fresh());
        $this->assertSame(0, PlayerBlock::count());
    }
}
