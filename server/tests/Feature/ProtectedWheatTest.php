<?php

namespace Tests\Feature;

use App\Game\Domain\Formulas;
use App\Game\Services\ResourceService;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 2 / stage 6: the army never eats the Warehouse's protected wheat. */
class ProtectedWheatTest extends TestCase
{
    use RefreshDatabase;

    private function city(string $email = 'wheat@andalus.test', int $warehouseLevel = 5): City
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

        \DB::table('buildings')->updateOrInsert(
            ['city_id' => $city->id, 'type' => 'warehouse'],
            ['level' => $warehouseLevel, 'plot' => 0, 'created_at' => now(), 'updated_at' => now()],
        );

        return $city->fresh();
    }

    private function wheat(City $city, float $amount, float $rate): CityResource
    {
        $row = CityResource::query()
            ->where('city_id', $city->id)
            ->where('resource', 'wheat')
            ->firstOrFail();
        $row->amount = $amount;
        $row->rate_per_hour = $rate;
        $row->settled_at = now();
        $row->save();

        return $row;
    }

    public function test_a_falling_stock_stops_at_the_protected_amount(): void
    {
        $this->assertSame(300.0, Formulas::accrue(1000.0, -100.0, 10_000, 3600 * 24, 300.0));
    }

    public function test_a_stock_already_below_the_protected_amount_stays_put(): void
    {
        // Below the protected amount nothing moves: not down (the army), not up (no income here).
        $this->assertSame(200.0, Formulas::accrue(200.0, -100.0, 10_000, 3600 * 24, 300.0));
        $this->assertSame(300.0, Formulas::accrue(300.0, -100.0, 10_000, 3600 * 24, 300.0));
    }

    public function test_a_rising_stock_is_unchanged_by_the_floor(): void
    {
        $this->assertSame(1100.0, Formulas::accrue(1000.0, 100.0, 10_000, 3600, 300.0));
    }

    public function test_one_long_jump_equals_many_short_ones(): void
    {
        $once = Formulas::accrue(1000.0, -100.0, 10_000, 3600 * 5, 300.0);

        $amount = 1000.0;
        for ($hour = 0; $hour < 5; $hour++) {
            $amount = Formulas::accrue($amount, -100.0, 10_000, 3600, 300.0);
        }

        $this->assertSame($once, $amount);
        $this->assertSame(500.0, $once);
    }

    public function test_the_live_wheat_stops_at_the_warehouse_amount(): void
    {
        $city = $this->city();

        $service = app(ResourceService::class);
        $protected = (float) $service->protectedPerResource($city);
        $this->assertGreaterThan(0, $protected);

        // Start above the protected amount, so the army can eat its way down to it.
        $this->wheat($city, $protected + 50_000.0, -1000.0);

        $live = $service->current($city, Carbon::now()->addHours(240));

        $this->assertSame($protected, $live['wheat']['amount']);
    }

    public function test_live_wheat_below_the_protected_amount_does_not_move(): void
    {
        $city = $this->city();
        $service = app(ResourceService::class);
        $protected = (float) $service->protectedPerResource($city);

        $this->wheat($city, $protected - 5000.0, -1000.0);

        $live = $service->current($city, Carbon::now()->addHours(240));

        $this->assertSame($protected - 5000.0, $live['wheat']['amount']);
    }

    public function test_a_bigger_warehouse_raises_the_stopping_point(): void
    {
        $small = $this->city('wheat-small@andalus.test', 3);
        $big = $this->city('wheat-big@andalus.test', 20);

        $service = app(ResourceService::class);
        $this->assertGreaterThan(
            $service->protectedPerResource($small),
            $service->protectedPerResource($big),
        );
    }

    public function test_other_resources_keep_falling_to_zero(): void
    {
        $city = $this->city();
        $row = CityResource::query()
            ->where('city_id', $city->id)
            ->where('resource', 'wood')
            ->firstOrFail();
        $row->amount = 500.0;
        $row->rate_per_hour = -100.0;
        $row->settled_at = now();
        $row->save();

        $live = app(ResourceService::class)->current($city, Carbon::now()->addHours(24));

        $this->assertSame(0.0, $live['wood']['amount']);
    }
}
