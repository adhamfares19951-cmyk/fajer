<?php

namespace Tests\Feature;

use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\GiftCodeService;
use App\Models\GiftCode;
use App\Models\Kingdom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\RateLimiter;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Night 3 / stage 6: gift codes. */
class GiftCodeTest extends TestCase
{
    use RefreshDatabase;

    private function player(string $email = 'gift@andalus.test'): User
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

        return User::where('email', $email)->firstOrFail();
    }

    private function code(array $reward = ['gold' => 100], int $maxUses = 0, ?string $code = null): GiftCode
    {
        return app(GiftCodeService::class)->create($reward, $code, $maxUses);
    }

    public function test_a_code_pays_once_and_gold_lands_in_the_ledger(): void
    {
        $user = $this->player();
        Sanctum::actingAs($user);
        $gift = $this->code(['gold' => 250], 0, 'welcome250');

        $goldBefore = (int) ($user->fresh()->wallet->gold ?? 0);

        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'WELCOME250'])
            ->assertOk()
            ->assertJsonPath('code', 'WELCOME250')
            ->assertJsonPath('granted.gold', 250);

        $this->assertSame($goldBefore + 250, (int) $user->fresh()->wallet->gold);
        $this->assertSame(1, (int) DB::table('gold_ledger')->where('user_id', $user->id)->where('reason', 'gift_code')->count());
        $this->assertSame(1, (int) $gift->fresh()->uses);
    }

    public function test_the_same_player_cannot_use_it_twice(): void
    {
        $user = $this->player('gift-twice@andalus.test');
        Sanctum::actingAs($user);
        $this->code(['gold' => 50], 0, 'ONCEONLY');

        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'ONCEONLY'])->assertOk();
        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'ONCEONLY'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'gift_code_used');
    }

    public function test_the_last_use_goes_to_one_player_only(): void
    {
        $first = $this->player('gift-first@andalus.test');
        $second = $this->player('gift-second@andalus.test');
        $this->code(['gold' => 50], 1, 'LASTONE');

        Sanctum::actingAs($first);
        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'LASTONE'])->assertOk();

        Sanctum::actingAs($second);
        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'LASTONE'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'gift_code_invalid');
    }

    public function test_an_ended_code_and_a_wrong_code_answer_the_same(): void
    {
        $user = $this->player('gift-ended@andalus.test');
        Sanctum::actingAs($user);

        $this->code(['gold' => 50], 0, 'ENDEDCODE');
        GiftCode::query()->where('code', 'ENDEDCODE')->update(['ends_at' => now()->subDay()]);

        $ended = $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'ENDEDCODE'])->assertStatus(422);
        $wrong = $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'NOSUCHCODE'])->assertStatus(422);

        $this->assertSame($wrong->json('code'), $ended->json('code'));
        $this->assertSame($wrong->json('message'), $ended->json('message'));
    }

    public function test_a_disabled_code_is_refused(): void
    {
        $user = $this->player('gift-off@andalus.test');
        Sanctum::actingAs($user);
        $gift = $this->code(['gold' => 50], 0, 'OFFCODE');
        $gift->active = false;
        $gift->save();

        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'OFFCODE'])
            ->assertStatus(422)
            ->assertJsonPath('code', 'gift_code_invalid');
    }

    public function test_five_tries_a_minute_and_twenty_a_day(): void
    {
        $user = $this->player('gift-limits@andalus.test');
        Sanctum::actingAs($user);
        RateLimiter::clear("gift-code:minute:{$user->id}");
        RateLimiter::clear("gift-code:day:{$user->id}");

        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'WRONGTRY'])
                ->assertStatus(422);
        }

        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'WRONGTRY'])
            ->assertStatus(429)
            ->assertJsonPath('code', 'too_many_attempts');
    }

    public function test_a_reward_that_is_too_rich_is_refused_when_the_code_is_made(): void
    {
        $codes = app(GiftCodeService::class);

        try {
            $codes->create(['gold' => 501]);
            $this->fail('a code with 501 gold should be refused');
        } catch (GameRuleViolation $e) {
            $this->assertSame('gift_code_gold_too_high', $e->errorCode);
        }

        try {
            $codes->create(['items' => ['hero_book_small' => 1]]);
            $this->fail('a code with a training book should be refused');
        } catch (GameRuleViolation $e) {
            $this->assertSame('gift_code_reward_forbidden', $e->errorCode);
        }

        try {
            $codes->create(['shards' => ['legendary_shard' => 1]]);
            $this->fail('a code with a legendary shard should be refused');
        } catch (GameRuleViolation $e) {
            $this->assertSame('gift_code_reward_forbidden', $e->errorCode);
        }

        // 500 gold and a speedup are fine.
        $ok = $codes->create(['gold' => 500, 'items' => ['speedup_15m' => 2]]);
        $this->assertSame(10, mb_strlen($ok->code));
    }

    public function test_it_needs_a_signed_in_player(): void
    {
        $this->app['auth']->forgetGuards();
        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'ANY'])->assertUnauthorized();
    }

    /** @return array<string, array{array<string, mixed>, string}> */
    public static function badRewards(): array
    {
        return [
            'universal shards' => [['universal_shards' => 1], 'gift_code_reward_forbidden'],
            'summon seals' => [['summon_seals' => 1], 'gift_code_reward_forbidden'],
            'any shard key' => [['hero_shards' => ['tariq_ibn_ziyad' => 5]], 'gift_code_reward_forbidden'],
            'a shard hidden in items' => [['items' => ['universal_shard' => 1]], 'gift_code_reward_forbidden'],
            'a book in any case' => [['items' => ['HERO_BOOK_ROYAL' => 1]], 'gift_code_reward_forbidden'],
            'unknown reward key' => [['golds' => 100], 'gift_code_reward_invalid'],
            'unknown item' => [['items' => ['speedup_15mm' => 1]], 'gift_code_reward_invalid'],
            'items as a list' => [['items' => ['speedup_15m']], 'gift_code_reward_invalid'],
            'unknown resource' => [['resources' => ['wheet' => 100]], 'gift_code_reward_invalid'],
            'unknown material' => [['materials' => [['material_key' => 'nope', 'quality' => 'grey', 'quantity' => 1]]], 'gift_code_reward_invalid'],
            'unknown gem grade' => [['gems' => [['gem_key' => 'ruby_infantry', 'grade' => 9, 'quantity' => 1]]], 'gift_code_reward_invalid'],
            'zero gold' => [['gold' => 0], 'gift_code_reward_invalid'],
            'negative gold' => [['gold' => -5], 'gift_code_reward_invalid'],
            'text amount' => [['resources' => ['wheat' => '100']], 'gift_code_reward_invalid'],
            'zero items' => [['items' => ['speedup_15m' => 0]], 'gift_code_reward_invalid'],
            'nothing at all' => [[], 'gift_code_reward_invalid'],
        ];
    }

    /** @param  array<string, mixed>  $reward */
    #[\PHPUnit\Framework\Attributes\DataProvider('badRewards')]
    public function test_a_bad_reward_is_refused_when_the_code_is_made(array $reward, string $expected): void
    {
        try {
            app(GiftCodeService::class)->create($reward, 'BADCODE');
            $this->fail('this reward should be refused');
        } catch (GameRuleViolation $e) {
            $this->assertSame($expected, $e->errorCode);
        }
        $this->assertSame(0, GiftCode::query()->count());
    }

    public function test_every_allowed_kind_of_reward_still_works(): void
    {
        $code = app(GiftCodeService::class)->create([
            'gold' => 10,
            'resources' => ['wheat' => 100, 'iron' => 5],
            'items' => ['speedup_15m' => 2, 'shield_8h' => 1],
            'materials' => [['material_key' => 'fang', 'quality' => 'blue', 'quantity' => 2]],
            'gems' => [['gem_key' => 'ruby_infantry', 'grade' => 2, 'quantity' => 1]],
        ], 'ALLKINDS', 3);

        $this->assertSame(3, (int) $code->max_uses);
    }

    public function test_a_negative_limit_is_refused_and_never_means_no_limit(): void
    {
        try {
            app(GiftCodeService::class)->create(['gold' => 10], 'NEGATIVE', -1);
            $this->fail('a negative limit should be refused');
        } catch (GameRuleViolation $e) {
            $this->assertSame('gift_code_max_uses_invalid', $e->errorCode);
        }
    }

    public function test_the_command_stops_on_a_typing_mistake(): void
    {
        $bad = [
            ['--gold' => '100', '--max-uses' => '-1'],
            ['--gold' => '100', '--max-uses' => 'many'],
            ['--gold' => '1oo'],
            ['--gold' => '100', '--items' => 'speedup_15m=3'],
            ['--gold' => '100', '--items' => 'speedup_15m:0'],
            ['--gold' => '100', '--resources' => 'wheat:-10'],
            ['--gold' => '100', '--resources' => 'wheet:10'],
        ];
        foreach ($bad as $options) {
            $this->artisan('game:gift-code', ['action' => 'create'] + $options)->assertFailed();
        }
        $this->assertSame(0, GiftCode::query()->count());

        $this->artisan('game:gift-code', ['action' => 'create', '--gold' => '300', '--items' => 'speedup_15m:3, speedup_60m:1', '--max-uses' => '5'])
            ->assertSuccessful();
        $this->assertSame(['speedup_15m' => 3, 'speedup_60m' => 1], GiftCode::query()->firstOrFail()->reward['items']);
    }
}
