<?php

namespace Tests\Feature;

use App\Game\Config\GameConfig;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\City;
use App\Models\Gem;
use App\Models\InventoryItem;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\Material;
use App\Models\PlayerHero;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * Night 4 / stage 3: how many queries a read costs, and whether that number grows with the data.
 *
 * The rule: a read that lists things must load them in a fixed number of queries. If the count grows
 * with the number of items, a player with a full city waits longer than a new player for the same
 * screen. The test measures a small city, fills the city up, measures again, and refuses any growth.
 *
 * The measured table is printed to STDERR so the numbers in docs/PERF.md come from a command and not
 * from anyone's head: vendor/bin/phpunit --filter QueryBudgetTest
 */
class QueryBudgetTest extends TestCase
{
    use RefreshDatabase;

    /**
     * The reads that carry the game, with the ceiling each one may not pass.
     *
     * A ceiling is the measured count plus three, so an accidental query or two does not turn the
     * build red but a new per-row query does. Fill the numbers in from the printed table.
     */
    private const CEILINGS = [
        '/api/v1/city' => 159,            // 156 measured + 3
        '/api/v1/map/chunk' => 39,        // 36 + 3
        '/api/v1/rankings' => 6,          // 3 + 3
        '/api/v1/mail' => 9,              // 6 + 3
        '/api/v1/alliance' => 22,         // 19 + 3
        '/api/v1/alliance/war' => 25,     // 22 + 3
        '/api/v1/city/next-steps' => 46,  // 43 + 3
        '/api/v1/city/revenge' => 6,      // 3 + 3
        '/api/v1/social/friends' => 6,    // 3 + 3
        '/api/v1/social/messages' => 7,   // 4 + 3
        '/api/v1/social/settings' => 5,   // 2 + 3
        '/api/v1/mail/sections' => 14,    // 11 + 3
        '/api/v1/alliance/donations' => 12, // 9 + 3
        '/api/v1/events/week' => 6,       // 3 + 3
    ];

    private function city(string $email = 'perf@andalus.test'): City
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

    /** @return array{status: int, queries: int, bytes: int, top: array<string, int>, all: array<string, int>} */
    private function measure(string $uri): array
    {
        DB::flushQueryLog();
        DB::enableQueryLog();

        $response = $this->getJson($uri);
        $log = DB::getQueryLog();

        DB::disableQueryLog();

        // Fingerprints, so a repeated query shows up as one line with a count.
        $top = [];
        foreach ($log as $entry) {
            $sql = (string) ($entry['query'] ?? '');
            $fingerprint = substr(preg_replace('/\s+/', ' ', $sql) ?? $sql, 0, 70);
            $top[$fingerprint] = ($top[$fingerprint] ?? 0) + 1;
        }
        arsort($top);

        return [
            'status' => $response->getStatusCode(),
            'queries' => count($log),
            'bytes' => strlen((string) $response->getContent()),
            'top' => array_slice($top, 0, 8),
            'all' => $top,
        ];
    }

    /**
     * The alliance the city belongs to, created before the first measurement so the alliance block
     * costs the same on both sides. Growth is then measured against rows alone, which is what the
     * rule is about.
     */
    private function seedAlliance(City $city): Alliance
    {
        $alliance = Alliance::create([
            'kingdom_id' => (int) $city->kingdom_id,
            'name' => 'حلف القياس',
            'tag' => 'PERF',
            'join_mode' => Alliance::JOIN_OPEN,
            'leader_city_id' => $city->id,
        ]);
        AllianceMember::create([
            'alliance_id' => $alliance->id,
            'city_id' => $city->id,
            'rank' => AllianceMember::RANK_R5,
            'joined_at' => now(),
        ]);

        return $alliance;
    }

