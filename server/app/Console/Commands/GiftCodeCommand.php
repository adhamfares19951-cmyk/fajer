<?php

namespace App\Console\Commands;

use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\GiftCodeService;
use App\Models\GiftCode;
use Illuminate\Console\Command;
use Illuminate\Support\Carbon;

/**
 * Night 3 / stage 6: make, list and stop gift codes.
 *
 *   php artisan game:gift-code create --gold=300 --items=speedup_15m:3 --max-uses=500 --ends-at=2027-02-01
 *   php artisan game:gift-code list
 *   php artisan game:gift-code disable --code=ABCD2345EF
 */
class GiftCodeCommand extends Command
{
    protected $signature = 'game:gift-code
        {action : create, list or disable}
        {--code= : The code itself (a random one is generated when empty)}
        {--gold=0 : Gold in the bundle}
        {--items= : Items as key:count,key:count}
        {--resources= : Resources as wheat:1000,wood:500}
        {--max-uses=0 : How many players may claim it (0 = no limit)}
        {--starts-at= : When it opens (YYYY-MM-DD HH:MM)}
        {--ends-at= : When it closes (YYYY-MM-DD HH:MM)}';

    protected $description = 'Create, list and disable gift codes';

    public function handle(GiftCodeService $codes): int
    {
        return match ((string) $this->argument('action')) {
            'create' => $this->createCode($codes),
            'list' => $this->listCodes(),
            'disable' => $this->disableCode(),
            default => $this->fail('Unknown action. Use create, list or disable.'),
        };
    }

    private function createCode(GiftCodeService $codes): int
    {
        $reward = [];

        try {
            $gold = $this->wholeNumber('gold', $this->option('gold'));
            $maxUses = $this->wholeNumber('max-uses', $this->option('max-uses'));
            $items = $this->pairs('items', (string) ($this->option('items') ?? ''));
            $resources = $this->pairs('resources', (string) ($this->option('resources') ?? ''));
        } catch (\InvalidArgumentException $e) {
            $this->error($e->getMessage());

            return self::FAILURE;
        }

        if ($gold > 0) {
            $reward['gold'] = $gold;
        }
        if ($items !== []) {
            $reward['items'] = $items;
        }
        if ($resources !== []) {
            $reward['resources'] = $resources;
        }

        if ($reward === []) {
            $this->error('A code needs something in it: --gold, --items or --resources.');

            return self::FAILURE;
        }

        try {
            $code = $codes->create(
                $reward,
                $this->option('code') === null ? null : (string) $this->option('code'),
                $maxUses,
                $this->time($this->option('starts-at')),
                $this->time($this->option('ends-at')),
            );
        } catch (GameRuleViolation $e) {
            $this->error($e->getMessage());

            return self::FAILURE;
        }

        $this->info("Code {$code->code} created.");
        $this->line('Reward: '.json_encode($code->reward, JSON_UNESCAPED_UNICODE));
        $this->line('Max uses: '.($code->max_uses === 0 ? 'no limit' : $code->max_uses));
        if ($code->ends_at !== null) {
            $this->line('Ends: '.$code->ends_at->toDateTimeString());
        }

        return self::SUCCESS;
    }

    private function listCodes(): int
    {
        $codes = GiftCode::query()->orderByDesc('id')->limit(50)->get();

        if ($codes->isEmpty()) {
            $this->line('No gift codes yet.');

            return self::SUCCESS;
        }

        $this->table(
            ['Code', 'Reward', 'Uses', 'Max', 'Active', 'Ends'],
            $codes->map(fn (GiftCode $c) => [
                $c->code,
                json_encode($c->reward, JSON_UNESCAPED_UNICODE),
                $c->uses,
                $c->max_uses === 0 ? '∞' : $c->max_uses,
                $c->active ? 'yes' : 'no',
                $c->ends_at?->toDateTimeString() ?? '—',
            ])->all(),
        );

        return self::SUCCESS;
    }

    private function disableCode(): int
    {
        $code = $this->option('code');
        if ($code === null || trim((string) $code) === '') {
            $this->error('Name the code: --code=XXXX');

            return self::FAILURE;
        }

        $gift = GiftCode::query()->where('code', mb_strtoupper(trim((string) $code)))->first();
        if ($gift === null) {
            $this->error('No such code.');

            return self::FAILURE;
        }

        $gift->active = false;
        $gift->save();

        $this->info("Code {$gift->code} is off.");

        return self::SUCCESS;
    }

    /** Digits only: "-5", "5x" and "2.5" are typing mistakes, never a silent zero. */
    private function wholeNumber(string $option, mixed $value): int
    {
        $text = trim((string) $value);
        if (preg_match('/^\d{1,9}$/', $text) !== 1) {
            throw new \InvalidArgumentException("--{$option} must be a whole number, 0 or more. Got [{$text}].");
        }

        return (int) $text;
    }

    /**
     * Reads key:count,key:count. A pair that cannot be read stops the command, so a code is never
     * made with less in it than was typed.
     *
     * @return array<string, int>
     */
    private function pairs(string $option, string $raw): array
    {
        $out = [];
        foreach (array_filter(array_map('trim', explode(',', $raw)), static fn (string $p) => $p !== '') as $pair) {
            if (preg_match('/^([A-Za-z0-9_]+)\s*:\s*(\d{1,9})$/', $pair, $m) !== 1 || (int) $m[2] < 1) {
                throw new \InvalidArgumentException("--{$option} has a bad pair [{$pair}]. Write key:count with a count above zero.");
            }
            if (isset($out[$m[1]])) {
                throw new \InvalidArgumentException("--{$option} names [{$m[1]}] twice.");
            }
            $out[$m[1]] = (int) $m[2];
        }

        return $out;
    }

    private function time(mixed $value): ?Carbon
    {
        if ($value === null || trim((string) $value) === '') {
            return null;
        }

        return Carbon::parse((string) $value);
    }
}
