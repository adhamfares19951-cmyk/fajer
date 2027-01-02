<?php

namespace App\Game\Services;

use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\GiftCode;
use App\Models\GiftCodeClaim;
use App\Models\User;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Night 3 / stage 6: gift codes.
 *
 * One code, one reward bundle, delivered once per player inside a transaction and a lock.
 * A wrong code and an expired one answer the same thing, so nobody can guess what exists.
 */
class GiftCodeService
{
    public function __construct(private readonly RewardService $rewards) {}

    /**
     * Create a code. Refuses a reward that is too rich or carries something codes may not give.
     *
     * @param  array<string, mixed>  $reward
     */
    public function create(
        array $reward,
        ?string $code = null,
        int $maxUses = 0,
        ?Carbon $startsAt = null,
        ?Carbon $endsAt = null,
    ): GiftCode {
        $this->assertAllowed($reward);

        $code = $code === null || trim($code) === ''
            ? $this->generateCode()
            : $this->normalize($code);

        if (GiftCode::query()->where('code', $code)->exists()) {
            throw new GameRuleViolation('code_taken', 'That code already exists.');
        }

        return GiftCode::create([
            'code' => $code,
            'reward' => $reward,
            'max_uses' => max(0, $maxUses),
            'uses' => 0,
            'starts_at' => $startsAt,
            'ends_at' => $endsAt,
            'active' => true,
        ]);
    }

    /** Codes are written in capitals and read in any case. */
    public function normalize(string $code): string
    {
        return mb_strtoupper(trim($code));
    }

    public function generateCode(): string
    {
        $config = (array) config('game.gift_codes', []);
        $length = max(6, (int) ($config['code_length'] ?? 10));
        $alphabet = (string) ($config['code_alphabet'] ?? 'ABCDEFGHJKMNPQRSTUVWXYZ23456789');
        $max = mb_strlen($alphabet) - 1;

        do {
            $code = '';
            for ($i = 0; $i < $length; $i++) {
                $code .= $alphabet[random_int(0, $max)];
            }
        } while (GiftCode::query()->where('code', $code)->exists());

        return $code;
    }

    /**
     * Redeem a code for this player.
     *
     * @return array{granted: array<string, mixed>, code: string}
     */
    public function redeem(User $user, City $city, string $rawCode): array
    {
        $code = $this->normalize($rawCode);

        if ($code === '') {
            throw new GameRuleViolation('gift_code_invalid', 'This code is not valid.');
        }

        return DB::transaction(function () use ($user, $city, $code) {
            $gift = GiftCode::query()->where('code', $code)->lockForUpdate()->first();

            // A code that does not exist, is off, or has ended says the same thing.
            if ($gift === null || ! $gift->isLive()) {
                throw new GameRuleViolation('gift_code_invalid', 'This code is not valid.');
            }

            $already = GiftCodeClaim::query()
                ->where('gift_code_id', $gift->id)
                ->where('user_id', $user->id)
                ->lockForUpdate()
                ->exists();

            if ($already) {
                throw new GameRuleViolation('gift_code_used', 'You have already used this code.');
            }

            $granted = $this->rewards->grant(
                $city,
                (array) $gift->reward,
                'gift_code',
                "gift_code:{$gift->id}:user:{$user->id}",
                $gift,
            );

            GiftCodeClaim::create([
                'gift_code_id' => $gift->id,
                'user_id' => $user->id,
                'claimed_at' => now(),
            ]);

            $gift->uses = (int) $gift->uses + 1;
            $gift->save();

            return ['granted' => $granted, 'code' => $gift->code];
        });
    }

    /** @param  array<string, mixed>  $reward */
    private function assertAllowed(array $reward): void
    {
        $config = (array) config('game.gift_codes', []);

        $gold = (int) ($reward['gold'] ?? 0);
        if ($gold > (int) ($config['max_gold_per_code'] ?? 500)) {
            throw new GameRuleViolation(
                'gift_code_gold_too_high',
                'A code may not carry more than '.(int) ($config['max_gold_per_code'] ?? 500).' gold.',
            );
        }

        $forbidden = array_map('strtolower', (array) ($config['forbidden_reward_keys'] ?? []));
        $prefixes = (array) ($config['forbidden_item_prefixes'] ?? []);

        foreach ($this->rewardKeys($reward) as $key) {
            $lower = strtolower($key);

            if (in_array($lower, $forbidden, true)) {
                throw new GameRuleViolation('gift_code_reward_forbidden', "A code may not carry [{$key}].");
            }

            foreach ($prefixes as $prefix) {
                if (str_starts_with($lower, strtolower((string) $prefix))) {
                    throw new GameRuleViolation('gift_code_reward_forbidden', "A code may not carry [{$key}].");
                }
            }
        }
    }

    /** @param  array<string, mixed>  $reward  @return array<int, string> */
    private function rewardKeys(array $reward): array
    {
        $keys = array_keys($reward);

        foreach (['items', 'resources', 'shards', 'materials'] as $nested) {
            if (is_array($reward[$nested] ?? null)) {
                $keys = array_merge($keys, array_keys($reward[$nested]));
            }
        }

        return array_map(static fn ($key) => (string) $key, $keys);
    }
}
