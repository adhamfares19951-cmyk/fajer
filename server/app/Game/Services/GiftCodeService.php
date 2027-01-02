<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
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
        $this->assertKnown($reward);

        if ($maxUses < 0) {
            throw new GameRuleViolation('gift_code_max_uses_invalid', 'Max uses must be 0 (no limit) or more.');
        }

        $code = $code === null || trim($code) === ''
            ? $this->generateCode()
            : $this->normalize($code);

        if (GiftCode::query()->where('code', $code)->exists()) {
            throw new GameRuleViolation('code_taken', 'That code already exists.');
        }

        return GiftCode::create([
            'code' => $code,
            'reward' => $reward,
            'max_uses' => $maxUses,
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
        $words = (array) ($config['forbidden_key_words'] ?? []);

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

            foreach ($words as $word) {
                if (str_contains($lower, strtolower((string) $word))) {
                    throw new GameRuleViolation('gift_code_reward_forbidden', "A code may not carry [{$key}].");
                }
            }
        }
    }

    /**
     * Every key must be one RewardService knows and every amount a whole number above zero. A typo
     * is caught here, not by the player who redeems a code that gives nothing.
     *
     * @param  array<string, mixed>  $reward
     */
    private function assertKnown(array $reward): void
    {
        if ($reward === []) {
            throw $this->invalidReward('A code needs something in it.');
        }

        foreach ($reward as $key => $value) {
            match ($key) {
                'gold' => $this->assertAmount('gold', $value),
                'resources' => $this->assertMap('resources', $value, GameConfig::resourceTypes()),
                'items' => $this->assertMap('items', $value, array_keys((array) config('game.items.catalog', []))),
                'materials' => $this->assertDrops($value, 'material_key', GameConfig::materialFamilies(), 'quality', array_keys((array) config('game.forge.qualities', []))),
                'gems' => $this->assertDrops($value, 'gem_key', array_keys(GameConfig::gemsConfig()['types']), 'grade', array_keys(GameConfig::gemsConfig()['grades'])),
                default => throw $this->invalidReward("Unknown reward key [{$key}]."),
            };
        }
    }

    private function assertAmount(string $name, mixed $value): void
    {
        if (! is_int($value) || $value < 1) {
            throw $this->invalidReward("The amount of [{$name}] must be a whole number above zero.");
        }
    }

    /** @param  array<int, string>  $known */
    private function assertMap(string $name, mixed $value, array $known): void
    {
        if (! is_array($value) || $value === []) {
            throw $this->invalidReward("[{$name}] must list keys with amounts.");
        }

        foreach ($value as $key => $amount) {
            if (! in_array($key, $known, true)) {
                throw $this->invalidReward("Unknown key [{$key}] in [{$name}].");
            }
            $this->assertAmount((string) $key, $amount);
        }
    }

    /**
     * Materials and gems: a number of random drops, or a list of exact ones.
     *
     * @param  array<int, string>  $knownKeys
     * @param  array<int, int|string>  $knownGrades
     */
    private function assertDrops(mixed $value, string $keyField, array $knownKeys, string $gradeField, array $knownGrades): void
    {
        if (! is_array($value)) {
            $this->assertAmount($keyField, $value);

            return;
        }

        if ($value === []) {
            throw $this->invalidReward("The list of [{$keyField}] is empty.");
        }

        foreach ($value as $drop) {
            if (! is_array($drop)
                || ! in_array($drop[$keyField] ?? null, $knownKeys, true)
                || (array_key_exists($gradeField, $drop) && ! in_array($drop[$gradeField], $knownGrades, true))
            ) {
                throw $this->invalidReward("Unknown [{$keyField}] or [{$gradeField}] in the list.");
            }
            $this->assertAmount((string) $drop[$keyField], $drop['quantity'] ?? 1);
        }
    }

    private function invalidReward(string $message): GameRuleViolation
    {
        return new GameRuleViolation('gift_code_reward_invalid', $message);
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
