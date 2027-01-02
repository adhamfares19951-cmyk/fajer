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

        $gold = (int) $this->option('gold');
        if ($gold > 0) {
            $reward['gold'] = $gold;
        }

        $items = $this->pairs((string) ($this->option('items') ?? ''));
        if ($items !== []) {
            $reward['items'] = $items;
        }

        $resources = $this->pairs((string) ($this->option('resources') ?? ''));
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
                (int) $this->option('max-uses'),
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

    /** @return array<string, int> */
    private function pairs(string $raw): array
    {
        $out = [];
        foreach (array_filter(array_map('trim', explode(',', $raw))) as $pair) {
            $parts = explode(':', $pair);
            if (count($parts) !== 2) {
                continue;
            }
            $key = trim($parts[0]);
            $value = (int) trim($parts[1]);
            if ($key !== '' && $value > 0) {
                $out[$key] = $value;
            }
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
