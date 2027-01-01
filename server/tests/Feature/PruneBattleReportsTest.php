<?php

namespace Tests\Feature;

use App\Models\BattleReport;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 2 / stage 2: old battle reports are pruned, referenced ones never are. */
class PruneBattleReportsTest extends TestCase
{
    use RefreshDatabase;

    private function city(): City
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير الفحص',
            'email' => 'prune@andalus.test',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => 'dev-prune',
        ])->assertCreated();

        $user = User::where('email', 'prune@andalus.test')->firstOrFail();
        Sanctum::actingAs($user);

        return $user->currentCity();
    }

    private function report(City $city, int $ageDays): BattleReport
    {
        $report = BattleReport::create([
            'attacker_city_id' => $city->id,
            'defender_city_id' => null,
            'mode' => 'pve',
            'target_label' => 'camp',
            'seed' => 1,
            'winner' => 'attacker',
            'input' => [],
            'result' => [],
            'round_log' => [],
        ]);

        $report->forceFill([
            'created_at' => now()->subDays($ageDays),
            'updated_at' => now()->subDays($ageDays),
        ])->save();

        return $report;
    }

    public function test_old_reports_go_and_new_or_referenced_ones_stay(): void
    {
        $city = $this->city();
        $old = $this->report($city, 120);
        $fresh = $this->report($city, 5);
        $linked = $this->report($city, 200);

        Mail::create([
            'city_id' => $city->id,
            'category' => 'battle',
            'title' => 'تقرير قديم',
            'body' => '...',
            'battle_report_id' => $linked->id,
            'expires_at' => now()->addDays(30),
        ]);

        $this->artisan('game:prune-battle-reports', ['--days' => 90])->assertSuccessful();

        $this->assertDatabaseMissing('battle_reports', ['id' => $old->id]);
        $this->assertDatabaseHas('battle_reports', ['id' => $fresh->id]);
        $this->assertDatabaseHas('battle_reports', ['id' => $linked->id]);
    }

    public function test_dry_run_deletes_nothing(): void
    {
        $city = $this->city();
        $old = $this->report($city, 120);

        $this->artisan('game:prune-battle-reports', ['--days' => 90, '--dry-run' => true])
            ->expectsOutputToContain('Would delete 1 battle report(s)')
            ->assertSuccessful();

        $this->assertDatabaseHas('battle_reports', ['id' => $old->id]);
    }
}
