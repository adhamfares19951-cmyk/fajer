<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 1 / stage 2: what every Palace level opens. */
class PalaceMilestonesTest extends TestCase
{
    use RefreshDatabase;

    private function createCity(string $email = 'milestones@andalus.test'): City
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

    /** @return array<string, mixed> */
    private function answer(): array
    {
        return $this->getJson('/api/v1/city/palace-milestones')->assertOk()->json();
    }

    public function test_every_building_unlock_appears_once_at_its_level(): void
    {
        $this->createCity();
        $milestones = $this->answer()['milestones'];

        foreach (GameConfig::buildingTypes() as $type) {
            $unlock = (int) (GameConfig::building($type)['unlock'] ?? 0);
            if ($unlock <= 0) {
                continue;
            }

            $found = [];
            foreach ($milestones as $row) {
                foreach ($row['opens'] as $open) {
                    if ($open['kind'] === 'building' && $open['key'] === $type) {
                        $found[] = (int) $row['level'];
                    }
                }
            }

            $this->assertSame([$unlock], $found, $type);
        }
    }

    public function test_the_second_builder_arrives_at_its_configured_level(): void
    {
        $this->createCity();
        $milestones = $this->answer()['milestones'];
        $level = GameConfig::secondBuilderPalaceLevel();

        $found = [];
        foreach ($milestones as $row) {
            foreach ($row['opens'] as $open) {
                if ($open['kind'] === 'builder') {
                    $found[] = [(int) $row['level'], (int) $open['value']];
                }
            }
        }

        $this->assertContains([$level, GameConfig::builderQueues($level)], $found);
    }

    public function test_plots_and_requirements_come_from_the_settings(): void
    {
        $this->createCity();
        $milestones = $this->answer()['milestones'];

        $plots = [];
        $requires = [];
        foreach ($milestones as $row) {
            foreach ($row['opens'] as $open) {
                if ($open['kind'] === 'plot') {
                    $plots[(int) $open['key']] = (int) $row['level'];
                }
                if ($open['kind'] === 'requires') {
                    $requires[$open['key']] = (int) $row['level'];
                }
            }
        }

        foreach (GameConfig::plots() as $plot => $level) {
            if ((int) $level > 1) {
                $this->assertSame((int) $level, $plots[(int) $plot] ?? null, "plot {$plot}");
            }
        }

        $this->assertSame(8, $requires['wall'] ?? null);
        $this->assertSame(8, $requires['any_camp'] ?? null);
        $this->assertSame(16, $requires['warehouse'] ?? null);
    }

    public function test_reached_follows_the_players_palace(): void
    {
        $city = $this->createCity();
        $city->forceFill(['palace_level' => 5])->save();

        $answer = $this->answer();
        $this->assertSame(5, (int) $answer['palace_level']);

        foreach ($answer['milestones'] as $row) {
            $this->assertSame(
                (int) $row['level'] <= 5,
                (bool) $row['reached'],
                "level {$row['level']}",
            );
        }
    }

    public function test_it_needs_a_signed_in_player(): void
    {
        $this->getJson('/api/v1/city/palace-milestones')->assertUnauthorized();
    }
}