    /** Rows the endpoints list, so a per-row query has something to multiply by. */
    private function fill(City $city, Alliance $alliance): void
    {
        $catalog = array_keys(GameConfig::itemsConfig()['catalog'] ?? []);
        foreach (array_slice($catalog, 0, 20) as $i => $itemKey) {
            InventoryItem::create(['city_id' => $city->id, 'item_key' => $itemKey, 'quantity' => $i + 1]);
        }

        foreach (GameConfig::materialFamilies() as $family) {
            foreach (['grey', 'green'] as $quality) {
                Material::create([
                    'city_id' => $city->id,
                    'material_key' => $family,
                    'quality' => $quality,
                    'quantity' => 3,
                ]);
            }
        }

        foreach (array_slice(array_keys(GameConfig::gemsConfig()['types'] ?? []), 0, 6) as $gemKey) {
            Gem::create(['city_id' => $city->id, 'gem_key' => $gemKey, 'grade' => 1, 'quantity' => 2]);
        }

        foreach (['infantry', 'archer', 'cavalry', 'siege'] as $type) {
            for ($tier = 1; $tier <= 5; $tier++) {
                Troop::create([
                    'city_id' => $city->id,
                    'type' => $type,
                    'tier' => $tier,
                    'count' => 10 * $tier,
                    'wounded' => 0,
                ]);
            }
        }

        foreach (array_slice(array_keys(GameConfig::heroRoster()), 0, 5) as $heroKey) {
            PlayerHero::create([
                'city_id' => $city->id,
                'hero_key' => $heroKey,
                'recruited' => true,
                'level' => 1,
                'stars' => 1,
                'xp' => 0,
                'shards' => 0,
            ]);
        }

        for ($i = 1; $i <= 20; $i++) {
            Mail::create([
                'city_id' => $city->id,
                'category' => Mail::CATEGORY_SYSTEM,
                'title' => 'رسالة '.$i,
                'body' => 'نص الرسالة '.$i,
                'attachments' => ['resources' => ['wheat' => 10]],
                'expires_at' => now()->addDays(7),
            ]);
        }

        // Other players, so the ranking and the alliance lists have rows to walk.
        $kingdomId = (int) $city->kingdom_id;

        for ($i = 1; $i <= 10; $i++) {
            $user = User::create([
                'name' => 'لاعب '.$i,
                'email' => "perf-{$i}@andalus.test",
                'password' => 'password123',
            ]);
            $other = City::create([
                'user_id' => $user->id,
                'kingdom_id' => $kingdomId,
                'name' => 'مدينة '.$i,
                'x' => 300 + $i,
                'y' => 300 + $i,
                'palace_level' => 5,
                'power' => 1000 * $i,
            ]);

            if ($i <= 5) {
                AllianceMember::create([
                    'alliance_id' => $alliance->id,
                    'city_id' => $other->id,
                    'rank' => AllianceMember::RANK_R1,
                    'joined_at' => now(),
                ]);
            }
        }
    }

    public function test_the_reads_do_not_query_per_row(): void
    {
        $city = $this->city();
        $alliance = $this->seedAlliance($city);

        // One warm-up call per route: the first read of a fresh city also stamps activity and
        // settles the odd timer, and that one-off write must not be counted as growth.
        foreach (array_keys(self::CEILINGS) as $uri) {
            $this->measure($uri);
        }

        $before = [];
        foreach (array_keys(self::CEILINGS) as $uri) {
            $before[$uri] = $this->measure($uri);
        }

        $this->fill($city, $alliance);

        $after = [];
        $report = [];
        foreach (array_keys(self::CEILINGS) as $uri) {
            $after[$uri] = $this->measure($uri);
            $report[$uri] = [
                'small' => $before[$uri]['queries'],
                'full' => $after[$uri]['queries'],
                'bytes' => $after[$uri]['bytes'],
                'status' => $after[$uri]['status'],
            ];
            if ($after[$uri]['queries'] > $before[$uri]['queries']) {
                // Which shapes got more frequent when the city filled up: the growth, named.
                $growth = [];
                foreach ($after[$uri]['all'] as $shape => $count) {
                    $was = $before[$uri]['all'][$shape] ?? 0;
                    if ($count > $was) {
                        $growth[$shape] = "{$was}->{$count}";
                    }
                }
                $report[$uri]['growth'] = $growth;
            }
        }

        fwrite(STDERR, "\nPERF-REPORT ".json_encode($report, JSON_UNESCAPED_UNICODE)."\n");

        // One write is allowed to appear once: the alliance screen stamps the member's activity, and
        // the first read after a new member joins writes it once. It is not a per-member cost, and a
        // per-member cost would show up as +5 for the five members this test adds.
        $once = ['/api/v1/alliance' => 1];

        foreach (self::CEILINGS as $uri => $ceiling) {
            $this->assertLessThanOrEqual(
                $before[$uri]['queries'] + ($once[$uri] ?? 0),
                $after[$uri]['queries'],
                "{$uri} asks the database more times when the city holds more rows: "
                ."{$before[$uri]['queries']} queries on a small city, {$after[$uri]['queries']} on a full one",
            );

            $this->assertLessThanOrEqual(
                $ceiling,
                $after[$uri]['queries'],
                "{$uri} now costs {$after[$uri]['queries']} queries, over its ceiling of {$ceiling}. "
                .'If the extra queries are wanted, raise the ceiling in the same commit and say why.',
            );
        }
    }
}
