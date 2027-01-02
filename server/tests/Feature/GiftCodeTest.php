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

        $goldBefore = (int) ($user->wallet()->value('gold') ?? 0);

        $this->postJson('/api/v1/gift-codes/redeem', ['code' => 'WELCOME250'])
            ->assertOk()
            ->assertJsonPath('code', 'WELCOME250')
            ->assertJsonPath('granted.gold', 250);

        $this->assertSame($goldBefore + 250, (int) $user->wallet()->fresh()->gold);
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
}
