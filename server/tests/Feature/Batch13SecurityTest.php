<?php

namespace Tests\Feature;

use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\AntiCheatService;
use App\Game\Services\EventService;
use App\Game\Services\MailService;
use App\Game\Services\PetHuntService;
use App\Game\Services\ShieldService;
use App\Models\AntiCheatAuditLog;
use App\Models\Building;
use App\Models\City;
use App\Models\InventoryItem;
use App\Models\Kingdom;
use App\Models\Mail;
use App\Models\MapTile;
use App\Models\Troop;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Batch 13: shields, hunt plausibility, device_id, mail lock order and the billing switch. */
class Batch13SecurityTest extends TestCase
{
    use RefreshDatabase;

    /** @return array{0: User, 1: City} */
    private function player(string $email = 'emir@andalus.test', int $gold = 5000): array
    {
        Kingdom::first() ?? Kingdom::create([
            'slug' => 'cordoba', 'name' => 'قرطبة', 'timezone' => 'Asia/Riyadh', 'map_size' => 500,
        ]);
        $this->register($email)->assertCreated();

        $user = User::where('email', $email)->firstOrFail();
        $user->wallet()->update(['gold' => $gold]);
        $city = $user->currentCity();
        $city->update(['shield_until' => null, 'newbie_shield' => false]);
        Troop::updateOrCreate(
            ['city_id' => $city->id, 'type' => 'infantry', 'tier' => 1],
            ['count' => 200, 'wounded' => 0],
        );
        Sanctum::actingAs($user);

        return [$user, $city->fresh()];
    }

    private function register(string $email, ?string $deviceId = null)
    {
        return $this->postJson('/api/v1/auth/register', array_filter([
            'name' => explode('@', $email)[0],
            'email' => $email,
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'device_name' => 'phpunit',
            'device_id' => $deviceId,
        ]));
    }

    private function gold(User $user): int
    {
        return (int) $user->wallet()->value('gold');
    }

    // ---------------------------------------------------------------- shields

    public function test_gold_shield_can_be_bought_once_per_cooldown(): void
    {
        $this->freezeSecond();
        [$user, $city] = $this->player();

        $this->postJson('/api/v1/city/shield', ['tier' => '8h'])->assertOk()
            ->assertJsonPath('shield.purchase_ready_at', now()->addHours(24)->startOfSecond()->toIso8601String());
        $this->assertSame(5000 - 150, $this->gold($user));

        $this->postJson('/api/v1/city/shield', ['tier' => '24h'])
            ->assertStatus(422)->assertJsonPath('code', 'shield_purchase_cooldown');
        $this->assertSame(5000 - 150, $this->gold($user));

        $this->travel(config('game.map.shield_purchase_cooldown_hours') * 60 + 1)->minutes();
        $this->postJson('/api/v1/city/shield', ['tier' => '24h'])->assertOk();
        $this->assertTrue($city->fresh()->shield_until->greaterThan(now()->addHours(23)));
    }

    public function test_shield_items_come_from_daily_chest_and_ignore_the_gold_cooldown(): void
    {
        [$user, $city] = $this->player();

        $this->postJson('/api/v1/city/shield', ['tier' => '8h', 'source' => 'item'])
            ->assertStatus(422)->assertJsonPath('code', 'no_shield_item');

        $events = app(EventService::class);
        foreach (array_keys(config('game.events.daily_quests')) as $key) {
            $events->recordProgress($city, $key, 1);
        }
        $this->postJson('/api/v1/events/daily/chest', ['threshold' => 100])->assertOk();
        $this->assertSame(1, (int) InventoryItem::where('city_id', $city->id)->value('quantity'));

        $goldBefore = $this->gold($user);
        $this->postJson('/api/v1/city/shield', ['tier' => '24h'])->assertOk(); // gold cooldown starts
        $before = $city->fresh()->shield_until;
        $res = $this->postJson('/api/v1/city/shield', ['tier' => '8h', 'source' => 'item'])->assertOk();

        $this->assertEquals($before->addHours(8)->timestamp, $city->fresh()->shield_until->timestamp);
        $this->assertSame($goldBefore - 350, $this->gold($user));
        $this->assertSame(0, collect($res->json('shield.tiers'))->firstWhere('key', '8h')['owned']);
    }

