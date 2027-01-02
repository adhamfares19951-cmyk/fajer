<?php

namespace Tests\Feature;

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

        // Back to the default, then the rate limit bites.
        $this->actAs($other);
        $this->putJson('/api/v1/social/settings', ['message_policy' => 'friends_alliance'])->assertOk();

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
}
