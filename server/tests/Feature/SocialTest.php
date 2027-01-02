<?php

namespace Tests\Feature;

use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\PlayerBlock;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 3: friends and private messages. */
class SocialTest extends TestCase
{
    use RefreshDatabase;

    private function city(string $email, int $palace = 10): City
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
        $city = $user->currentCity();

        if ($palace !== (int) $city->palace_level) {
            DB::table('cities')->where('id', $city->id)->update(['palace_level' => $palace]);
        }

        return $city->fresh();
    }

    private function actAs(City $city): void
    {
        Sanctum::actingAs(User::query()->findOrFail($city->user_id));
    }

    private function openToEveryone(City $city): void
    {
        $this->actAs($city);
        $this->putJson('/api/v1/social/settings', ['message_policy' => 'everyone'])->assertOk();
    }

    private function send(City $from, City $to, string $clientId): \Illuminate\Testing\TestResponse
    {
        $this->actAs($from);

        return $this->postJson("/api/v1/social/messages/{$to->id}", ['body' => 'مرحبا', 'client_message_id' => $clientId]);
    }

    private function sameAlliance(City ...$cities): void
    {
        $alliance = Alliance::create([
            'kingdom_id' => $cities[0]->kingdom_id,
            'name' => 'حلف الرسائل',
            'tag' => 'MSG',
            'emblem' => 'crescent',
            'join_mode' => Alliance::JOIN_OPEN,
            'leader_city_id' => $cities[0]->id,
            'power' => 0,
        ]);
        foreach ($cities as $member) {
            AllianceMember::create([
                'alliance_id' => $alliance->id, 'city_id' => $member->id, 'rank' => 1,
                'honor_points' => 0, 'joined_at' => now(), 'last_active_at' => now(),
            ]);
        }
    }

    public function test_a_request_becomes_a_friendship_both_ways(): void
    {
        $me = $this->city('social-me@andalus.test');
        $other = $this->city('social-other@andalus.test');

        $this->actAs($me);
        $this->postJson("/api/v1/social/friends/{$other->id}")->assertCreated();

        $this->actAs($other);
        $incoming = $this->getJson('/api/v1/social/friends')->assertOk()->json('incoming');
        $this->assertCount(1, $incoming);

        $this->postJson("/api/v1/social/friends/{$me->id}/accept")->assertOk();

        $mine = $this->getJson('/api/v1/social/friends')->assertOk()->json('accepted');
        $this->assertCount(1, $mine);

        $this->actAs($me);
        $theirs = $this->getJson('/api/v1/social/friends')->assertOk()->json('accepted');
        $this->assertCount(1, $theirs);
    }

    public function test_a_message_reaches_the_other_side_and_is_not_duplicated(): void
    {
        $me = $this->city('msg-me@andalus.test');
        $other = $this->city('msg-other@andalus.test');
        $this->openToEveryone($other);

        $this->actAs($me);
        $first = $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'السلام عليكم',
            'client_message_id' => 'abc-1',
        ])->assertCreated()->json('message.id');

        $again = $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'السلام عليكم',
            'client_message_id' => 'abc-1',
        ])->assertCreated()->json('message.id');

        $this->assertSame($first, $again);

        $this->actAs($other);
        $thread = $this->getJson("/api/v1/social/messages/{$me->id}")->assertOk()->json('messages');
        $this->assertCount(1, $thread);
        $this->assertSame('السلام عليكم', $thread[0]['body']);
    }

    public function test_a_third_player_cannot_read_a_conversation(): void
    {
        $me = $this->city('third-me@andalus.test');
        $other = $this->city('third-other@andalus.test');
        $this->openToEveryone($other);
        $stranger = $this->city('third-stranger@andalus.test');

        $this->actAs($me);
        $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'سري',
            'client_message_id' => 'x-1',
        ])->assertCreated();

        $this->actAs($stranger);
        $thread = $this->getJson("/api/v1/social/messages/{$other->id}")->assertOk()->json('messages');
        $this->assertCount(0, $thread);
    }

    public function test_a_blocked_player_cannot_send_and_cannot_tell(): void
    {
        $me = $this->city('block-me@andalus.test');
        $other = $this->city('block-other@andalus.test');

        PlayerBlock::query()->create([
            'user_id' => $other->user_id,
            'blocked_user_id' => $me->user_id,
        ]);

        $this->actAs($me);
        $res = $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'مرحبا',
            'client_message_id' => 'b-1',
        ])->assertStatus(422);

        $this->assertSame('cannot_message', $res->json('code'));
    }

    public function test_the_policy_and_the_rate_limit_hold(): void
    {
        $me = $this->city('rate-me@andalus.test');
        $other = $this->city('rate-other@andalus.test');

        $this->actAs($other);
        $this->putJson('/api/v1/social/settings', ['message_policy' => 'nobody'])->assertOk();

        $this->actAs($me);
        $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'مرحبا',
            'client_message_id' => 'n-1',
        ])->assertStatus(422)->assertJsonPath('code', 'cannot_message');

        // Open to everyone, then the rate limit bites.
        $this->actAs($other);
        $this->putJson('/api/v1/social/settings', ['message_policy' => 'everyone'])->assertOk();

        $this->actAs($me);
        for ($i = 1; $i <= 10; $i++) {
            $this->postJson("/api/v1/social/messages/{$other->id}", [
                'body' => 'رسالة '.$i,
                'client_message_id' => 'r-'.$i,
            ])->assertCreated();
        }

        $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'كمان وحدة',
            'client_message_id' => 'r-11',
        ])->assertStatus(422)->assertJsonPath('code', 'message_rate_limited');
    }

    public function test_a_low_palace_cannot_message_a_stranger(): void
    {
        $me = $this->city('low-me@andalus.test', 3);
        $other = $this->city('low-other@andalus.test', 10);
        $this->openToEveryone($other);

        $this->actAs($me);
        $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'مرحبا',
            'client_message_id' => 'l-1',
        ])->assertStatus(422)->assertJsonPath('code', 'palace_too_low');
    }

    public function test_the_city_payload_carries_the_unread_badge(): void
    {
        $me = $this->city('badge-me@andalus.test');
        $other = $this->city('badge-other@andalus.test');
        $this->openToEveryone($other);

        $this->actAs($me);
        $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'وحدة',
            'client_message_id' => 'u-1',
        ])->assertCreated();

        $this->actAs($other);
        $this->assertSame(1, $this->getJson('/api/v1/city')->assertOk()->json('social_unread'));
    }

    public function test_deleting_an_account_cleans_every_new_table(): void
    {
        $me = $this->city('del-me@andalus.test');
        $other = $this->city('del-other@andalus.test');
        $this->openToEveryone($other);

        $this->actAs($me);
        $this->postJson("/api/v1/social/friends/{$other->id}")->assertCreated();
        $this->postJson("/api/v1/social/messages/{$other->id}", [
            'body' => 'وداعاً',
            'client_message_id' => 'd-1',
        ])->assertCreated();

        app(\App\Game\Services\AccountDeletionService::class)
            ->deleteUser(User::query()->findOrFail($me->user_id));

        $this->assertDatabaseMissing('friendships', ['city_id' => $me->id]);
        $this->assertDatabaseMissing('friendships', ['friend_city_id' => $me->id]);
        $this->assertDatabaseMissing('private_messages', ['sender_city_id' => $me->id]);
        $this->assertDatabaseMissing('private_messages', ['recipient_city_id' => $me->id]);
        $this->assertDatabaseMissing('city_battle_records', ['city_id' => $me->id]);
    }

    public function test_friends_and_alliance_only_refuses_every_stranger(): void
    {
        $me = $this->city('pol-me@andalus.test', 25);
        $other = $this->city('pol-other@andalus.test');

        // The default policy: even a Palace 25 stranger is refused.
        $this->send($me, $other, 'p-1')->assertStatus(422)->assertJsonPath('code', 'cannot_message');

        // A friend gets through.
        $this->actAs($me);
        $this->postJson("/api/v1/social/friends/{$other->id}")->assertCreated();
        $this->actAs($other);
        $this->postJson("/api/v1/social/friends/{$me->id}/accept")->assertOk();
        $this->send($me, $other, 'p-2')->assertCreated();
    }

    public function test_an_ally_below_palace_five_may_write_under_both_open_policies(): void
    {
        $me = $this->city('ally-me@andalus.test', 2);
        $other = $this->city('ally-other@andalus.test');
        $this->sameAlliance($me, $other);

        $this->send($me, $other, 'al-1')->assertCreated();

        $this->openToEveryone($other);
        $this->send($me, $other, 'al-2')->assertCreated();
    }

    public function test_a_blocked_players_messages_leave_the_unread_badge(): void
    {
        $me = $this->city('ub-me@andalus.test');
        $pest = $this->city('ub-pest@andalus.test');
        $nice = $this->city('ub-nice@andalus.test');
        $this->openToEveryone($me);
        $this->send($pest, $me, 'ub-1')->assertCreated();
        $this->send($pest, $me, 'ub-2')->assertCreated();
        $this->send($nice, $me, 'ub-3')->assertCreated();

        $this->actAs($me);
        $this->assertSame(3, $this->getJson('/api/v1/city')->json('social_unread'));

        PlayerBlock::query()->create(['user_id' => $me->user_id, 'blocked_user_id' => $pest->user_id]);
        $this->assertSame(1, $this->getJson('/api/v1/city')->json('social_unread'));
    }
}
