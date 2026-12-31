<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Services\HeroService;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\Building;
use App\Models\DailyState;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\MapTile;
use App\Models\March;
use App\Models\PlayerHero;
use App\Models\Research;
use App\Models\TimedAction;
use App\Models\Troop;
use App\Models\TutorialState;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use PHPUnit\Framework\Attributes\DataProvider;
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

    public function test_tutorial_10_steps_require_completion_grant_rewards_and_completion_bonus(): void
    {
        [$user, $city] = $this->createPlayer();

        // Initially active with 10 steps, step 1 not yet ready, and 5 beginner free speed-ups.
        $this->getJson('/api/v1/tutorial')
            ->assertOk()
            ->assertJsonPath('active', true)
            ->assertJsonPath('total_steps', 10)
            ->assertJsonPath('current_step.key', 'upgrade_palace_2')
            ->assertJsonPath('current_step.ready', false)
            ->assertJsonPath('free_speedups_remaining', 5);

        // Claiming before completing objective is rejected.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'upgrade_palace_2'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'tutorial_step_not_ready');

        // Satisfy all 10 objectives.
        $city->update(['palace_level' => 3]);
        $city->buildings()->where('type', 'palace')->update(['level' => 3]);
        Building::create(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0, 'level' => 1]);
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 200, 'wounded' => 0]);
        Building::create(['city_id' => $city->id, 'type' => 'hero_hall', 'plot' => 0, 'level' => 1]);
        PlayerHero::create([
            'city_id' => $city->id,
            'hero_key' => 'abd_al_rahman_i',
            'recruited' => true,
            'level' => 1,
            'stars' => 1,
            'shards' => 0,
        ]);
        Research::create(['city_id' => $city->id, 'tech_key' => 'agriculture', 'level' => 1]);
        March::create([
            'city_id' => $city->id,
            'purpose' => 'attack_pve',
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
        Mail::query()->where('city_id', $city->id)->update(['read_at' => now()]);
        DailyState::create([
            'city_id' => $city->id,
            'day' => now()->format('Y-m-d'),
            'progress' => ['daily_login' => 1],
            'claimed_chests' => [20],
            'race_points' => 0,
            'race_claimed' => [],
            'seasonal_claimed' => [],
        ]);

        $goldBefore = (int) $user->wallet->fresh()->gold;
        $sealsBefore = (int) $city->heroRecruitState->fresh()->summon_seals;

        // Claim step 1 and verify duplicate claim is blocked.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'upgrade_palace_2'])
            ->assertOk()
            ->assertJsonPath('tutorial_claim.step_key', 'upgrade_palace_2')
            ->assertJsonPath('tutorial_claim.completed', false);

        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'upgrade_palace_2'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');

        // Claim steps 2..9.
        foreach ([
            'build_warehouse',
            'train_first_troops',
            'build_hero_hall',
            'recruit_first_hero',
            'upgrade_palace_3',
            'first_research',
            'first_bandit_battle',
            'open_mail',
        ] as $key) {
            $this->postJson('/api/v1/tutorial/claim', ['step_key' => $key])->assertOk();
        }

        // Step 10 grants completion_bonus (+100 gold, +500 dinar, +1 summon_seal) & marks completed.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'claim_daily_quest'])
            ->assertOk()
            ->assertJsonPath('tutorial_claim.completed', true)
            ->assertJsonPath('tutorial_claim.completion_bonus.gold', 100)
            ->assertJsonPath('tutorial_claim.completion_bonus.summon_seals', 1)
            ->assertJsonPath('tutorial.active', false);

        // Total gold gained: 25 + 25 + 30 + 20 + 30 + 100 = 230.
        $this->assertSame($goldBefore + 230, (int) $user->wallet->fresh()->gold);
        $this->assertSame($sealsBefore + 1, (int) $city->heroRecruitState->fresh()->summon_seals);
    }

    public function test_train_first_troops_requires_200_and_is_affordable_for_new_player(): void
    {
        [, $city] = $this->createPlayer('train200@andalus.test');

        // Steps 1 & 2 completed on a fresh city.
        $city->update(['palace_level' => 2]);
        $city->buildings()->where('type', 'palace')->update(['level' => 2]);
        Building::create(['city_id' => $city->id, 'type' => 'warehouse', 'plot' => 0, 'level' => 1]);
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'upgrade_palace_2'])->assertOk();
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'build_warehouse'])->assertOk();

        // 150 troops is not enough for the 200-troop target.
        Troop::create(['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1, 'count' => 150, 'wounded' => 0]);
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'train_first_troops'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'tutorial_step_not_ready');

        // Fresh player can actually queue 200 T1 troops in a single Barracks Lv1 batch.
        $this->postJson('/api/v1/city/troops/train', [
            'type' => 'infantry',
            'tier' => 1,
            'count' => 200,
        ])->assertSuccessful();

        // Once 200 troops exist, step 3 becomes claimable.
        Troop::where('city_id', $city->id)->update(['count' => 200]);
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'train_first_troops'])->assertOk();
    }

    public function test_tutorial_can_be_skipped_and_resumed_without_double_claiming(): void
    {
        [, $city] = $this->createPlayer('skip@andalus.test');
        $city->update(['palace_level' => 2]);
        $city->buildings()->where('type', 'palace')->update(['level' => 2]);

        // Claim step 1 first.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'upgrade_palace_2'])->assertOk();

        // Skip tutorial.
        $this->postJson('/api/v1/tutorial/skip')
            ->assertOk()
            ->assertJsonPath('tutorial.active', false)
            ->assertJsonPath('tutorial.skipped', true);

        // Claiming while skipped is rejected.
        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'build_warehouse'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'tutorial_skipped');

        // Resume from Settings -> active again, step 1 still claimed (no double claim).
        $this->postJson('/api/v1/tutorial/resume')
            ->assertOk()
            ->assertJsonPath('tutorial.active', true)
            ->assertJsonPath('tutorial.skipped', false)
            ->assertJsonPath('tutorial.claimed_count', 1)
            ->assertJsonPath('tutorial.current_step.key', 'build_warehouse');

        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'upgrade_palace_2'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');
    }

    /** @return array<string, array{0: string, 1: bool}> */
    public static function firstPulls(): array
    {
        return [
            'free basic' => ['basic', true],
            'free advanced' => ['advanced', true],
            'basic with a seal' => ['basic', false],
            'advanced with seals' => ['advanced', false],
        ];
    }

    #[DataProvider('firstPulls')]
    public function test_first_pull_gives_everyone_the_same_rare_hero_and_leaves_pity_alone(string $banner, bool $free): void
    {
        [, $city] = $this->createPlayer('firsthero@andalus.test');
        Building::create(['city_id' => $city->id, 'type' => 'hero_hall', 'plot' => 0, 'level' => 1]);
        $city->heroRecruitState()->update(['advanced_pity' => 5]);
        $expected = GameConfig::tutorialConfig()['guaranteed_hero']['hero_key'];

        $this->postJson('/api/v1/city/heroes/pull', ['banner' => $banner, 'free' => $free])
            ->assertOk()
            ->assertJsonPath('pull.hero_key', $expected)
            ->assertJsonPath('pull.rarity', 'rare')
            ->assertJsonPath('pull.is_duplicate', false)
            ->assertJsonPath('pull.advanced_pity', 5);
        $this->assertSame('march', GameConfig::heroDef($expected)['scope']);

        // The second pull follows the normal odds again and moves the pity counter.
        $city->heroRecruitState()->update(['free_advanced_at' => null]);
        $second = app(HeroService::class)->pull($city, 'advanced', true, roll: 1);
        $this->assertSame('common', $second['rarity']);
        $this->assertSame(6, $second['advanced_pity']);
    }

    public function test_steps_of_the_older_guide_do_not_count_as_progress(): void
    {
        [, $city] = $this->createPlayer('oldguide@andalus.test');
        TutorialState::query()->where('city_id', $city->id)->update([
            'claimed_steps' => json_encode(array_map(fn (int $i) => "old_step_{$i}", range(1, 10))),
        ]);
        $city->buildings()->where('type', 'palace')->update(['level' => 2]);

        $this->postJson('/api/v1/tutorial/claim', ['step_key' => 'upgrade_palace_2'])
            ->assertOk()
            ->assertJsonPath('tutorial_claim.completed', false)
            ->assertJsonPath('tutorial.claimed_count', 1);
    }

    public function test_new_city_spawns_nearby_lv1_bandit_camp(): void
    {
        [, $city] = $this->createPlayer('bandit@andalus.test');

        $bandit = MapTile::query()
            ->where('kingdom_id', $city->kingdom_id)
            ->where('type', 'enemy')
            ->where('level', 1)
            ->get()
            ->first(function (MapTile $t) use ($city) {
                $dist = max(abs($t->x - $city->x), abs($t->y - $city->y));

                return $dist >= 1 && $dist <= 3 && (($t->data['enemy_key'] ?? '') === 'bandits');
            });

        $this->assertNotNull($bandit, 'Expected a Lv1 bandit camp within 1..3 tiles of the newly founded city.');
    }

    public function test_beginner_free_speedups_respect_cap_and_7_day_expiry(): void
    {
        [, $city] = $this->createPlayer('speedup@andalus.test');
        $palace = $city->buildings()->where('type', 'palace')->firstOrFail();

        // 1) Timer <= 15 min succeeds with mode=beginner_free and decrements remaining 5 -> 4.
        $shortAction = TimedAction::create([
            'city_id' => $city->id,
            'type' => 'building_upgrade',
            'payload' => ['building_id' => $palace->id, 'building_type' => 'palace', 'to_level' => 2],
            'started_at' => now(),
            'finishes_at' => now()->addMinutes(10),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        $this->postJson("/api/v1/city/actions/{$shortAction->id}/speedup", ['mode' => 'beginner_free'])
            ->assertOk()
            ->assertJsonPath('tutorial.free_speedups_remaining', 4);

        // 2) Timer > 15 min is rejected.
        $longAction = TimedAction::create([
            'city_id' => $city->id,
            'type' => 'building_upgrade',
            'payload' => ['building_id' => $palace->id, 'building_type' => 'palace', 'to_level' => 3],
            'started_at' => now(),
            'finishes_at' => now()->addMinutes(25),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        $this->postJson("/api/v1/city/actions/{$longAction->id}/speedup", ['mode' => 'beginner_free'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'timer_too_long');

        // 3) Expired (> 7 days) is rejected even on a short timer.
        TutorialState::query()->where('city_id', $city->id)->update([
            'free_speedups_expires_at' => now()->subMinute(),
        ]);
        $shortAction2 = TimedAction::create([
            'city_id' => $city->id,
            'type' => 'building_upgrade',
            'payload' => ['building_id' => $palace->id, 'building_type' => 'palace', 'to_level' => 3],
            'started_at' => now(),
            'finishes_at' => now()->addMinutes(5),
            'status' => TimedAction::STATUS_PENDING,
        ]);

        $this->postJson("/api/v1/city/actions/{$shortAction2->id}/speedup", ['mode' => 'beginner_free'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'beginner_speedups_expired');
    }

    public function test_three_day_starter_quests_unlock_by_day_and_include_day2_alliance(): void
    {
        [, $city] = $this->createPlayer('starter@andalus.test');
        $city->update(['palace_level' => 3]);

        // Day 1 quest can be claimed immediately once ready.
        $this->postJson('/api/v1/tutorial/starter/claim', ['quest_key' => 'd1_palace_3'])
            ->assertOk()
            ->assertJsonPath('starter_claim.quest_key', 'd1_palace_3');

        // Duplicate claim blocked.
        $this->postJson('/api/v1/tutorial/starter/claim', ['quest_key' => 'd1_palace_3'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'already_claimed');

        // Day 2 quest is locked on Day 1 even if player joined an alliance.
        $alliance = Alliance::create([
            'kingdom_id' => $city->kingdom_id,
            'name' => 'أندلس',
            'tag' => 'AND',
            'emblem' => 'crescent',
            'join_mode' => 'open',
            'leader_city_id' => $city->id,
        ]);
        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $city->id,
            'rank' => 5,
            'honor_points' => 0,
        ]);

        $this->postJson('/api/v1/tutorial/starter/claim', ['quest_key' => 'd2_join_or_create_alliance'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'starter_day_locked');

        // Simulate Day 2 (city created 25 hours ago) -> Day 2 alliance quest is now claimable.
        $city->forceFill(['created_at' => now()->subHours(25)])->save();

        $this->postJson('/api/v1/tutorial/starter/claim', ['quest_key' => 'd2_join_or_create_alliance'])
            ->assertOk()
            ->assertJsonPath('starter_claim.quest_key', 'd2_join_or_create_alliance')
            ->assertJsonPath('starter_claim.reward.gold', 40);

        // After 7-day window expires -> rejected.
        $city->forceFill(['created_at' => now()->subDays(8)])->save();
        $this->postJson('/api/v1/tutorial/starter/claim', ['quest_key' => 'd1_train_30'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'starter_expired');
    }
}
