<?php

namespace Tests\Feature;

use App\Game\Services\BattleRecordService;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\CityBattleRecord;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 1: retention, batches, and the counters that must survive the pruning. */
class RetentionTest extends TestCase
{
    use RefreshDatabase;

    private function city(string $email = 'retention@andalus.test'): City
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

        return $user->currentCity();
    }

    private function report(City $city, int $ageDays, string $winner = 'attacker'): BattleReport
    {
        $report = BattleReport::create([
            'attacker_city_id' => $city->id,
            'defender_city_id' => null,
            'mode' => 'pve',
            'target_label' => 'camp',
            'seed' => 1,
            'winner' => $winner,
            'input' => ['troops' => []],
            'result' => ['attacker' => [], 'defender' => []],
            'round_log' => [],
        ]);

        $report->created_at = now()->subDays($ageDays);
        $report->updated_at = now()->subDays($ageDays);
        $report->save();

        app(BattleRecordService::class)->record($report);

        return $report;
    }

    public function test_the_retention_window_comes_from_config(): void
    {
        $this->assertSame(90, (int) config('game.retention.battle_reports_days'));
        $this->assertSame(500, (int) config('game.retention.chunk'));
        $this->assertSame(60, (int) config('game.retention.private_messages_days'));
    }

    public function test_a_linked_report_is_never_deleted(): void
    {
        $city = $this->city();
        $old = $this->report($city, 400);

        DB::table('mails')->insert([
            'city_id' => $city->id,
            'category' => 'battle',
            'title' => 'تقرير',
            'body' => '...',
            'battle_report_id' => $old->id,
            'expires_at' => now()->addDays(30),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $this->artisan('game:prune-battle-reports')->assertSuccessful();

        $this->assertDatabaseHas('battle_reports', ['id' => $old->id]);
    }

    public function test_pruning_deletes_in_batches_and_stops(): void
    {
        $city = $this->city();
        foreach (range(1, 7) as $i) {
            $this->report($city, 200 + $i);
        }

        $this->artisan('game:prune-battle-reports', ['--chunk' => 3])->assertSuccessful();

        $this->assertSame(0, BattleReport::query()->count());
    }

    public function test_the_city_counter_never_shrinks_when_reports_are_pruned(): void
    {
        $city = $this->city();
        $this->report($city, 300, 'attacker');
        $this->report($city, 250, 'defender');
        $this->report($city, 10, 'attacker');

        $before = CityBattleRecord::query()->where('city_id', $city->id)->firstOrFail();
        $this->assertSame(3, $before->reports);
        $this->assertSame(2, $before->wins);
        $this->assertSame(1, $before->losses);

        $this->artisan('game:prune-battle-reports')->assertSuccessful();

        $after = CityBattleRecord::query()->where('city_id', $city->id)->firstOrFail();
        $this->assertSame(3, $after->reports);
        $this->assertSame(2, $after->wins);
        $this->assertSame(1, $after->losses);
        $this->assertSame(1, BattleReport::query()->count());
    }

    public function test_the_backfill_never_doubles(): void
    {
        $city = $this->city();
        $this->report($city, 30);
        $this->report($city, 40);

        $migration = require database_path('migrations/2027_01_03_100000_create_city_battle_records.php');
        DB::table('data_migrations')->where('key', 'night3_city_battle_records_backfill')->delete();
        $migration->up();
        $migration->up();

        $row = CityBattleRecord::query()->where('city_id', $city->id)->firstOrFail();
        $this->assertSame(2, $row->reports);
    }
}
