<?php

namespace Tests\Feature;

use App\Models\City;
use App\Models\Kingdom;
use App\Models\TimedAction;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 5: "what do I do now?" — at most three suggestions, never a purchase. */
class NextStepsTest extends TestCase
{
    use RefreshDatabase;

    private function player(string $email = 'next@andalus.test'): array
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

        return [$user, $user->currentCity()];
    }

    private const PLACES = ['building', 'builder', 'upgradeAny', 'army', 'train', 'heal', 'research', 'heroes', 'forge', 'inventory', 'map', 'alliance', 'quests', 'tutorial'];

    public function test_it_answers_with_at_most_three_ordered_suggestions(): void
    {
        [, $city] = $this->player();

        $res = $this->getJson('/api/v1/city/next-steps')->assertOk()->json('suggestions');

        $this->assertLessThanOrEqual(3, count($res));
        $this->assertGreaterThan(0, count($res));

        $kinds = array_column($res, 'kind');
        $this->assertContains('start_research', $kinds);
        $this->assertContains('train_troops', $kinds);

        foreach ($res as $suggestion) {
            $this->assertNotEmpty($suggestion['kind']);
            $this->assertArrayHasKey('params', $suggestion);
            $this->assertContains($suggestion['go']['place'], self::PLACES);
        }
    }

    public function test_a_busy_research_lab_is_not_suggested(): void
    {
        [, $city] = $this->player('next-research@andalus.test');

        TimedAction::create([
            'city_id' => $city->id,
            'type' => 'research',
            'payload' => ['key' => 'farming'],
            'started_at' => now(),
            'finishes_at' => now()->addHour(),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        $kinds = array_column($this->getJson('/api/v1/city/next-steps')->assertOk()->json('suggestions'), 'kind');
        $this->assertNotContains('start_research', $kinds);
    }

    public function test_wounded_soldiers_are_suggested_with_their_count(): void
    {
        [, $city] = $this->player('next-wounded@andalus.test');
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 10, 'wounded' => 7]);

        // Keep the builder, the House of Wisdom and the camps busy so the wounded are in the top three.
        foreach (['building_upgrade', 'research', 'troop_train'] as $type) {
            TimedAction::create([
                'city_id' => $city->id,
                'type' => $type,
                'payload' => [],
                'started_at' => now(),
                'finishes_at' => now()->addHour(),
                'status' => TimedAction::STATUS_PENDING,
            ]);
        }

        $res = collect($this->getJson('/api/v1/city/next-steps')->assertOk()->json('suggestions'));
        $heal = $res->firstWhere('kind', 'heal_wounded');

        $this->assertNotNull($heal, 'the wounded should be suggested');
        $this->assertSame(7, $heal['params']['count']);
        $this->assertSame('heal', $heal['go']['place']);
    }

    public function test_the_next_palaces_requirement_comes_before_a_plain_upgrade(): void
    {
        [, $city] = $this->player('next-palace@andalus.test');

        // Palace 7 wants the wall (and a camp) at 7 before it can go to 8.
        DB::table('cities')->where('id', $city->id)->update(['palace_level' => 7]);

        $res = collect($this->getJson('/api/v1/city/next-steps')->assertOk()->json('suggestions'));
        $upgrade = $res->firstWhere('kind', 'upgrade_building');

        $this->assertNotNull($upgrade, 'a free builder should be suggested');
        $this->assertTrue($upgrade['params']['for_palace']);
        $this->assertSame('wall', $upgrade['params']['building_type']);

        // A wall the city has not built yet sends the player to the builder, not to a wall sheet.
        if ($upgrade['go']['place'] === 'building') {
            $this->assertSame('wall', $upgrade['go']['key']);
        } else {
            $this->assertSame('builder', $upgrade['go']['place']);
        }
    }

    public function test_it_needs_a_signed_in_player(): void
    {
        $this->app['auth']->forgetGuards();
        $this->getJson('/api/v1/city/next-steps')->assertUnauthorized();
    }
}