    public function test_attack_breaks_the_shield_and_no_new_one_while_the_army_is_on_its_way(): void
    {
        [, $target] = $this->player('target@andalus.test');
        [, $city] = $this->player('attacker@andalus.test');
        DB::transaction(fn () => app(ShieldService::class)->grant($city, 'shield_8h', 2));

        $this->postJson('/api/v1/city/shield', ['tier' => '8h', 'source' => 'item'])->assertOk();
        $this->postJson('/api/v1/map/march', [
            'to_x' => $target->x, 'to_y' => $target->y, 'purpose' => 'attack_city',
            'troops' => [['type' => 'infantry', 'tier' => 1, 'count' => 50]],
        ])->assertOk();
        $this->assertFalse($city->fresh()->hasShield());

        foreach (['item', 'gold'] as $source) {
            $this->postJson('/api/v1/city/shield', ['tier' => '8h', 'source' => $source])
                ->assertStatus(422)->assertJsonPath('code', 'shield_while_attacking');
        }
        // Nothing was spent by the refusals.
        $this->assertSame(1, (int) InventoryItem::where('city_id', $city->id)->value('quantity'));
        $this->assertNull($city->fresh()->shield_bought_at);
    }

    public function test_scout_and_rally_break_the_shield_but_gathering_does_not(): void
    {
        [, $target] = $this->player('target@andalus.test');
        [, $city] = $this->player('scout@andalus.test');
        $shields = app(ShieldService::class);

        $shields->raise($city, 8);
        $this->getJson('/api/v1/map/chunk?center_x='.$target->x.'&center_y='.$target->y)->assertOk();
        $tile = MapTile::where('owner_city_id', $target->id)->firstOrFail();
        $this->postJson('/api/v1/map/scout', ['tile_id' => $tile->id])->assertOk();
        $this->assertFalse($city->fresh()->hasShield());

        $city->refresh();
        $shields->raise($city, 8);
        $shields->breakFor($city, 'gather');
        $this->assertTrue($city->fresh()->hasShield());
        $shields->breakFor($city, 'rally');
        $this->assertFalse($city->fresh()->hasShield());
    }

    // ------------------------------------------------------------------- hunt

    /** Starts a hunt and answers it with one tap per animal, $offset ms after it appears. */
    private function hunt(callable $offset): array
    {
        $start = $this->postJson('/api/v1/pets/hunt/start')->assertOk();
        $shots = array_map(fn (array $t) => [
            'target_index' => $t['index'],
            'tap_ms' => $t['appear_ms'] + $offset($t),
        ], $start->json('targets'));

        return $this->postJson('/api/v1/pets/hunt/finish', ['run_id' => $start->json('run_id'), 'shots' => $shots])
            ->assertOk()->json('hunt_result');
    }

    public function test_impossible_hunt_taps_are_logged_and_get_the_smallest_reward(): void
    {
        [$user, $city] = $this->player();
        Building::create(['city_id' => $city->id, 'type' => 'mews', 'plot' => 0, 'level' => 1]);

        $robot = $this->hunt(fn (array $t) => intdiv($t['duration_ms'], 2)); // every tap dead centre
        $fast = $this->hunt(fn () => 40);                                    // no human reacts in 40 ms

        foreach ([$robot, $fast] as $result) {
            $this->assertSame(1, $result['points']);
            $this->assertSame(1, $result['rewards']['pet_food']);
            $this->assertSame(1, $result['rewards']['hunt_tokens']);
        }

        $logs = AntiCheatAuditLog::where('event_type', 'hunt_implausible_taps')->orderBy('id')->get();
        $this->assertCount(2, $logs);
        $this->assertSame($user->id, $logs[0]->user_id);
        $this->assertArrayHasKey('perfect_taps', $logs[0]->details);
        $this->assertArrayHasKey('taps_faster_than_reaction', $logs[1]->details);
    }

    public function test_a_skilled_human_hunter_is_not_flagged(): void
    {
        [, $city] = $this->player();
        Building::create(['city_id' => $city->id, 'type' => 'mews', 'plot' => 0, 'level' => 1]);

        // Every tap a bullseye, but spread 60–160 ms around the centre like a real hand.
        $i = 0;
        $result = $this->hunt(function (array $t) use (&$i) {
            return intdiv($t['duration_ms'], 2) + [60, -90, 120, -160, 75][$i++ % 5];
        });

        $this->assertSame(10, $result['bullseyes']);
        $this->assertGreaterThan(10, $result['points']);
        $this->assertSame(0, AntiCheatAuditLog::where('event_type', 'hunt_implausible_taps')->count());
    }

