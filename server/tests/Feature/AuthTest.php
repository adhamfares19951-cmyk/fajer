<?php

namespace Tests\Feature;

use App\Models\City;
use App\Models\MapTile;
use App\Models\User;
use Database\Seeders\KingdomSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AuthTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(KingdomSeeder::class);
    }

    private function register(array $overrides = []): \Illuminate\Testing\TestResponse
    {
        return $this->postJson('/api/v1/auth/register', array_merge([
            'name' => 'ثائر',
            'email' => 'thaer@example.com',
            'password' => 'secret-pass-1',
            'city_name' => 'قلعة الفجر',
            'device_name' => 'pixel-7',
        ], $overrides));
    }

    public function test_register_creates_user_wallet_city_buildings_and_resources(): void
    {
        $response = $this->register();

        $response->assertCreated()
            ->assertJsonStructure([
                'token',
                'user' => ['id', 'name', 'email', 'gold', 'vip_level'],
                'city' => ['id', 'name', 'x', 'y', 'palace_level', 'power', 'kingdom', 'resources', 'buildings', 'server_time'],
            ])
            ->assertJsonPath('user.gold', 500)
            ->assertJsonPath('city.name', 'قلعة الفجر')
            ->assertJsonPath('city.palace_level', 1);

        $city = City::firstOrFail();
        $this->assertSame(4, $city->buildings()->count());
        $this->assertSame(5, $city->resources()->count());
        $this->assertDatabaseHas('buildings', ['city_id' => $city->id, 'type' => 'farm', 'plot' => 1, 'level' => 1]);
        $this->assertDatabaseHas('city_resources', ['city_id' => $city->id, 'resource' => 'wheat', 'rate_per_hour' => 100]);
        $this->assertDatabaseHas('city_resources', ['city_id' => $city->id, 'resource' => 'stone', 'rate_per_hour' => 0]);
        $this->assertDatabaseHas('city_resources', ['city_id' => $city->id, 'resource' => 'iron', 'amount' => 0, 'rate_per_hour' => 0]);
        $this->assertDatabaseHas('resource_ledger', ['city_id' => $city->id, 'reason' => 'starting_grant']);
        $this->assertTrue(MapTile::where('owner_city_id', $city->id)->where('type', 'city')->exists());
        $this->assertSame(1, $city->kingdom->fresh()->player_count);
    }

    public function test_city_is_placed_inside_the_margins_and_outside_the_centre(): void
    {
        $this->register();
        $city = City::firstOrFail();
        $map = config('game.map');

        $this->assertGreaterThanOrEqual($map['edge_margin'], $city->x);
        $this->assertLessThanOrEqual($map['size'] - 1 - $map['edge_margin'], $city->x);
        $centre = intdiv($map['size'], 2);
        $this->assertGreaterThanOrEqual($map['centre_exclusion_radius'] ** 2, ($city->x - $centre) ** 2 + ($city->y - $centre) ** 2);
    }

    public function test_city_name_defaults_to_the_player_name(): void
    {
        $this->register(['city_name' => null])->assertCreated()->assertJsonPath('city.name', 'ثائر');
    }

    public function test_register_rejects_duplicate_email_and_name(): void
    {
        $this->register()->assertCreated();

        $this->register(['name' => 'آخر'])->assertUnprocessable()->assertJsonValidationErrors('email');
        $this->register(['email' => 'other@example.com'])->assertUnprocessable()->assertJsonValidationErrors('name');
    }

    public function test_register_fails_cleanly_when_no_kingdom_is_open(): void
    {
        \App\Models\Kingdom::query()->update(['open_for_signup' => false]);

        $this->register()->assertStatus(503)->assertJsonPath('code', 'no_kingdom');
        $this->assertSame(0, User::count());
    }

    public function test_login_returns_a_token_and_the_city(): void
    {
        $this->register();

        $this->postJson('/api/v1/auth/login', [
            'email' => 'thaer@example.com',
            'password' => 'secret-pass-1',
            'device_name' => 'pixel-7',
        ])->assertOk()->assertJsonStructure(['token', 'user', 'city' => ['resources']]);
    }

    public function test_login_rejects_a_wrong_password(): void
    {
        $this->register();

        $this->postJson('/api/v1/auth/login', [
            'email' => 'thaer@example.com',
            'password' => 'wrong-pass',
            'device_name' => 'pixel-7',
        ])->assertUnprocessable()->assertJsonValidationErrors('email');
    }

    public function test_me_and_logout_need_a_token_and_logout_revokes_it(): void
    {
        $this->getJson('/api/v1/me')->assertUnauthorized();

        $token = $this->register()->json('token');

        $this->withToken($token)->getJson('/api/v1/me')->assertOk()->assertJsonPath('name', 'ثائر');
        $this->withToken($token)->postJson('/api/v1/auth/logout')->assertNoContent();

        $this->assertDatabaseCount('personal_access_tokens', 0);
    }
}
