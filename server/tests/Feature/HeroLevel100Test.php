<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\HeroService;
use App\Models\City;
use App\Models\InventoryItem;
use App\Models\Kingdom;
use App\Models\PlayerHero;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 2 / stage 3: heroes to level 100, the hall cap table, and training books. */
class HeroLevel100Test extends TestCase
{
    use RefreshDatabase;

    private function city(string $email = 'hero100@andalus.test', int $hallLevel = 10): City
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
        $city = $user->currentCity();

        DB::table('buildings')->updateOrInsert(
            ['city_id' => $city->id, 'type' => 'hero_hall'],
            ['level' => $hallLevel, 'plot' => 0, 'created_at' => now(), 'updated_at' => now()],
        );

        return $city->fresh();
    }

    private function hero(City $city, string $key = 'tariq_ibn_ziyad', int $level = 1, int $stars = 1): PlayerHero
    {
        return PlayerHero::query()->updateOrCreate(
            ['city_id' => $city->id, 'hero_key' => $key],
            ['recruited' => true, 'level' => $level, 'stars' => $stars, 'xp' => 0, 'shards' => 0],
        );
    }

    private function giveBooks(City $city, string $key, int $quantity): void
    {
        InventoryItem::query()->updateOrCreate(
            ['city_id' => $city->id, 'item_key' => $key],
            ['quantity' => $quantity],
        );
    }

    public function test_level_100_has_exactly_the_old_level_50_stats(): void
    {
        $heroes = app(HeroService::class);
        $oldGrowth = 0.04;
        $oldMaxLevel = 50;

        foreach (array_keys(GameConfig::heroRoster()) as $key) {
            $def = GameConfig::heroDef($key);
            $rarity = GameConfig::heroRarity($def['rarity']);
            $base = (float) $rarity['base_stat'];

            foreach ([1, 2, 3, 4, 5] as $stars) {
                $now = $heroes->statsFor($key, 100, $stars);
                $starMult = (float) (GameConfig::heroesConfig()['star_mult'][$stars] ?? 1.0);
                $levelMult = 1.0 + $oldGrowth * ($oldMaxLevel - 1);

                foreach (['attack', 'defense', 'leadership'] as $stat) {
                    $expected = (int) round($base * $levelMult * $starMult * (float) $def['weights'][$stat]);
                    $this->assertSame($expected, $now[$stat], "{$key} star {$stars} {$stat}");
                }
            }
        }
    }

    public function test_the_hall_table_covers_every_level_and_never_goes_down(): void
    {
        $previous = 0;
        for ($hall = 1; $hall <= 25; $hall++) {
            $cap = GameConfig::heroLevelCapForHall($hall);
            $this->assertGreaterThan($previous, $cap, "hall {$hall}");
            $previous = $cap;
        }

        $this->assertSame(1, GameConfig::heroLevelCapForHall(0));
        $this->assertSame(50, GameConfig::heroLevelCapForHall(10));
        $this->assertSame((int) GameConfig::heroesConfig()['max_level'], GameConfig::heroLevelCapForHall(25));
    }

    public function test_books_raise_more_than_one_level_and_leave_the_rest_in_the_bag(): void
    {
        $city = $this->city();
        $hero = $this->hero($city);
        $this->giveBooks($city, 'hero_book_large', 3);

        $result = app(HeroService::class)->useBooks($city, 'tariq_ibn_ziyad', ['hero_book_large' => 2]);

        $this->assertSame(1, $result['level_before']);
        $this->assertGreaterThan(1, $result['level_after']);
        $this->assertSame(1, (int) InventoryItem::query()
            ->where('city_id', $city->id)->where('item_key', 'hero_book_large')->value('quantity'));
        $this->assertSame($result['level_after'], (int) $hero->fresh()->level);
    }

    public function test_books_stop_at_the_hall_cap_and_the_rest_stays(): void
    {
        $city = $this->city('cap@andalus.test', 1); // cap 5
        $hero = $this->hero($city, 'tariq_ibn_ziyad', 4);
        $this->giveBooks($city, 'hero_book_royal', 5);

        $result = app(HeroService::class)->useBooks($city, 'tariq_ibn_ziyad', ['hero_book_royal' => 5]);

        $this->assertSame(5, $result['level_after']);
        $this->assertLessThan(5, array_sum($result['books_used']));
        $this->assertSame(5 - array_sum($result['books_used']), (int) InventoryItem::query()
            ->where('city_id', $city->id)->where('item_key', 'hero_book_royal')->value('quantity'));
        $this->assertSame(5, (int) $hero->fresh()->level);
    }

    public function test_extra_xp_is_kept_on_the_hero(): void
    {
        $city = $this->city();
        $hero = $this->hero($city);
        $this->giveBooks($city, 'hero_book_royal', 1);

        $result = app(HeroService::class)->useBooks($city, 'tariq_ibn_ziyad', ['hero_book_royal' => 1]);

        $this->assertGreaterThan(0, $result['xp']);
        $this->assertSame($result['xp'], (int) $hero->fresh()->xp);
    }

    public function test_preview_matches_the_real_thing_and_changes_nothing(): void
    {
        $city = $this->city();
        $hero = $this->hero($city);
        $this->giveBooks($city, 'hero_book_medium', 2);

        $before = $hero->fresh()->toArray();
        $preview = app(HeroService::class)->previewBooks($city, 'tariq_ibn_ziyad', ['hero_book_medium' => 2]);
        $this->assertSame($before['level'], $hero->fresh()->level);
        $this->assertSame(2, (int) InventoryItem::query()
            ->where('city_id', $city->id)->where('item_key', 'hero_book_medium')->value('quantity'));

        $real = app(HeroService::class)->useBooks($city, 'tariq_ibn_ziyad', ['hero_book_medium' => 2]);
        $this->assertSame($preview['level_after'], $real['level_after']);
        $this->assertSame($preview['books_used'], $real['books_used']);
    }

    public function test_books_reject_bad_input(): void
    {
        $city = $this->city();
        $this->hero($city);
        $this->giveBooks($city, 'hero_book_small', 1);
        $heroes = app(HeroService::class);

        foreach ([
            fn () => $heroes->useBooks($city, 'tariq_ibn_ziyad', ['hero_book_small' => 0]),
            fn () => $heroes->useBooks($city, 'tariq_ibn_ziyad', ['hero_book_small' => -3]),
            fn () => $heroes->useBooks($city, 'tariq_ibn_ziyad', ['hero_book_large' => 1]),
            fn () => $heroes->useBooks($city, 'tariq_ibn_ziyad', ['speedup_5m' => 1]),
            fn () => $heroes->useBooks($city, 'no_such_hero', ['hero_book_small' => 1]),
        ] as $call) {
            try {
                $call();
                $this->fail('Expected a rule violation.');
            } catch (GameRuleViolation) {
                $this->assertTrue(true);
            }
        }
    }

    public function test_another_players_hero_is_out_of_reach(): void
    {
        $mine = $this->city('books-me@andalus.test');
        $theirs = $this->city('books-them@andalus.test');
        $this->hero($theirs);
        $this->giveBooks($mine, 'hero_book_small', 1);

        Sanctum::actingAs(User::where('email', 'books-me@andalus.test')->firstOrFail());

        $this->postJson('/api/v1/city/heroes/saker_falcon/books', ['items' => ['hero_book_small' => 1]])
            ->assertStatus(422);
    }

    public function test_books_are_not_sold_anywhere(): void
    {
        $this->city();

        foreach (['shop.php', 'alliance.php'] as $file) {
            $text = file_get_contents(config_path('game/'.$file));
            $this->assertStringNotContainsString('hero_book', $text, $file);
        }
    }

    public function test_a_hero_keeps_its_level_when_its_hall_is_gone_or_too_low(): void
    {
        // One city with no hero hall at all, one with a hall that is far below the hero.
        $noHall = $this->city('hero-nohall@andalus.test', 0);
        $lowHall = $this->city('hero-lowhall@andalus.test', 3);

        $heroA = $this->hero($noHall, 'tariq_ibn_ziyad', 30);
        $heroB = $this->hero($lowHall, 'tariq_ibn_ziyad', 30);
        $before = app(HeroService::class)->statsFor('tariq_ibn_ziyad', 30, 1);

        $migration = require database_path('migrations/2027_01_02_100000_rescale_hero_levels_to_100.php');
        DB::table('data_migrations')->where('key', 'night2_rescale_hero_levels_to_100')->delete();
        $migration->up();

        // ceil(1 + (30 - 1) * 99 / 49) = 60, whatever the hall says.
        foreach ([$heroA, $heroB] as $hero) {
            $after = (int) $hero->fresh()->level;
            $this->assertSame(60, $after);
            $this->assertGreaterThanOrEqual(
                $before['attack'],
                app(HeroService::class)->statsFor('tariq_ibn_ziyad', $after, 1)['attack'],
            );
        }
    }

    public function test_the_migration_is_idempotent_and_never_drops_stats(): void
    {
        // Hall 25 is the only hall that allows level 100, so the remap can land there.
        $city = $this->city(hallLevel: 25);
        $hero = $this->hero($city, 'tariq_ibn_ziyad', 50);
        $before = app(HeroService::class)->statsFor('tariq_ibn_ziyad', 50, 1);

        $migration = require database_path('migrations/2027_01_02_100000_rescale_hero_levels_to_100.php');
        DB::table('data_migrations')->where('key', 'night2_rescale_hero_levels_to_100')->delete();
        $migration->up();

        $after = (int) $hero->fresh()->level;
        $this->assertSame(100, $after);
        $this->assertGreaterThanOrEqual($before['attack'], app(HeroService::class)->statsFor('tariq_ibn_ziyad', $after, 1)['attack']);

        $migration->up();
        $this->assertSame(100, (int) $hero->fresh()->level);
    }
}
