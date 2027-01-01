<?php

namespace Tests\Feature;

use App\Models\City;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\March;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** A send repeated after a lost answer must never send a second army. */
class MarchRequestIdTest extends TestCase
{
    use RefreshDatabase;

    /** @return array{0: User, 1: City} */
    private function createPlayer(string $email, int $x, int $y): array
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
        $city = $user->currentCity();
        $city->update(['x' => $x, 'y' => $y]);
        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1],
            ['count' => 100, 'wounded' => 0],
        );
        MapTile::create([
            'kingdom_id' => $city->kingdom_id,
            'x' => $x + 3,
            'y' => $y + 4,
            'type' => 'enemy',
            'level' => 1,
            'data' => ['enemy_key' => 'bandits'],
        ]);
        Sanctum::actingAs($user);

        return [$user, $city->fresh()];
    }

    /** @return array<string, mixed> */
    private function body(City $city, ?string $requestId, int $count = 60): array
    {
        return array_filter([
            'to_x' => $city->x + 3,
            'to_y' => $city->y + 4,
            'purpose' => 'attack_pve',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => $count]],
            'formation' => 'balanced',
            'request_id' => $requestId,
        ], fn ($v) => $v !== null);
    }

    private function infantry(City $city): int
    {
        return (int) Troop::where('city_id', $city->id)->where('type', 'infantry')->where('tier', 1)->value('count');
    }

    public function test_the_same_request_sends_one_army_and_spends_once(): void
    {
        [, $city] = $this->createPlayer('same-request@andalus.test', 200, 200);

        $this->postJson('/api/v1/map/march', $this->body($city, 'abc-1'))->assertOk();
        $energy = (int) $city->emir()->firstOrFail()->energy;
        $this->assertSame(40, $this->infantry($city));

        // Only 40 soldiers are left: without the number this retry would be "not enough troops".
        $this->postJson('/api/v1/map/march', $this->body($city, 'abc-1'))->assertOk();

        $this->assertSame(1, March::where('city_id', $city->id)->count());
        $this->assertSame(40, $this->infantry($city));
        $this->assertSame($energy, (int) $city->emir()->firstOrFail()->energy);
    }

    public function test_another_number_or_no_number_is_a_new_army(): void
    {
        [, $city] = $this->createPlayer('new-request@andalus.test', 200, 200);

        $this->postJson('/api/v1/map/march', $this->body($city, 'abc-1', 60))->assertOk();
        // Refused (too few soldiers or no free march slot), so it was treated as a new army.
        $this->postJson('/api/v1/map/march', $this->body($city, 'abc-2', 60))->assertStatus(422);
        $this->postJson('/api/v1/map/march', $this->body($city, null, 60))->assertStatus(422);

        $this->assertSame(1, March::where('city_id', $city->id)->count());
        $this->assertSame(40, $this->infantry($city));
    }

    public function test_two_players_may_use_the_same_number(): void
    {
        [, $first] = $this->createPlayer('first-request@andalus.test', 200, 200);
        $this->postJson('/api/v1/map/march', $this->body($first, 'shared'))->assertOk();

        [, $second] = $this->createPlayer('second-request@andalus.test', 260, 260);
        $this->postJson('/api/v1/map/march', $this->body($second, 'shared'))->assertOk();

        $this->assertSame(1, March::where('city_id', $first->id)->count());
        $this->assertSame(1, March::where('city_id', $second->id)->count());
    }

    public function test_a_number_longer_than_64_is_refused(): void
    {
        [, $city] = $this->createPlayer('long-request@andalus.test', 200, 200);

        $this->postJson('/api/v1/map/march', $this->body($city, str_repeat('x', 65)))->assertStatus(422);
        $this->assertSame(0, March::where('city_id', $city->id)->count());
    }
}
