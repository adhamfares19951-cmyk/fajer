<?php

namespace Tests\Feature;

use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 8: seven days from today, today first, in the kingdom's timezone. */
class EventWeekTest extends TestCase
{
    use RefreshDatabase;

    private function player(): User
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير السباق',
            'email' => 'week@andalus.test',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-week',
        ])->assertCreated();

        $user = User::where('email', 'week@andalus.test')->firstOrFail();
        Sanctum::actingAs($user);

        return $user;
    }

    public function test_it_returns_seven_days_from_today_with_the_race_target(): void
    {
        Carbon::setTestNow(Carbon::parse('2026-12-23 09:00:00', 'Asia/Riyadh'));

        try {
            $this->player();
            $res = $this->getJson('/api/v1/events/week')->assertOk();

            $this->assertSame('Asia/Riyadh', $res->json('timezone'));

            $days = $res->json('days');
            $this->assertCount(7, $days);
            $this->assertTrue($days[0]['today']);
            $this->assertSame('2026-12-23', $days[0]['date']);
            $this->assertSame('2026-12-29', $days[6]['date']);

            // 2026-12-23 is a Wednesday: the config's day 3 target.
            $cfg = config('game.events.weekly_race.days');
            $this->assertSame(3, $days[0]['weekday']);
            $this->assertSame($cfg[3]['key'], $days[0]['race_key']);
            $this->assertSame($cfg[3]['quest'], $days[0]['race_quest']);
            $this->assertSame($cfg[1]['key'], $days[5]['race_key']); // Monday
            $this->assertArrayHasKey('events', $days[0]);
        } finally {
            Carbon::setTestNow();
        }
    }

    public function test_it_needs_a_signed_in_player(): void
    {
        $this->app['auth']->forgetGuards();
        $this->getJson('/api/v1/events/week')->assertUnauthorized();
    }
}
