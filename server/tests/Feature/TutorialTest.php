<?php

namespace Tests\Feature;

use App\Models\Building;
use App\Models\Kingdom;
use App\Models\March;
use App\Models\PlayerHero;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class TutorialTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(string $email = 'tutorial@andalus.test'): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير جديد',
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        Sanctum::actingAs($user);

        return [$user, $user->currentCity()];
    }

    public function test_tutorial_steps_require_completion_grant_rewards_and_completion_bonus(): void
    {
        [$user, $city] = $this->createPlayer();

        // Initially active with 10 steps, step 1 not yet ready.
        $this->getJson('/api/v1/tutorial')
            ->assertOk()
            ->assertJsonPath('active', true)
            ->assertJsonPath('total_steps', 10)
            ->assertJsonPath('current_step.key', 'welcome_palace')
            ->assertJsonPath('current_step.ready', false)
            ->assertJsonPath('guaranteed_hero.hero_key', 'yusuf_ibn_tashfin')
            ->assertJsonPath('guaranteed_hero.rarity', 'rare')
            ->assertJsonPath('guaranteed_hero.affects_pity', false)
            ->assertJsonPath('starter_speedups.count', 5)
            ->assertJsonPath('starter_speedups.max_seconds', 900)
            ->assertJsonPath('starter_speedups.expires_after_days', 7);

        // Claiming before completing objective is rejected.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'welcome_palace'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'tutorial_step_not_ready');

        // Satisfy all 10 objectives.
        $city->buildings()->where('type', 'palace')->update(['level' => 4]);
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 50, 'wounded' => 0]);
        Building::create(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0, 'level' => 1]);
        Building::create(['city_id' => $city->id, 'type' => 'house_of_wisdom', 'plot' => 0, 'level' => 1]);
        PlayerHero::create([
            'city_id' => $city->id,
            'hero_key' => 'yusuf_ibn_tashfin',
            'recruited' => true,
            'level' => 1,
            'stars' => 1,
            'shards' => 0,
        ]);
        March::create([
            'city_id' => $city->id,
            'kingdom_id' => $city->kingdom_id,
            'purpose' => 'pve',
            'status' => March::STATUS_MARCHING,
            'from_x' => $city->x,
            'from_y' => $city->y,
            'to_x' => $city->x + 1,
            'to_y' => $city->y,
            'troops' => ['infantry' => [1 => 10]],
            'formation' => 'balanced',
            'departs_at' => now(),
            'arrives_at' => now()->addMinutes(2),
        ]);
        $alliance = \App\Models\Alliance::create([
            'kingdom_id' => $city->kingdom_id,
            'leader_user_id' => $user->id,
            'name' => 'تحالف البداية',
            'tag' => 'STR',
        ]);
        \App\Models\AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $city->id,
            'role' => 'leader',
            'joined_at' => now(),
        ]);

        $goldBefore = (int) $user->wallet->fresh()->gold;

        // Claim step 1 and verify duplicate claim is blocked.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'welcome_palace'])
            ->assertOk()
            ->assertJsonPath('tutorial_claim.step_key', 'welcome_palace')
            ->assertJsonPath('tutorial_claim.completed', false);

        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'welcome_palace'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');

        // Claim remaining steps -> final step grants completion_bonus (+100 gold) & marks completed.
        foreach ([
            'train_first_troops',
            'build_warehouse',
            'upgrade_palace_3',
            'start_first_research',
            'recruit_first_hero',
            'first_world_march',
            'day1_check',
            'day2_alliance',
        ] as $key) {
            $this->postJson('/api/v1/tutorial/claim', ['step_key' => $key])->assertOk();
        }

        $final = $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'day3_growth'])
            ->assertOk()
            ->assertJsonPath('tutorial_claim.completed', true)
            ->assertJsonPath('tutorial_claim.completion_bonus.gold', 100)
            ->assertJsonPath('tutorial.active', false);

        // Total gold gained: 25 + 30 + 50 + 40 + 60 + 100 = 305.
        $this->assertSame($goldBefore + 305, (int) $user->wallet->fresh()->gold);
    }

    public function test_tutorial_can_be_skipped_at_any_time(): void
    {
        [, $city] = $this->createPlayer('skip@andalus.test');
        $city->buildings()->where('type', 'palace')->update(['level' => 2]);

        $this->postJson('/api/v1/tutorial/skip')
            ->assertOk()
            ->assertJsonPath('tutorial.active', false)
            ->assertJsonPath('tutorial.skipped', true);

        // Claiming after skip is rejected.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'welcome_palace'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'tutorial_skipped');
    }
}