    public function test_plausibility_ignores_misses_and_few_hits(): void
    {
        $this->player();
        $targets = [];
        for ($i = 0; $i < 10; $i++) {
            $targets[] = ['index' => $i, 'appear_ms' => $i * 1000, 'duration_ms' => 2000];
        }
        $service = app(PetHuntService::class);

        $lucky = array_map(fn (int $i) => ['target_index' => $i, 'tap_ms' => $i * 1000 + 1000], range(0, 4));
        $misses = array_map(fn (int $i) => ['target_index' => $i, 'tap_ms' => 0], range(5, 9));
        $this->assertSame([], $service->suspicionOf([...$lucky, ...$misses], $targets));
    }

    // -------------------------------------------------------------- device_id

    public function test_device_id_is_required_only_when_the_config_says_so(): void
    {
        $this->player();
        config()->set('game.anti_cheat.device_id_required', true);

        $this->register('nodevice@andalus.test')->assertStatus(422)->assertJsonValidationErrors('device_id');
        $this->postJson('/api/v1/auth/login', ['email' => 'emir@andalus.test', 'password' => 'password123', 'device_name' => 'phpunit'])
            ->assertStatus(422)->assertJsonValidationErrors('device_id');

        $this->register('withdevice@andalus.test', 'phone-1')->assertCreated();
        $this->postJson('/api/v1/auth/login', [
            'email' => 'emir@andalus.test', 'password' => 'password123', 'device_name' => 'phpunit', 'device_id' => 'phone-1',
        ])->assertOk();
    }

    public function test_device_limit_is_counted_inside_the_locked_transaction(): void
    {
        $this->player();
        $max = (int) config('game.anti_cheat.max_accounts_per_device');
        for ($i = 1; $i <= $max; $i++) {
            $this->register("player{$i}@andalus.test", 'shared-phone')->assertCreated();
        }

        DB::enableQueryLog();
        $created = false;
        try {
            app(AntiCheatService::class)->registerOnDevice('shared-phone', function () use (&$created) {
                $created = true;
            });
            $this->fail('The limit must refuse the account.');
        } catch (GameRuleViolation $e) {
            $this->assertSame('device_account_limit', $e->errorCode);
        }
        $this->assertFalse($created);

        $queries = array_column(DB::getQueryLog(), 'query');
        $guard = $this->firstQuery($queries, 'from "device_guards"');
        $count = $this->firstQuery($queries, 'count(*)');
        $this->assertLessThan($count, $guard, 'The guard row is locked before the accounts are counted.');

        // The refusal is logged even though its transaction was rolled back.
        $this->assertSame(1, AntiCheatAuditLog::where('event_type', 'device_registration_limit')->count());
    }

    // ------------------------------------------------------------------- mail

    public function test_claim_and_claim_all_lock_the_city_before_the_mail(): void
    {
        [, $city] = $this->player();
        $mail = Mail::where('city_id', $city->id)->firstOrFail();
        $service = app(MailService::class);

        foreach ([fn () => $service->claim($city, $mail), fn () => $service->claimAll($city)] as $claim) {
            DB::flushQueryLog();
            DB::enableQueryLog();
            $claim();
            $queries = array_column(DB::getQueryLog(), 'query');
            $this->assertLessThan(
                $this->firstQuery($queries, 'from "mails"'),
                $this->firstQuery($queries, 'from "cities"'),
            );
        }
    }

    // ---------------------------------------------------------------- billing

    public function test_billing_is_off_by_default_and_shows_no_products(): void
    {
        [$user] = $this->player();
        $gold = $this->gold($user);

        $this->getJson('/api/v1/shop')->assertOk()
            ->assertJsonPath('billing_enabled', false)
            ->assertJsonPath('products', []);
        $sku = array_key_first(config('game.shop.products'));
        $this->postJson('/api/v1/shop/verify', ['product_id' => $sku, 'purchase_token' => 'fake_x1'])
            ->assertStatus(422)->assertJsonPath('code', 'billing_disabled');
        $this->assertSame($gold, $this->gold($user));

        config()->set('game.shop.billing_enabled', true);
        $this->assertNotEmpty($this->getJson('/api/v1/shop')->assertOk()->json('products'));
    }

    /** @param  list<string>  $queries */
    private function firstQuery(array $queries, string $needle): int
    {
        foreach ($queries as $i => $query) {
            if (str_contains(str_replace('`', '"', $query), $needle)) {
                return $i;
            }
        }
        $this->fail("No query contains [{$needle}].");
    }
}
