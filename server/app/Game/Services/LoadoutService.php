<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\Emir;
use App\Models\EmirItem;
use App\Models\EmirLoadout;
use Illuminate\Support\Facades\DB;

/**
 * Equipment Loadouts (الأطقم الجاهزة) — 2 free slots, 3rd/4th with gold, one-tap switch (CLAUDE.md §9.8).
 */
class LoadoutService
{
    public function __construct(
        private readonly EmirService $emir,
        private readonly ResourceService $resources,
    ) {}

    /** Save the Emir's currently equipped items into loadout slot $slotIndex (1..unlocked). */
    public function save(City $city, int $slotIndex, string $name): EmirLoadout
    {
        return DB::transaction(function () use ($city, $slotIndex, $name) {
            $emir = $this->emir->ensureEmir($city);

            if ($slotIndex < 1 || $slotIndex > $emir->loadout_slots) {
                throw new GameRuleViolation('loadout_slot_locked', "Loadout slot {$slotIndex} is locked.");
            }

            $equipped = $city->emirItems()
                ->whereNotNull('equipped_slot')
                ->pluck('id', 'equipped_slot')
                ->map(fn ($id) => (int) $id)
                ->all();

            return EmirLoadout::query()->updateOrCreate(
                ['city_id' => $city->id, 'slot_index' => $slotIndex],
                ['name' => mb_substr(trim($name) ?: "طقم {$slotIndex}", 0, 32), 'slots' => $equipped],
            );
        });
    }

    /** Apply a saved loadout in one tap (does not affect running TimedActions). */
    public function apply(City $city, int $slotIndex): void
    {
        DB::transaction(function () use ($city, $slotIndex) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $emir = $this->emir->ensureEmir($city);

            $loadout = EmirLoadout::query()
                ->where('city_id', $city->id)
                ->where('slot_index', $slotIndex)
                ->first();

            if ($loadout === null) {
                throw new GameRuleViolation('loadout_empty', 'No loadout saved in this slot.');
            }

            $validSlots = GameConfig::emirSlots();

            // Unequip all currently equipped items first.
            EmirItem::query()
                ->where('city_id', $city->id)
                ->whereNotNull('equipped_slot')
                ->update(['equipped_slot' => null]);

            foreach ($loadout->slots ?? [] as $slotName => $itemId) {
                if (! isset($validSlots[$slotName])) {
                    continue;
                }
                $item = EmirItem::query()
                    ->where('city_id', $city->id)
                    ->where('id', (int) $itemId)
                    ->where('crafting_locked', false)
                    ->first();

                if ($item === null || $item->slot_type !== $validSlots[$slotName]) {
                    continue;
                }

                $minLevel = (int) GameConfig::forgeQuality($item->quality)['emir_level'];
                if ($emir->level < $minLevel) {
                    continue;
                }

                $item->equipped_slot = $slotName;
                $item->save();
            }

            $this->emir->syncCityPower($city);
            $this->resources->recalculate($city);
        });
    }

    /** Unlock the next loadout slot (3rd or 4th) with gold. */
    public function unlockSlot(City $city): Emir
    {
        $cfg = GameConfig::gemsConfig()['loadouts'];
        $maxSlots = (int) $cfg['max_slots'];
        $price = (int) $cfg['extra_slot_gold'];

        return DB::transaction(function () use ($city, $maxSlots, $price) {
            $emir = Emir::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => 100, 'stamina' => 100, 'loadout_slots' => 2],
            );

            if ($emir->loadout_slots >= $maxSlots) {
                throw new GameRuleViolation('loadouts_max', 'All loadout slots are already unlocked.');
            }

            $nextSlot = (int) $emir->loadout_slots + 1;
            if ($price > 0) {
                app(GoldService::class)->debit(
                    $city->user_id,
                    $price,
                    'unlock_loadout_slot',
                    "loadout_slot:{$city->id}:{$nextSlot}",
                    $emir,
                );
            }
            $emir->loadout_slots = $nextSlot;
            $emir->save();

            return $emir;
        });
    }
}
