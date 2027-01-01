<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Services\CityPowerService;
use App\Game\Services\TroopService;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * Night 2 / stage 5: the displayed power ladder.
 *
 * Every number here comes from config/game/*.php; nothing is typed in twice.
 */
class DisplayedPowerTest extends TestCase
{
    use RefreshDatabase;

    private function city(string $email = 'power5@andalus.test'): City
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba',
            'name' => 'قرطبة',
            'timezone' => 'Asia/Riyadh',
            'map_size' => 500,
        ]);

        $this->postJson('/api/v1/auth/register', [
            'name' => 'أمير القوة',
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

    public function test_the_troop_ladder_is_the_approved_one_and_only_goes_up(): void
    {
        $ladder = GameConfig::powerConfig()['troop_tier_power'];

        $this->assertSame([0.1, 0.3, 1.0, 3.1, 9.6], array_values($ladder));

        $previous = 0.0;
        foreach ($ladder as $tier => $power) {
            $this->assertGreaterThan($previous, (float) $power, "tier {$tier}");
            $previous = (float) $power;
        }
    }

    public function test_the_hero_ladder_and_the_full_roster_total(): void
    {
        $config = GameConfig::powerConfig();
        $stars = $config['hero_star_power'];
        $full = $config['hero_full_power'];

        $this->assertSame([0.10, 0.20, 0.35, 0.60, 1.00], array_values($stars));

        $previous = 0.0;
        foreach ($stars as $star => $multiplier) {
            $this->assertGreaterThan($previous, (float) $multiplier, "star {$star}");
            $previous = (float) $multiplier;
        }

        // 26 heroes, all at level 100 and five stars.
        $total = 0;
        foreach (array_keys(GameConfig::heroRoster()) as $key) {
            $rarity = GameConfig::heroDef($key)['rarity'];
            $total += (int) round($full[$rarity] * 1.0 * $stars[5]);
        }

        $this->assertEqualsWithDelta(132_000_000, $total, 132_000_000 * 0.03);
    }

    public function test_the_forge_ladder_only_goes_up_and_eight_red_pieces_are_twelve_million(): void
    {
        $previous = 0;
        foreach (['grey', 'green', 'blue', 'purple', 'gold', 'red'] as $quality) {
            $power = (int) GameConfig::forgeQuality($quality)['power'];
            $this->assertGreaterThan($previous, $power, $quality);
            $previous = $power;
        }

        $this->assertSame(25, (int) GameConfig::forgeQuality('grey')['power']);
        $this->assertSame(12_000_000, 8 * (int) GameConfig::forgeQuality('red')['power']);
    }

    public function test_the_emir_level_curve_reaches_six_million_at_level_100(): void
    {
        $cube = (int) GameConfig::powerConfig()['emir_power_cube'];
        $this->assertSame(6, $cube);

        $atHundred = $cube * ((100 ** 3) - 1);
        $this->assertEqualsWithDelta(6_000_000, $atHundred, 6_000_000 * 0.03);

        $previous = -1;
        for ($level = 1; $level <= 100; $level++) {
            $power = $cube * (($level ** 3) - 1);
            $this->assertGreaterThan($previous, $power, "level {$level}");
            $previous = $power;
        }
    }

    public function test_every_ready_source_is_within_three_percent_of_its_share(): void
    {
        $config = GameConfig::powerConfig();
        $total = (int) $config['target_total'];
        $shares = $config['target_shares'];

        // Heroes: the whole roster at level 100 and five stars.
        $heroes = 0;
        foreach (array_keys(GameConfig::heroRoster()) as $key) {
            $rarity = GameConfig::heroDef($key)['rarity'];
            $heroes += (int) round($config['hero_full_power'][$rarity] * $config['hero_star_power'][5]);
        }
        $this->assertEqualsWithDelta($total * $shares['heroes'], $heroes, $total * $shares['heroes'] * 0.03);

        // Troops: as many tier-5 soldiers as the share pays for.
        $soldiers = (int) round($total * $shares['troops'] / $config['troop_tier_power'][5]);
        $troops = (int) floor($soldiers * $config['troop_tier_power'][5]);
        $this->assertEqualsWithDelta($total * $shares['troops'], $troops, $total * $shares['troops'] * 0.03);

        // Emir: level 100 plus eight red pieces.
        $emir = $config['emir_power_cube'] * ((100 ** 3) - 1)
            + 8 * (int) GameConfig::forgeQuality('red')['power'];
        $this->assertEqualsWithDelta($total * $shares['emir'], $emir, $total * $shares['emir'] * 0.03);
    }

    public function test_a_new_player_is_never_weaker_than_before_stage_5(): void
    {
        $city = $this->city();

        $new = app(CityPowerService::class)->totalPower($city);

        // The old numbers: no troops yet, the flat emir level, and the old hero/troop services.
        $old = 0;
        $old += app(\App\Game\Services\EmirService::class)->emirPower($city);
        $old += app(\App\Game\Services\HeroService::class)->heroPower($city);
        $old += app(\App\Game\Services\BuildingService::class)->powerOf($city);
        $old += app(\App\Game\Services\PetHuntService::class)->petPower($city);
        $old += app(\App\Game\Services\ResearchService::class)->researchPower($city);

        $this->assertGreaterThanOrEqual($old, $new);
    }

    public function test_recalc_power_rewrites_every_city(): void
    {
        $city = $this->city();
        $city->power = 1;
        $city->save();

        $this->artisan('game:recalc-power')->assertSuccessful();

        $this->assertSame(
            app(CityPowerService::class)->totalPower($city->fresh()),
            (int) $city->fresh()->power,
        );
    }

    public function test_the_troop_service_still_answers_the_old_estimate(): void
    {
        // stacksPower() is what the battle estimate reads; the displayed ladder lives beside it.
        $service = app(TroopService::class);
        $this->assertSame(160, $service->stacksPower([['tier' => 5, 'count' => 100]]));
        $this->assertSame(10, $service->stacksPower([['tier' => 1, 'count' => 100]]));
    }
}
