<?php

namespace Tests\Feature;

use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class TrialBoostTest extends TestCase
{
    use RefreshDatabase;

    private function city(): City
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير التجربة', 'email' => 'trial@andalus.test',
            'password' => 'password123', 'password_confirmation' => 'password123',
            'device_name' => 'phpunit', 'device_id' => 'dev-trial',
        ])->assertCreated();

        return City::query()->firstOrFail();
    }

    public function test_it_refuses_on_a_normal_server(): void
    {
        $city = $this->city();
        config(['app.trial_tools' => false]);

        $this->artisan('game:trial-boost', ['cities' => [$city->id]])->assertFailed();

        $this->assertSame(1, $city->fresh()->palace_level);
    }

    public function test_a_boosted_city_can_play_the_trial_steps(): void
    {
        $city = $this->city();
        config(['app.trial_tools' => true]);

        $this->artisan('game:trial-boost')->expectsOutputToContain($city->name)->assertSuccessful();
        $this->artisan('game:trial-boost', ['cities' => [$city->id]])->assertSuccessful();

        $fresh = $city->fresh();
        $this->assertSame(10, $fresh->palace_level);
        $this->assertNull($fresh->shield_until);
        $this->assertSame(15000, (int) $fresh->troops()->sum('count'));
        $this->assertSame(1, $fresh->buildings()->where('type', 'palace')->count());

        // The real screen and the first step of the trial: the palace upgrade starts.
        Sanctum::actingAs(User::query()->firstOrFail());
        $this->getJson('/api/v1/city')->assertOk();
        $palace = $fresh->buildings()->where('type', 'palace')->firstOrFail();
        $this->postJson("/api/v1/city/buildings/{$palace->id}/upgrade")->assertSuccessful();
    }

    public function test_an_unknown_city_or_level_is_refused(): void
    {
        config(['app.trial_tools' => true]);

        $this->artisan('game:trial-boost', ['cities' => ['99']])->assertFailed();
        $this->artisan('game:trial-boost', ['cities' => ['1'], '--level' => '40'])->assertFailed();
    }
}
