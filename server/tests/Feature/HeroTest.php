<?php

namespace Tests\Feature;

use App\Game\Services\BonusResolver;
use App\Game\Services\HeroService;
use App\Models\Building;
use App\Models\City;
use App\Models\HeroRecruitState;
use App\Models\Kingdom;
use App\Models\PlayerHero;
use App\Models\User;
use App\Models\UserWallet;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class HeroTest extends TestCase
{
    use RefreshDatabase;

    private function createPlayer(int $hallLevel = 1): City
    {
        Kingdom::create(['slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh']);
        $this->postJson('/api/v1/auth/register', [
            'name' => 'طارق',
            'email' => 'hero@example.com',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
        ])->assertCreated();

        $user = User::where('email', 'hero@example.com')->firstOrFail();
        Sanctum::actingAs($user);
        $city = $user->currentCity();

        if ($hallLevel > 0) {
            Building::create([
                'city_id' => $city->id,
                'type' => 'hero_hall',
                'plot' => Building::INSIDE_WALL,
                'level' => $hallLevel,
            ]);
        }

        return $city;
    }

    public function test_pull_requires_hero_hall_and_free_pull_enforces_cooldown(): void
    {
        $city = $this->createPlayer(hallLevel: 0);

        $this->postJson('/api/v1/city/heroes/pull', ['banner' => 'basic', 'free' => true])
            ->assertStatus(422)
            ->assertJsonPath('code', 'no_hero_hall');

        Building::create([
            'city_id' => $city->id,
            'type' => 'hero_hall',
            'plot' => Building::INSIDE_WALL,
            'level' => 1,
        ]);

        // First free basic pull succeeds.
        $res = $this->postJson('/api/v1/city/heroes/pull', ['banner' => 'basic', 'free' => true])
            ->assertOk();

        $this->assertNotNull($res->json('pull.hero_key'));
        $this->assertFalse($res->json('pull.is_duplicate'));

        // Immediate second free basic pull is rejected.
        $this->postJson('/api/v1/city/heroes/pull', ['banner' => 'basic', 'free' => true])
            ->assertStatus(422)
            ->assertJsonPath('code', 'free_recruit_not_ready');
    }

    public function test_advanced_pity_guarantees_legendary_on_40th_pull(): void
    {
        $city = $this->createPlayer(hallLevel: 2);
        HeroRecruitState::where('city_id', $city->id)->update(['advanced_pity' => 39]);

        // Force a low roll (normally common), pity overrides to legendary and resets pity to 0.
        $result = app(HeroService::class)->pull($city, 'advanced', true, roll: 1);

        $this->assertSame('legendary', $result['rarity']);
        $this->assertSame(0, $result['advanced_pity']);
    }

    public function test_summon_level_up_with_hall_cap_and_star_up(): void
    {
        $city = $this->createPlayer(hallLevel: 1); // night 2: hall 1 caps heroes at 5

        PlayerHero::create([
            'city_id' => $city->id,
            'hero_key' => 'abd_al_rahman_iii',
            'recruited' => false,
            'level' => 1,
            'stars' => 1,
            'shards' => 35,
        ]);

        // Summon from shards (costs 10 -> 25 left).
        $res = $this->postJson('/api/v1/city/heroes/abd_al_rahman_iii/recruit')->assertOk();
        $hero = collect($res->json('heroes.roster'))->firstWhere('key', 'abd_al_rahman_iii');
        $this->assertTrue($hero['recruited']);
        $this->assertSame(25, $hero['shards']);

        // City hero bonus (+6% construction_speed at ★1) flows through BonusResolver.
        $this->assertEqualsWithDelta(0.06, app(BonusResolver::class)->forStat($city, 'construction_speed'), 0.0001);

        // Level up from 1 -> 2 succeeds.
        $this->postJson('/api/v1/city/heroes/abd_al_rahman_iii/level-up')->assertOk();

        // Night 2 raised the hall-1 cap from 2 to 5, so take the hero to the cap
        // and check the level after it is refused.
        PlayerHero::where('city_id', $city->id)
            ->where('hero_key', 'abd_al_rahman_iii')
            ->update(['level' => 5]);
        $this->postJson('/api/v1/city/heroes/abd_al_rahman_iii/level-up')
            ->assertStatus(422)
            ->assertJsonPath('code', 'hero_level_capped');

        // Star up from ★1 -> ★2 (rare costs 20 shards -> 5 left).
        $starRes = $this->postJson('/api/v1/city/heroes/abd_al_rahman_iii/star-up')->assertOk();
        $after = collect($starRes->json('heroes.roster'))->firstWhere('key', 'abd_al_rahman_iii');
        $this->assertSame(2, $after['stars']);
        $this->assertSame(5, $after['shards']);

        // Skill 1 scaled from 6% to 7.5% at ★2.
        $this->assertEqualsWithDelta(0.075, app(BonusResolver::class)->forStat($city, 'construction_speed'), 0.0001);
    }

    public function test_hero_bonuses_are_capped_at_35_percent_by_bonus_resolver(): void
    {
        $city = $this->createPlayer(hallLevel: 25);

        $tariq = PlayerHero::create([
            'city_id' => $city->id,
            'hero_key' => 'tariq_ibn_ziyad',
            'recruited' => true,
            'level' => 50,
            'stars' => 5,
            'shards' => 0,
        ]);

        // Even at level 50 ★5, hero bonuses never exceed 35% cap.
        $resolved = app(BonusResolver::class)->all($city, ['hero_id' => $tariq->id]);
        foreach ($resolved as $stat => $value) {
            $this->assertLessThanOrEqual(0.35, $value, "Hero stat [{$stat}] exceeded 35% cap.");
        }
    }

    public function test_banner_pulls_use_summon_seals_only_and_never_deduct_gold(): void
    {
        $city = $this->createPlayer(hallLevel: 2);
        UserWallet::where('user_id', $city->user_id)->update(['gold' => 50000]);

        // City payload exposes summon_seals & seal_cost, never gold_cost or monthly_gold_pulls.
        $cityRes = $this->getJson('/api/v1/city')->assertOk();
        $this->assertSame(5, $cityRes->json('heroes.recruit.summon_seals'));
        $this->assertArrayNotHasKey('monthly_gold_pulls', $cityRes->json('heroes.recruit'));
        foreach ($cityRes->json('heroes.recruit.banners') as $b) {
            $this->assertArrayHasKey('seal_cost', $b);
            $this->assertArrayNotHasKey('gold_cost', $b);
        }

        // Advanced pull spends 5 summon_seals (gold completely untouched).
        $adv = $this->postJson('/api/v1/city/heroes/pull', ['banner' => 'advanced', 'free' => false])
            ->assertOk();
        $this->assertSame(0, $adv->json('pull.summon_seals'));
        $this->assertSame(0, $adv->json('heroes.recruit.summon_seals'));
        $this->assertSame(50000, (int) UserWallet::where('user_id', $city->user_id)->value('gold'));

        // With 0 seals and 50,000 gold, non-free pull is rejected with not_enough_summon_seals.
        $this->postJson('/api/v1/city/heroes/pull', ['banner' => 'basic', 'free' => false])
            ->assertStatus(422)
            ->assertJsonPath('code', 'not_enough_summon_seals');

        // Free pull still works independently of summon_seals.
        HeroRecruitState::where('city_id', $city->id)->update(['advanced_pity' => 39]);
        $freeRes = $this->postJson('/api/v1/city/heroes/pull', ['banner' => 'advanced', 'free' => true])
            ->assertOk();
        $this->assertSame('legendary', $freeRes->json('pull.rarity'));
        $this->assertSame(50000, (int) UserWallet::where('user_id', $city->user_id)->value('gold'));
    }

    public function test_universal_shards_convert_one_to_one_and_hero_of_month_is_exposed(): void
    {
        $this->createPlayer(hallLevel: 1);

        $cityRes = $this->getJson('/api/v1/city')->assertOk();
        $this->assertSame(10, $cityRes->json('heroes.recruit.universal_shards'));
        $this->assertSame('tariq_ibn_ziyad', $cityRes->json('heroes.recruit.hero_of_the_month'));

        // Convert 6 universal shards into Tariq shards (1:1).
        $after = $this->postJson('/api/v1/city/heroes/tariq_ibn_ziyad/convert-shards', ['count' => 6])
            ->assertOk();
        $this->assertSame(4, $after->json('heroes.recruit.universal_shards'));
        $tariq = collect($after->json('heroes.roster'))->firstWhere('key', 'tariq_ibn_ziyad');
        $this->assertSame(6, $tariq['shards']);

        // Cannot convert more than remaining (4).
        $this->postJson('/api/v1/city/heroes/tariq_ibn_ziyad/convert-shards', ['count' => 5])
            ->assertStatus(422)
            ->assertJsonPath('code', 'not_enough_universal_shards');
    }

    public function test_milestone_17_roster_structure_20_army_plus_6_city_and_power_parity(): void
    {
        $roster = \App\Game\Config\GameConfig::heroRoster();
        $this->assertCount(26, $roster, 'Milestone 17 roster must contain exactly 26 heroes (20 army + 6 city).');

        $armyByType = ['infantry' => [], 'cavalry' => [], 'archer' => [], 'siege' => []];
        $cityHeroes = [];

        foreach ($roster as $key => $def) {
            if ($def['scope'] === 'city') {
                $cityHeroes[] = $key;
                $this->assertSame('city', $def['troop_type']);
            } else {
                $this->assertSame('march', $def['scope']);
                $type = $def['troop_type'];
                $this->assertArrayHasKey($type, $armyByType);
                $armyByType[$type][$key] = $def;
            }
        }

        // Exactly 6 city heroes (including abd_al_rahman_i).
        $this->assertCount(6, $cityHeroes);
        $this->assertContains('abd_al_rahman_i', $cityHeroes);
        $this->assertSame('infantry_defense', $roster['yusuf_ibn_tashfin']['specialty']);

        // Exactly 5 army heroes per troop type: 1 legendary, 2 rare, 2 common.
        foreach ($armyByType as $type => $heroes) {
            $this->assertCount(5, $heroes, "Troop type [{$type}] must have 5 army heroes.");
            $counts = array_count_values(array_column($heroes, 'rarity'));
            $this->assertSame(1, $counts['legendary'] ?? 0, "[{$type}] must have 1 legendary.");
            $this->assertSame(2, $counts['rare'] ?? 0, "[{$type}] must have 2 rare.");
            $this->assertSame(2, $counts['common'] ?? 0, "[{$type}] must have 2 common.");
        }

        // Equal-rarity army heroes stay within ±3% power & ★5 skill parity across all 4 troop types.
        $heroService = app(HeroService::class);
        foreach (['common', 'rare', 'legendary'] as $rarity) {
            $powers = [];
            $skillTotals = [];
            foreach ($roster as $key => $def) {
                if ($def['scope'] !== 'march' || $def['rarity'] !== $rarity) {
                    continue;
                }
                $powers[$key] = $heroService->statsFor($key, 50, 5)['power'];
                $skillTotals[$key] = array_sum(array_column($heroService->skillsFor($key, 5, true), 'value'));
            }
            $avgPower = array_sum($powers) / count($powers);
            $avgSkill = array_sum($skillTotals) / count($skillTotals);
            foreach ($powers as $key => $p) {
                $this->assertLessThanOrEqual(0.03, abs($p - $avgPower) / $avgPower, "Hero [{$key}] power diverged >3%.");
            }
            foreach ($skillTotals as $key => $s) {
                $this->assertLessThanOrEqual(0.03, abs($s - $avgSkill) / $avgSkill, "Hero [{$key}] ★5 skill total diverged >3%.");
            }
        }
    }

    public function test_milestone_17_siege_hero_bonuses_and_f2p_five_star_gate(): void
    {
        $city = $this->createPlayer(hallLevel: 25);

        $mumin = PlayerHero::create([
            'city_id' => $city->id,
            'hero_key' => 'abd_al_mumin_ibn_ali',
            'recruited' => true,
            'level' => 50,
            'stars' => 5,
            'shards' => 0,
        ]);

        // Siege hero bonuses flow through BonusResolver under the 35% cap.
        $resolved = app(BonusResolver::class)->all($city, ['hero_id' => $mumin->id]);
        $this->assertEqualsWithDelta(0.23, $resolved['siege_attack'] ?? 0.0, 0.0005); // 0.18 + 0.05
        $this->assertEqualsWithDelta(0.08, $resolved['siege_defense'] ?? 0.0, 0.0005); // 0.06 + 0.02
        foreach ($resolved as $stat => $value) {
            $this->assertLessThanOrEqual(0.35, $value, "Siege hero stat [{$stat}] exceeded 35% cap.");
        }

        // Every skill of all 5 siege heroes boosts ONLY siege_* stats, and every hero stays <= 35% cap.
        $roster = \App\Game\Config\GameConfig::heroRoster();
        foreach ($roster as $key => $def) {
            if (($def['troop_type'] ?? '') === 'siege') {
                foreach ($def['skills'] as $skill) {
                    $this->assertStringStartsWith(
                        'siege_',
                        $skill['stat'],
                        "Siege hero [{$key}] skill [{$skill['key']}] must boost siege stats only, found [{$skill['stat']}]."
                    );
                }
            }
            $h = PlayerHero::updateOrCreate(
                ['city_id' => $city->id, 'hero_key' => $key],
                ['recruited' => true, 'level' => 50, 'stars' => 5, 'shards' => 0],
            );
            $all = app(BonusResolver::class)->all($city, ['hero_id' => $h->id]);
            foreach ($all as $stat => $val) {
                $this->assertLessThanOrEqual(0.35, $val, "Hero [{$key}] stat [{$stat}] exceeded 35% cap.");
            }
        }

        // City API exposes troop_type on all 26 roster items.
        $cityRes = $this->getJson('/api/v1/city')->assertOk();
        $this->assertCount(26, $cityRes->json('heroes.roster'));
        $muminPayload = collect($cityRes->json('heroes.roster'))->firstWhere('key', 'abd_al_mumin_ibn_ali');
        $this->assertSame('siege', $muminPayload['troop_type']);
        $this->assertSame('march', $muminPayload['scope']);

        // F2P time-to-★5: all rarities <= +25%, and Legendary within ±15% of pre-M17 baseline.
        $star5 = \App\Console\Commands\CheckProgression::simulateF2pTimeToFiveStars();
        foreach ($star5['rarities'] as $rarity => $row) {
            $this->assertLessThanOrEqual(25.0, $row['delta_pct'], "F2P ★5 time for [{$rarity}] increased by {$row['delta_pct']}%.");
        }
        $this->assertLessThanOrEqual(15.0, abs($star5['rarities']['legendary']['delta_pct']));
        $this->artisan('game:progression')->assertExitCode(0);
    }

    public function test_advanced_smart_pity_picks_missing_army_type_legendary_then_falls_back(): void
    {
        $city = $this->createPlayer(hallLevel: 2);

        // Give the player Legendaries for infantry, cavalry, archer, and city — leaving ONLY siege missing.
        foreach (['tariq_ibn_ziyad', 'al_mansur', 'yaqub_al_mansur_muwahhidi', 'abd_al_rahman_i'] as $key) {
            PlayerHero::create([
                'city_id' => $city->id,
                'hero_key' => $key,
                'recruited' => true,
                'level' => 1,
                'stars' => 1,
                'shards' => 0,
            ]);
        }

        HeroRecruitState::where('city_id', $city->id)->update(['advanced_pity' => 39]);
        $result = app(HeroService::class)->pull($city, 'advanced', true, roll: 1);

        $this->assertSame('legendary', $result['rarity']);
        $this->assertSame('abd_al_mumin_ibn_ali', $result['hero_key'], 'Smart pity must grant the missing army-type Legendary (siege).');
        $this->assertSame(0, $result['advanced_pity']);

        // Now player owns all 4 army-type Legendaries: next pity falls back to any Legendary.
        HeroRecruitState::where('city_id', $city->id)->update([
            'advanced_pity' => 39,
            'free_advanced_at' => null,
        ]);
        $fallback = app(HeroService::class)->pull($city, 'advanced', true, roll: 1);
        $this->assertSame('legendary', $fallback['rarity']);
        $this->assertSame(0, $fallback['advanced_pity']);
    }

    public function test_legendary_universal_shard_weekly_cap_enforced_and_resets_next_week(): void
    {
        $city = $this->createPlayer(hallLevel: 1);
        HeroRecruitState::where('city_id', $city->id)->update(['universal_shards' => 30]);

        // Converting 10 universal shards to a Legendary hits the weekly cap (10/10).
        $this->postJson('/api/v1/city/heroes/tariq_ibn_ziyad/convert-shards', ['count' => 10])
            ->assertOk()
            ->assertJsonPath('heroes.recruit.legendary_universal_weekly_used', 10);

        // 11th shard to any Legendary in the same week is blocked with legendary_weekly_cap.
        $this->postJson('/api/v1/city/heroes/al_mansur/convert-shards', ['count' => 1])
            ->assertStatus(422)
            ->assertJsonPath('code', 'legendary_weekly_cap');

        // Rare & Common remain uncapped in the same week.
        $this->postJson('/api/v1/city/heroes/siege_master/convert-shards', ['count' => 5])
            ->assertOk();

        // Next ISO week resets the Legendary weekly cap.
        Carbon::setTestNow(now()->addDays(7));
        try {
            $this->postJson('/api/v1/city/heroes/al_mansur/convert-shards', ['count' => 2])
                ->assertOk()
                ->assertJsonPath('heroes.recruit.legendary_universal_weekly_used', 2);
        } finally {
            Carbon::setTestNow();
        }
    }
}
