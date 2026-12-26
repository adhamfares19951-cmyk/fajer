<?php

namespace Tests\Feature;

use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\AllianceMessage;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\PlayerBlock;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Batch 15b: public player card + latest alliance message for the city and map strip. */
class PlayerProfileTest extends TestCase
{
    use RefreshDatabase;

    /** @return array{0: User, 1: City} */
    private function createPlayer(string $name): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $email = strtolower($name).'@profile.test';
        $this->postJson('/api/v1/auth/register', [
            'name' => $name,
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();

        return [$user, $user->currentCity()];
    }

    private function allianceWith(City $leader, City ...$members): Alliance
    {
        $alliance = Alliance::create([
            'kingdom_id' => $leader->kingdom_id,
            'name' => 'فرسان قرطبة',
            'tag' => 'QRT',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'leader_city_id' => $leader->id,
        ]);
        foreach ([$leader, ...$members] as $i => $city) {
            AllianceMember::create([
                'alliance_id' => $alliance->id,
                'city_id' => $city->id,
                'rank' => $i === 0 ? 5 : 1,
                'joined_at' => now()->subDay(),
                'last_active_at' => now(),
            ]);
        }

        return $alliance;
    }

    private function say(Alliance $alliance, City $city, string $body, int $minutesAgo): AllianceMessage
    {
        return AllianceMessage::create([
            'alliance_id' => $alliance->id,
            'sender_user_id' => $city->user_id,
            'sender_city_id' => $city->id,
            'client_message_id' => "{$city->id}-{$body}",
            'sender_name' => $city->name,
            'sender_rank' => 1,
            'body' => $body,
            'created_at' => now()->subMinutes($minutesAgo),
        ]);
    }

    public function test_profile_shows_public_facts_and_nothing_private(): void
    {
        [$me, $mine] = $this->createPlayer('Viewer');
        [, $other] = $this->createPlayer('Target');
        $this->allianceWith($other);
        $other->update(['equipped_title' => 'banner_bearer', 'power' => 1234]);

        $this->app['auth']->forgetGuards();
        $this->getJson("/api/v1/players/{$other->id}")->assertUnauthorized();

        Sanctum::actingAs($me);
        $player = $this->getJson("/api/v1/players/{$other->id}")
            ->assertOk()
            ->assertJsonPath('player.name', $other->name)
            ->assertJsonPath('player.power', 1234)
            ->assertJsonPath('player.title_key', 'banner_bearer')
            ->assertJsonPath('player.alliance.tag', 'QRT')
            ->assertJsonPath('player.alliance.rank', 5)
            ->assertJsonPath('player.is_mine', false)
            ->assertJsonPath('player.is_blocked', false)
            ->json('player');

        // An exact list, so a private field can't slip in later unnoticed.
        $this->assertEqualsCanonicalizing([
            'city_id', 'name', 'x', 'y', 'palace_level', 'power', 'emir_level',
            'title_key', 'alliance', 'is_mine', 'is_blocked',
        ], array_keys($player));

        $this->getJson("/api/v1/players/{$mine->id}")
            ->assertOk()
            ->assertJsonPath('player.is_mine', true)
            ->assertJsonPath('player.alliance', null);
    }

    public function test_profile_knows_my_block_but_never_tells_the_blocked_player(): void
    {
        [$me, $mine] = $this->createPlayer('Viewer');
        [$them, $other] = $this->createPlayer('Target');
        PlayerBlock::create(['user_id' => $me->id, 'blocked_user_id' => $them->id]);

        Sanctum::actingAs($me);
        $this->getJson("/api/v1/players/{$other->id}")->assertJsonPath('player.is_blocked', true);

        Sanctum::actingAs($them);
        $this->getJson("/api/v1/players/{$mine->id}")->assertJsonPath('player.is_blocked', false);
    }

    public function test_unknown_player_or_another_kingdom_is_refused(): void
    {
        [$me] = $this->createPlayer('Viewer');
        [, $other] = $this->createPlayer('Target');
        $far = Kingdom::create([
            'slug' => 'granada',
            'name' => 'غرناطة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);
        $other->update(['kingdom_id' => $far->id]);

        Sanctum::actingAs($me);
        $this->getJson("/api/v1/players/{$other->id}")->assertStatus(422)->assertJsonPath('code', 'unknown_player');
        $this->getJson('/api/v1/players/999999')->assertStatus(422)->assertJsonPath('code', 'unknown_player');
        $this->getJson('/api/v1/players/abc')->assertNotFound();
    }

    public function test_latest_message_skips_blocked_senders_and_old_or_foreign_messages(): void
    {
        [$me, $mine] = $this->createPlayer('Viewer');
        [$them, $ally] = $this->createPlayer('Ally');
        [, $stranger] = $this->createPlayer('Stranger');

        Sanctum::actingAs($me);
        $this->getJson('/api/v1/alliance/chat/latest')->assertStatus(403)->assertJsonPath('code', 'not_in_alliance');

        $alliance = $this->allianceWith($mine, $ally);
        $this->say($alliance, $ally, 'قبل انضمامي', 60 * 48);
        $this->getJson('/api/v1/alliance/chat/latest')
            ->assertOk()
            ->assertJsonPath('message', null)
            ->assertJsonPath('poll_interval_seconds', config('game.chat.preview_poll_interval_seconds'));

        $this->say($alliance, $mine, 'رسالتي', 10);
        $this->say($alliance, $ally, 'رسالة حليفي', 5);
        $this->getJson('/api/v1/alliance/chat/latest')->assertJsonPath('message.body', 'رسالة حليفي');

        PlayerBlock::create(['user_id' => $me->id, 'blocked_user_id' => $them->id]);
        $this->getJson('/api/v1/alliance/chat/latest')
            ->assertJsonPath('message.body', 'رسالتي')
            ->assertJsonPath('message.is_mine', true);

        $foreign = Alliance::create([
            'kingdom_id' => $stranger->kingdom_id,
            'name' => 'غرباء',
            'tag' => 'GHR',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'leader_city_id' => $stranger->id,
        ]);
        $this->say($foreign, $stranger, 'سر تحالف ثاني', 1);
        $this->getJson('/api/v1/alliance/chat/latest')->assertJsonPath('message.body', 'رسالتي');
    }
}
