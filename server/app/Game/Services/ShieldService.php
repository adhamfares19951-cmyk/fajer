<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\InventoryItem;
use App\Models\March;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * City shields (CLAUDE.md §10.6): earned as items, bought with gold at most once per cooldown,
 * and broken by any hostile act listed in `game.map.shield_broken_by`.
 */
class ShieldService
{
    /** Bag key of the shield item for a tier, e.g. `shield_8h`. */
    public static function itemKey(string $tier): string
    {
        return "shield_{$tier}";
    }

    /** Drops the shield when $act is hostile. The caller must hold the city's row lock. */
    public function breakFor(City $city, string $act): void
    {
        if (! in_array($act, GameConfig::map()['shield_broken_by'], true)) {
            return;
        }

        if ($city->hasShield() || $city->newbie_shield) {
            $city->shield_until = null;
            $city->newbie_shield = false;
            $city->save();
        }
    }

    /**
     * Raises or extends the shield. The caller must hold the city's row lock.
     * Not possible while an attack of ours is on its way, or the shield would never really break.
     */
    public function raise(City $city, int $hours, ?Carbon $now = null): void
    {
        $now ??= now();

        $hostileNonRally = array_values(array_diff(GameConfig::map()['shield_broken_by'], [March::PURPOSE_RALLY]));
        $attackingSolo = $hostileNonRally !== [] && March::query()
            ->where('city_id', $city->id)
            ->where('status', March::STATUS_MARCHING)
            ->whereIn('purpose', $hostileNonRally)
            ->exists();

        // Batch 20b Point 6: Only PvP rallies (targeting a player city) block raising a shield;
        // PvE rallies against Big Raider Camps do not block shields.
        $inPvpRally = in_array(March::PURPOSE_RALLY, GameConfig::map()['shield_broken_by'], true)
            && March::query()
                ->where('city_id', $city->id)
                ->where('purpose', March::PURPOSE_RALLY)
                ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_RALLY_WAITING])
                ->whereNotNull('target_city_id')
                ->exists();

        if ($attackingSolo || $inPvpRally) {
            throw new GameRuleViolation('shield_while_attacking', 'No shield while your army is on its way to attack.');
        }

        $base = $city->shield_until !== null && $city->shield_until->greaterThan($now)
            ? $city->shield_until->copy()
            : $now->copy();
        $city->shield_until = $base->addHours($hours);
        $city->newbie_shield = false;
        $city->save();
    }

    /** Buys and raises a shield with gold, once per `shield_purchase_cooldown_hours`. */
    public function buy(City $city, string $tier, ?Carbon $now = null): City
    {
        $now ??= now();
        $def = $this->tier($tier);

        return DB::transaction(function () use ($city, $tier, $def, $now) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $readyAt = $this->nextPurchaseAt($city);
            if ($readyAt !== null && $readyAt->greaterThan($now)) {
                throw new GameRuleViolation('shield_purchase_cooldown', 'A shield was already bought recently.');
            }

            if ((int) $def['gold'] > 0) {
                app(GoldService::class)->debit(
                    $city->user_id,
                    (int) $def['gold'],
                    "buy_shield:{$tier}",
                    "shield_buy:{$city->id}:{$tier}:{$now->getTimestamp()}",
                    $city,
                );
            }

            $city->shield_bought_at = $now;
            $this->raise($city, (int) $def['hours'], $now);

            return $city;
        });
    }

    /** Uses one shield item from the bag. */
    public function useItem(City $city, string $tier, ?Carbon $now = null): City
    {
        $def = $this->tier($tier);

        return DB::transaction(function () use ($city, $tier, $def, $now) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $item = InventoryItem::query()
                ->where('city_id', $city->id)
                ->where('item_key', self::itemKey($tier))
                ->lockForUpdate()
                ->first();

            if ($item === null || $item->quantity < 1) {
                throw new GameRuleViolation('no_shield_item', 'No shield of this kind in the bag.');
            }

            $this->raise($city, (int) $def['hours'], $now);
            $item->decrement('quantity');

            return $city;
        });
    }

    /** Adds shield items to the bag. The caller must be inside a transaction. */
    public function grant(City $city, string $itemKey, int $quantity): void
    {
        $known = array_map(self::itemKey(...), array_keys(GameConfig::map()['shields']));
        if (! in_array($itemKey, $known, true) || $quantity < 1) {
            throw new GameRuleViolation('unknown_item', "Unknown item [{$itemKey}].");
        }

        InventoryItem::query()
            ->firstOrCreate(['city_id' => $city->id, 'item_key' => $itemKey], ['quantity' => 0])
            ->increment('quantity', $quantity);
    }

    public function nextPurchaseAt(City $city): ?Carbon
    {
        return $city->shield_bought_at?->copy()->addHours((int) GameConfig::map()['shield_purchase_cooldown_hours']);
    }

    /**
     * What the shield window shows: every tier with its hours, price and how many are in the bag.
     *
     * @return array{purchase_ready_at: string|null, tiers: list<array{key: string, hours: int, gold: int, owned: int}>}
     */
    public function present(City $city, Carbon $now): array
    {
        $owned = $city->inventory->pluck('quantity', 'item_key');
        $readyAt = $this->nextPurchaseAt($city);

        return [
            'purchase_ready_at' => $readyAt !== null && $readyAt->greaterThan($now) ? $readyAt->toIso8601String() : null,
            'tiers' => collect(GameConfig::map()['shields'])->map(fn (array $def, string $key) => [
                'key' => $key,
                'hours' => (int) $def['hours'],
                'gold' => (int) $def['gold'],
                'owned' => (int) ($owned[self::itemKey($key)] ?? 0),
            ])->values()->all(),
        ];
    }

    /** @return array{hours: int, gold: int} */
    private function tier(string $tier): array
    {
        return GameConfig::map()['shields'][$tier]
            ?? throw new GameRuleViolation('unknown_shield', "Unknown shield tier [{$tier}].");
    }
}
