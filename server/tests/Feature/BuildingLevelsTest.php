<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Services\MarchService;
use App\Models\Building;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 1 / stage 1: the "all levels" ladder of every building type. */
class BuildingLevelsTest extends TestCase
{
    use RefreshDatabase;

    private function createCity(string $email = 'levels@andalus.test'): City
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

    /** @return list<array<string, mixed>> */
    private function levels(string $type): array
    {
        return $this->getJson("/api/v1/buildings/{$type}/levels")
            ->assertOk()
            ->json('levels');
    }

    /** @return array<string, int|float> */
    private function effectsAt(array $rows, int $level): array
    {
        foreach ($rows as $row) {
            if ((int) $row['level'] === $level) {
                $out = [];
                foreach ($row['effects'] as $effect) {
                    $out[$effect['key']] = $effect['value'];
                }

                return $out;
            }
        }

        $this->fail("No row for level {$level}.");
    }

    public function test_every_building_type_returns_one_row_per_level(): void
    {
        $this->createCity();

        foreach (GameConfig::buildingTypes() as $type) {
            $rows = $this->levels($type);
            $max = (int) GameConfig::building($type)['max'];

            $this->assertCount($max, $rows, $type);
            $this->assertSame(range(1, $max), array_column($rows, 'level'), $type);
        }
    }

    public function test_power_rises_with_every_level(): void
    {
        $this->createCity();

        foreach (GameConfig::buildingTypes() as $type) {
            $rows = $this->levels($type);
            $previous = 0;
            foreach ($rows as $row) {
                $power = (int) $row['power'];
                $this->assertGreaterThan($previous, $power, "{$type} level {$row['level']}");
                $previous = $power;
            }
        }
    }

    public function test_rows_carry_cost_time_and_palace_requirement(): void
    {
        $this->createCity();

        $rows = $this->levels('farm');
        $this->assertArrayHasKey('wheat', $rows[0]['cost']);
        $this->assertGreaterThan(0, $rows[0]['base_seconds']);
        $this->assertNull($rows[0]['requires_palace']);
        $this->assertSame(5, $rows[4]['requires_palace']);
    }

    public function test_warehouse_hospital_drill_embassy_and_wall_match_the_real_services(): void
    {
        $city = $this->createCity();
        $marches = app(MarchService::class);

        foreach ([7, 25] as $level) {
            foreach (['warehouse', 'hospital', 'drill_ground', 'embassy', 'wall'] as $type) {
                Building::updateOrCreate(
                    ['city_id' => $city->id, 'type' => $type],
                    ['level' => $level, 'plot' => Building::INSIDE_WALL],
                );
            }

            $city = $city->fresh();

            $warehouse = $this->effectsAt($this->levels('warehouse'), $level);
            $this->assertSame(GameConfig::capacity($level), (int) $warehouse['capacity']);
            $this->assertSame(GameConfig::warehouseBaseProtected($level), (int) $warehouse['protected']);

            $hospital = $this->effectsAt($this->levels('hospital'), $level);
            $this->assertSame(GameConfig::hospitalCapacity($level), (int) $hospital['hospital_capacity']);

            $drill = $this->effectsAt($this->levels('drill_ground'), $level);
            $this->assertSame($marches->marchCap($city), (int) $drill['march_cap']);

            $embassy = $this->effectsAt($this->levels('embassy'), $level);
            $this->assertSame($marches->embassyCapacity($city), (int) $embassy['reinforcement_capacity']);

            $wall = $this->effectsAt($this->levels('wall'), $level);
            $this->assertSame($marches->defenseLineCap($city), (int) $wall['defense_line_cap']);
        }
    }

    public function test_camps_show_batch_cap_speed_and_top_tier(): void
    {
        $this->createCity();

        foreach (GameConfig::campTypes() as $type) {
            $rows = $this->levels($type);
            foreach ([1, 10, 25] as $level) {
                $effects = $this->effectsAt($rows, $level);
                $this->assertSame(GameConfig::trainingBatchCap($level), (int) $effects['training_batch_cap']);
                $this->assertSame(GameConfig::topTierForCampLevel($level), (int) $effects['top_tier']);
                $this->assertSame(GameConfig::campTrainingSpeedForLevel($level), (float) $effects['training_speed']);
            }
        }
    }

    public function test_hero_hall_and_house_of_wisdom_show_their_caps(): void
    {
        $this->createCity();

        $hall = $this->effectsAt($this->levels('hero_hall'), 1);
        $this->assertSame(GameConfig::heroLevelCapForHall(1), (int) $hall['hero_level_cap']);

        $wisdom = $this->effectsAt($this->levels('house_of_wisdom'), 1);
        $this->assertSame(GameConfig::researchUnlockedCount(1), (int) $wisdom['research_unlocked']);
    }

    public function test_unknown_building_is_a_404(): void
    {
        $this->createCity();

        $this->getJson('/api/v1/buildings/dragon_lair/levels')->assertNotFound();
    }

    public function test_the_ladder_needs_a_signed_in_player(): void
    {
        $this->getJson('/api/v1/buildings/farm/levels')->assertUnauthorized();
    }
}
