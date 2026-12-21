<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\EmirItem;
use App\Models\EmirItemGem;
use App\Models\Gem;
use Illuminate\Support\Facades\DB;

/**
 * Gems (الأحجار): 4 sockets per item, grades 1-5, 3->1 merge, free removal (CLAUDE.md §9.7).
 */
class GemService
{
    public function __construct(private readonly ResourceService $resources) {}

    public function grantGem(City $city, string $gemKey, int $grade, int $quantity): void
    {
        $row = Gem::query()->firstOrCreate(
            ['city_id' => $city->id, 'gem_key' => $gemKey, 'grade' => $grade],
            ['quantity' => 0],
        );
        $row->quantity += $quantity;
        $row->save();
    }

    /** Merge 3 gems of $grade into 1 gem of $grade + 1. */
    public function merge(City $city, string $gemKey, int $grade, int $times = 1): void
    {
        $cfg = GameConfig::gemsConfig();
        if (! isset($cfg['types'][$gemKey])) {
            throw new GameRuleViolation('unknown_gem', "Unknown gem [{$gemKey}].");
        }

        if (! isset($cfg['grades'][$grade]) || ! isset($cfg['grades'][$grade + 1])) {
            throw new GameRuleViolation('cannot_merge_gem', "Gem grade [{$grade}] cannot be merged higher.");
        }

        if ($times < 1) {
            throw new GameRuleViolation('invalid_count', 'Times must be at least 1.');
        }

        $needed = (int) $cfg['merge_ratio'] * $times;

        DB::transaction(function () use ($city, $gemKey, $grade, $needed, $times) {
            $row = Gem::query()
                ->where('city_id', $city->id)
                ->where('gem_key', $gemKey)
                ->where('grade', $grade)
                ->lockForUpdate()
                ->first();

            if ($row === null || $row->quantity < $needed) {
                throw new GameRuleViolation('not_enough_gems', "Needs {$needed} gems of grade {$grade}.");
            }

            $row->quantity -= $needed;
            $row->save();

            $this->grantGem($city, $gemKey, $grade + 1, $times);
        });
    }

    /** Socket a gem into an item's socket (1..4). Any previous gem in that socket returns to inventory. */
    public function socket(City $city, EmirItem $item, int $socket, string $gemKey, int $grade): EmirItemGem
    {
        abort_if((int) $item->city_id !== (int) $city->id, 404);

        $cfg = GameConfig::gemsConfig();
        $maxSockets = (int) $cfg['sockets_per_item'];

        if ($socket < 1 || $socket > $maxSockets) {
            throw new GameRuleViolation('invalid_socket', "Socket must be between 1 and {$maxSockets}.");
        }

        if (! isset($cfg['types'][$gemKey]) || ! isset($cfg['grades'][$grade])) {
            throw new GameRuleViolation('unknown_gem', 'Invalid gem or grade.');
        }

        return DB::transaction(function () use ($city, $item, $socket, $gemKey, $grade) {
            $item = EmirItem::query()->lockForUpdate()->findOrFail($item->id);
            if ($item->crafting_locked) {
                throw new GameRuleViolation('item_in_forge', 'Cannot modify gems while item is in the forge.');
            }

            $row = Gem::query()
                ->where('city_id', $city->id)
                ->where('gem_key', $gemKey)
                ->where('grade', $grade)
                ->lockForUpdate()
                ->first();

            if ($row === null || $row->quantity < 1) {
                throw new GameRuleViolation('not_enough_gems', 'You do not have this gem in stock.');
            }

            $row->quantity -= 1;
            $row->save();

            // Return any existing gem in this socket to inventory for free.
            $existing = EmirItemGem::query()
                ->where('emir_item_id', $item->id)
                ->where('socket', $socket)
                ->lockForUpdate()
                ->first();

            if ($existing !== null) {
                $this->grantGem($city, $existing->gem_key, $existing->grade, 1);
                $existing->gem_key = $gemKey;
                $existing->grade = $grade;
                $existing->save();
                $socketed = $existing;
            } else {
                $socketed = EmirItemGem::create([
                    'emir_item_id' => $item->id,
                    'socket' => $socket,
                    'gem_key' => $gemKey,
                    'grade' => $grade,
                ]);
            }

            if ($item->equipped_slot !== null) {
                $this->resources->recalculate($city);
            }

            return $socketed;
        });
    }

    /** Free gem removal: returns the gem to inventory. */
    public function unsocket(City $city, EmirItem $item, int $socket): void
    {
        abort_if((int) $item->city_id !== (int) $city->id, 404);

        DB::transaction(function () use ($city, $item, $socket) {
            $item = EmirItem::query()->lockForUpdate()->findOrFail($item->id);
            if ($item->crafting_locked) {
                throw new GameRuleViolation('item_in_forge', 'Cannot modify gems while item is in the forge.');
            }

            $existing = EmirItemGem::query()
                ->where('emir_item_id', $item->id)
                ->where('socket', $socket)
                ->lockForUpdate()
                ->first();

            if ($existing === null) {
                return;
            }

            $this->grantGem($city, $existing->gem_key, $existing->grade, 1);
            $existing->delete();

            if ($item->equipped_slot !== null) {
                $this->resources->recalculate($city);
            }
        });
    }

    /** Return all socketed gems on an item to inventory (used on dismantle). */
    public function returnAllGems(City $city, EmirItem $item): void
    {
        foreach ($item->gems()->get() as $gem) {
            $this->grantGem($city, $gem->gem_key, $gem->grade, 1);
            $gem->delete();
        }
    }

    /** @return array<string, float> raw gem bonuses for equipped items */
    public function equippedGemBonuses(City $city): array
    {
        $cfg = GameConfig::gemsConfig();
        $totals = [];

        $equippedIds = $city->emirItems()
            ->whereNotNull('equipped_slot')
            ->where('crafting_locked', false)
            ->pluck('id');

        if ($equippedIds->isEmpty()) {
            return [];
        }

        foreach (EmirItemGem::query()->whereIn('emir_item_id', $equippedIds)->get() as $gem) {
            $stat = $cfg['types'][$gem->gem_key] ?? null;
            $bonus = (float) ($cfg['grades'][$gem->grade]['bonus'] ?? 0.0);
            if ($stat !== null && $bonus > 0) {
                $totals[$stat] = ($totals[$stat] ?? 0.0) + $bonus;
            }
        }

        return $totals;
    }
}
