<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\Emir;
use App\Models\EmirItem;
use App\Models\Material;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Emir profile (level 1-100), 8 equipment slots, set bonuses (2/4/6), and material chests (CLAUDE.md §9).
 */
class EmirService
{
    public function __construct(private readonly ResourceService $resources) {}

    public function ensureEmir(City $city): Emir
    {
        return Emir::query()->firstOrCreate(
            ['city_id' => $city->id],
            ['level' => 1, 'xp' => 0, 'energy' => 100, 'energy_at' => now(), 'stamina' => 100, 'starter_chest_claimed' => false],
        );
    }

    /** Lazy energy calculation (+1 every 6 min up to 100). */
    public function liveEnergy(Emir $emir, ?Carbon $now = null): int
    {
        $cfg = GameConfig::map()['energy'];
        $max = (int) $cfg['max'];
        $regenSeconds = max(1, (int) $cfg['regen_seconds']);

        if ($emir->energy >= $max || $emir->energy_at === null) {
            return min($max, (int) $emir->energy);
        }

        $elapsed = max(0, (int) $emir->energy_at->diffInSeconds($now ?? now(), false));
        $gained = intdiv($elapsed, $regenSeconds);

        return min($max, (int) $emir->energy + $gained);
    }

    /** Settle lazy energy regen and deduct $amount (throws not_enough_energy if short). */
    public function spendEnergy(City $city, int $amount, ?Carbon $now = null): Emir
    {
        $now ??= now();
        $cfg = GameConfig::map()['energy'];
        $max = (int) $cfg['max'];
        $regenSeconds = max(1, (int) $cfg['regen_seconds']);

        return DB::transaction(function () use ($city, $amount, $now, $max, $regenSeconds) {
            $emir = Emir::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => $max, 'energy_at' => $now, 'stamina' => 100],
            );

            $live = $this->liveEnergy($emir, $now);
            if ($live < $amount) {
                throw new GameRuleViolation('not_enough_energy', "Needs {$amount} energy.");
            }

            // Preserve partial regen progress if we were below max, otherwise start fresh from $now.
            if ($emir->energy < $max && $emir->energy_at !== null) {
                $elapsed = max(0, (int) $emir->energy_at->diffInSeconds($now, false));
                $remainder = $elapsed % $regenSeconds;
                $emir->energy_at = $now->copy()->subSeconds($remainder);
            } else {
                $emir->energy_at = $now->copy();
            }

            $emir->energy = $live - $amount;
            $emir->save();

            return $emir;
        });
    }

    /** Refund $amount energy (capped at max), preserving partial regen progress. */
    public function refundEnergy(City $city, int $amount, ?Carbon $now = null): Emir
    {
        if ($amount <= 0) {
            return $this->ensureEmir($city);
        }

        $now ??= now();
        $cfg = GameConfig::map()['energy'];
        $max = (int) $cfg['max'];
        $regenSeconds = max(1, (int) $cfg['regen_seconds']);

        return DB::transaction(function () use ($city, $amount, $now, $max, $regenSeconds) {
            $emir = Emir::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => $max, 'energy_at' => $now, 'stamina' => 100],
            );

            $effectiveNow = ($emir->energy_at !== null && $now->lt($emir->energy_at))
                ? $emir->energy_at->copy()
                : $now->copy();

            $live = $this->liveEnergy($emir, $effectiveNow);
            $newEnergy = min($max, $live + $amount);

            if ($newEnergy < $max && $emir->energy < $max && $emir->energy_at !== null) {
                $elapsed = max(0, (int) $emir->energy_at->diffInSeconds($effectiveNow, false));
                $remainder = $elapsed % $regenSeconds;
                $emir->energy_at = $effectiveNow->copy()->subSeconds($remainder);
            } else {
                $emir->energy_at = $effectiveNow->copy();
            }

            $emir->energy = $newEnergy;
            $emir->save();

            return $emir;
        });
    }

    /** XP needed to advance from $level to $level + 1. */
    public function xpForNextLevel(int $level): int
    {
        $cfg = GameConfig::forgeConfig()['emir'];
        if ($level >= (int) $cfg['max_level']) {
            return 0;
        }

        return (int) round((int) $cfg['xp_base'] * ((float) $cfg['xp_growth'] ** max(0, $level - 1)));
    }

    /** Grant XP to the Emir, advancing levels up to max_level (100). */
    public function addXp(City $city, int $xp): Emir
    {
        if ($xp <= 0) {
            return $this->ensureEmir($city);
        }

        return DB::transaction(function () use ($city, $xp) {
            $emir = Emir::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => 100, 'stamina' => 100],
            );

            $maxLevel = (int) GameConfig::forgeConfig()['emir']['max_level'];
            $emir->xp += $xp;

            while ($emir->level < $maxLevel) {
                $needed = $this->xpForNextLevel($emir->level);
                if ($needed <= 0 || $emir->xp < $needed) {
                    break;
                }
                $emir->xp -= $needed;
                $emir->level += 1;
            }

            if ($emir->level >= $maxLevel) {
                $emir->xp = 0;
            }

            $emir->save();
            $this->syncCityPower($city);

            return $emir;
        });
    }

    /** Stats for one equipment piece (set + slot_type + quality). */
    /** @return array<string, float> */
    public function pieceStats(string $setKey, string $slotType, string $quality): array
    {
        $set = GameConfig::forgeSet($setKey);
        $q = GameConfig::forgeQuality($quality);
        $mult = (float) $q['stat_mult'];
        $base = $set['piece_stats'][$slotType] ?? [];

        $out = [];
        foreach ($base as $stat => $val) {
            $out[$stat] = round((float) $val * $mult, 4);
        }

        return $out;
    }

    /**
     * Raw (uncapped) Emir gear + set bonuses for BonusResolver::emirGearBonuses().
     * BonusResolver clamps this source to 40%.
     *
     * @return array<string, float>
     */
    public function gearBonusesFor(City $city): array
    {
        $totals = [];
        $setCounts = [];

        $equipped = $city->emirItems()
            ->whereNotNull('equipped_slot')
            ->where('crafting_locked', false)
            ->get();

        foreach ($equipped as $item) {
            foreach ($this->pieceStats($item->set_key, $item->slot_type, $item->quality) as $stat => $val) {
                $totals[$stat] = ($totals[$stat] ?? 0.0) + $val;
            }
            $setCounts[$item->set_key] = ($setCounts[$item->set_key] ?? 0) + 1;
        }

        // Apply set bonuses at 2, 4, and 6 equipped pieces of the same set.
        foreach ($setCounts as $setKey => $count) {
            $setBonuses = GameConfig::forgeSet($setKey)['set_bonuses'] ?? [];
            foreach ($setBonuses as $threshold => $bonuses) {
                if ($count >= (int) $threshold) {
                    foreach ($bonuses as $stat => $val) {
                        $totals[$stat] = ($totals[$stat] ?? 0.0) + (float) $val;
                    }
                }
            }
        }

        return $totals;
    }

    /** @return array<string, int> set_key => count of equipped pieces */
    public function equippedSetCounts(City $city): array
    {
        $counts = [];
        foreach ($city->emirItems()->whereNotNull('equipped_slot')->get() as $item) {
            $counts[$item->set_key] = ($counts[$item->set_key] ?? 0) + 1;
        }

        return $counts;
    }

    public function emirPower(City $city): int
    {
        $emir = $city->emir;
        $power = $emir ? max(0, $emir->level - 1) * (int) GameConfig::powerConfig()['emir_per_level'] : 0;

        foreach ($city->emirItems()->whereNotNull('equipped_slot')->get() as $item) {
            $power += (int) GameConfig::forgeQuality($item->quality)['power'];
        }

        return $power;
    }

    /**
     * Displayed emir power (night 2, stage 5): emir_power_cube × (level³ − 1) plus the equipped
     * gear, about 6,000,000 from the level and 12,000,000 from eight red pieces.
     * emirPower() above stays the old estimate and is never changed.
     */
    public function displayedEmirPower(City $city): int
    {
        $emir = $city->emir;
        $cube = (int) (GameConfig::powerConfig()['emir_power_cube'] ?? 6);
        $level = $emir ? max(0, (int) $emir->level) : 0;
        $power = $level > 0 ? $cube * (($level ** 3) - 1) : 0;

        foreach ($city->emirItems()->whereNotNull('equipped_slot')->get() as $item) {
            $power += (int) GameConfig::forgeQuality($item->quality)['power'];
        }

        return $power;
    }

    /** Equip an item into its matching slot (or specified accessory slot). */
    public function equip(City $city, EmirItem $item, ?string $slot = null): EmirItem
    {
        abort_if((int) $item->city_id !== (int) $city->id, 404);

        return DB::transaction(function () use ($city, $item, $slot) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $item = EmirItem::query()->lockForUpdate()->findOrFail($item->id);

            if ($item->crafting_locked) {
                throw new GameRuleViolation('item_in_forge', 'This item is currently being upgraded in the forge.');
            }

            $emir = $this->ensureEmir($city);
            $minLevel = (int) GameConfig::forgeQuality($item->quality)['emir_level'];
            if ($emir->level < $minLevel) {
                throw new GameRuleViolation('emir_level_too_low', "Requires Emir level {$minLevel}.");
            }

            $slots = GameConfig::emirSlots();
            $targetSlot = $slot ?? ($item->slot_type === 'accessory' ? $this->firstFreeAccessorySlot($city) : $item->slot_type);

            if (! isset($slots[$targetSlot]) || $slots[$targetSlot] !== $item->slot_type) {
                throw new GameRuleViolation('invalid_slot', "Item does not fit in slot [{$targetSlot}].");
            }

            // Unequip whatever currently occupies $targetSlot.
            EmirItem::query()
                ->where('city_id', $city->id)
                ->where('equipped_slot', $targetSlot)
                ->where('id', '!=', $item->id)
                ->update(['equipped_slot' => null]);

            $item->equipped_slot = $targetSlot;
            $item->save();

            // Recompute city power & live resource rates (running TimedActions keep their bonus_snapshot!).
            $this->syncCityPower($city);
            $this->resources->recalculate($city);

            return $item;
        });
    }

    /** Unequip an equipped item. */
    public function unequip(City $city, EmirItem $item): EmirItem
    {
        abort_if((int) $item->city_id !== (int) $city->id, 404);

        return DB::transaction(function () use ($city, $item) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $item = EmirItem::query()->lockForUpdate()->findOrFail($item->id);

            $item->equipped_slot = null;
            $item->save();

            $this->syncCityPower($city);
            $this->resources->recalculate($city);

            return $item;
        });
    }

    /**
     * Claim the temporary free daily materials chest (24h cooldown).
     *
     * @return array{materials: list<array<string, mixed>>, gems: list<array<string, mixed>>}
     */
    public function claimDailyChest(City $city): array
    {
        return DB::transaction(function () use ($city) {
            $emir = Emir::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => 100, 'stamina' => 100],
            );

            $now = now();
            if ($emir->daily_chest_at !== null && $emir->daily_chest_at->isFuture()) {
                throw new GameRuleViolation('daily_chest_not_ready', 'Daily materials chest is not ready yet.');
            }

            $cfg = GameConfig::forgeConfig()['daily_chest'];
            $families = GameConfig::materialFamilies();
            $drops = [];

            for ($i = 0; $i < (int) $cfg['drop_count']; $i++) {
                $mat = $families[random_int(0, count($families) - 1)];
                $qual = random_int(1, 100) <= (int) $cfg['green_chance'] ? 'green' : 'grey';
                $k = "{$mat}:{$qual}";
                $drops[$k] = ($drops[$k] ?? 0) + 1;
            }

            $result = [];
            foreach ($drops as $compound => $qty) {
                [$mat, $qual] = explode(':', $compound);
                $result[] = ['material_key' => $mat, 'quality' => $qual, 'quantity' => $qty];
            }

            // Also grant 1 random grade-1 gem daily to keep gems flowing steadily.
            $gems = [];
            $gemTypes = array_keys(GameConfig::gemsConfig()['types']);
            if ($gemTypes !== []) {
                $gemKey = $gemTypes[random_int(0, count($gemTypes) - 1)];
                $gems[] = ['gem_key' => $gemKey, 'grade' => 1, 'quantity' => 1];
            }

            $cycleKey = $emir->daily_chest_at?->getTimestamp() ?? 0;
            $granted = app(RewardService::class)->grant(
                $city,
                ['materials' => $result, 'gems' => $gems],
                'forge:daily_chest',
                "forge_daily_chest:{$city->id}:{$cycleKey}",
                $emir,
            );

            $emir->daily_chest_at = $now->copy()->addHours((int) $cfg['cooldown_hours']);
            $emir->save();

            return [
                'materials' => $granted['materials'] ?? [],
                'gems' => $granted['gems'] ?? [],
            ];
        });
    }

    /**
     * One-time starter materials chest (12 grey materials: 2 of each family) for testing before map exists.
     *
     * @return array{materials: list<array<string, mixed>>, gems: list<array<string, mixed>>}
     */
    public function claimStarterChest(City $city): array
    {
        return DB::transaction(function () use ($city) {
            $emir = Emir::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => 100, 'stamina' => 100],
            );

            if ($emir->starter_chest_claimed) {
                throw new GameRuleViolation('starter_chest_claimed', 'Starter chest already claimed.');
            }

            $perMat = (int) (GameConfig::forgeConfig()['starter_chest_per_material'] ?? 2);
            $result = [];

            foreach (GameConfig::materialFamilies() as $mat) {
                $result[] = ['material_key' => $mat, 'quality' => 'grey', 'quantity' => $perMat];
            }

            // Also grant starter grade-1 gems so the player can socket & merge right away.
            $gems = [];
            foreach (GameConfig::gemsConfig()['starter_gems'] ?? [] as $gemKey => $qty) {
                $gems[] = ['gem_key' => $gemKey, 'grade' => 1, 'quantity' => (int) $qty];
            }

            $granted = app(RewardService::class)->grant(
                $city,
                ['materials' => $result, 'gems' => $gems],
                'forge:starter_chest',
                "forge_starter_chest:{$city->id}",
                $emir,
            );

            $emir->starter_chest_claimed = true;
            $emir->save();

            return [
                'materials' => $granted['materials'] ?? [],
                'gems' => $granted['gems'] ?? [],
            ];
        });
    }

    /**
     * What the two free chests hold, so the player can look before opening.
     *
     * @return array<string, array{materials: int, gems: int}>
     */
    public function chestPreviews(): array
    {
        $forge = GameConfig::forgeConfig();
        $gems = GameConfig::gemsConfig();

        return [
            'daily' => [
                'materials' => (int) $forge['daily_chest']['drop_count'],
                'gems' => $gems['types'] === [] ? 0 : 1,
            ],
            'starter' => [
                'materials' => (int) ($forge['starter_chest_per_material'] ?? 2) * count(GameConfig::materialFamilies()),
                'gems' => (int) array_sum($gems['starter_gems'] ?? []),
            ],
        ];
    }

    public function grantMaterial(City $city, string $materialKey, string $quality, int $quantity): void
    {
        $row = Material::query()->firstOrCreate(
            ['city_id' => $city->id, 'material_key' => $materialKey, 'quality' => $quality],
            ['quantity' => 0],
        );
        $row->quantity += $quantity;
        $row->save();
    }

    public function syncCityPower(City $city): void
    {
        app(CityPowerService::class)->sync($city);
    }

    private function firstFreeAccessorySlot(City $city): string
    {
        $taken = $city->emirItems()
            ->whereIn('equipped_slot', ['accessory_1', 'accessory_2', 'accessory_3'])
            ->pluck('equipped_slot')
            ->all();

        foreach (['accessory_1', 'accessory_2', 'accessory_3'] as $slot) {
            if (! in_array($slot, $taken, true)) {
                return $slot;
            }
        }

        return 'accessory_1';
    }
}
