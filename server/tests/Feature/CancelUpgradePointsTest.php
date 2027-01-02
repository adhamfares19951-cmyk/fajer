<?php

namespace Tests\Feature;

use App\Models\Building;
use App\Models\City;
use App\Models\DailyState;
use App\Models\Kingdom;
use App\Models\TimedAction;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Starting and cancelling a troop upgrade must never leave quest or race points behind. */
class CancelUpgradePointsTest extends TestCase
{
    use RefreshDatabase;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function city(): City
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500]);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير السباق',
            'email' => 'race@andalus.test',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-race',
        ])->assertCreated();
        $user = User::where('email', 'race@andalus.test')->firstOrFail();
        Sanctum::actingAs($user);
        $city = $user->currentCity();
        DB::table('cities')->where('id', $city->id)->update(['palace_level' => 10]);
        Building::updateOrCreate(['city_id' => $city->id, 'type' => 'infantry_camp', 'plot' => 0], ['level' => 10]);
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 300, 'wounded' => 0]);

        return $city->fresh();
    }

    private function startUpgrade(City $city): TimedAction
    {
        $this->postJson('/api/v1/city/troops/upgrade', [
            'type' => 'infantry', 'from_tier' => 1, 'to_tier' => 2, 'count' => 1,
        ])->assertOk();

        return TimedAction::where('city_id', $city->id)->where('type', 'troop_upgrade')->latest('id')->firstOrFail();
    }

    private function racePoints(City $city): int
    {
        return (int) DailyState::where('city_id', $city->id)->sum('race_points');
    }

    public function test_start_and_cancel_farms_no_race_points(): void
    {
        // Thursday: the training day of the race.
        Carbon::setTestNow(Carbon::parse('2026-12-24 12:00:00'));
        $city = $this->city();

        $action = $this->startUpgrade($city);
        $this->assertSame(60, $this->racePoints($city), 'a real upgrade still scores');
        $this->postJson("/api/v1/city/troops/upgrade/{$action->id}/cancel")->assertOk();

        for ($i = 0; $i < 4; $i++) {
            $action = $this->startUpgrade($city);
            $this->postJson("/api/v1/city/troops/upgrade/{$action->id}/cancel")->assertOk();
        }

        $this->assertSame(0, $this->racePoints($city));
    }

    public function test_the_points_go_back_to_the_day_the_upgrade_started(): void
    {
        // One minute before midnight in Riyadh, cancelled after it.
        Carbon::setTestNow(Carbon::parse('2026-12-24 20:59:58'));
        $city = $this->city();
        $action = $this->startUpgrade($city);
        // Keep it running past midnight, whatever one soldier takes.
        $action->finishes_at = now()->addHour();
        $action->save();
        $before = DailyState::where('city_id', $city->id)->get()->mapWithKeys(
            fn (DailyState $d) => [(string) $d->day => (int) ($d->progress['train_troops'] ?? 0)],
        )->all();
        $this->assertSame([1], array_values($before));

        Carbon::setTestNow(Carbon::parse('2026-12-24 21:05:00'));
        $this->postJson("/api/v1/city/troops/upgrade/{$action->id}/cancel")->assertOk();

        $started = DailyState::where('city_id', $city->id)->orderBy('id')->firstOrFail();
        $this->assertSame(0, (int) ($started->progress['train_troops'] ?? 0));
    }
}
