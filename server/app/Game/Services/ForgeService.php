<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\EmirItem;
use App\Models\Material;
use App\Models\TimedAction;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Forge (دار الصناعة): crafting equipment with timers, bonus_snapshot, dismantle,
 * and material merge (4->1) / split (1->3) (CLAUDE.md §9.4-9.5).
 */
class ForgeService
{
    public const ACTION_TYPE = 'forge_craft';

    private const QUALITY_ORDER = ['grey', 'green', 'blue', 'purple', 'gold', 'red'];

    public function __construct(
        private readonly ResourceService $resources,
        private readonly BonusResolver $bonuses,
        private readonly EmirService $emir,
    ) {}

    public function forgeLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'forge')->value('level') ?? 0);
    }

    /** @return Collection<int, TimedAction> */
    public function pendingActions(City $city): Collection
    {
        return $city->timedActions()
            ->where('type', self::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->orderBy('finishes_at')
            ->get();
    }

    public function previousQuality(string $quality): ?string
    {
        $idx = array_search($quality, self::QUALITY_ORDER, true);

        return ($idx === false || $idx === 0) ? null : self::QUALITY_ORDER[$idx - 1];
    }

    public function nextQuality(string $quality): ?string
    {
        $idx = array_search($quality, self::QUALITY_ORDER, true);
        if ($idx === false || ! isset(self::QUALITY_ORDER[$idx + 1])) {
            return null;
        }
        $next = self::QUALITY_ORDER[$idx + 1];

        return (bool) (GameConfig::forgeQuality($next)['enabled'] ?? false) ? $next : null;
    }

    /** Merge 4 materials of $quality into 1 of the next enabled quality. */
    public function mergeMaterial(City $city, string $materialKey, string $quality, int $times = 1): void
    {
        if (! in_array($materialKey, GameConfig::materialFamilies(), true)) {
            throw new GameRuleViolation('unknown_material', "Unknown material [{$materialKey}].");
        }

        $next = $this->nextQuality($quality);
        if ($next === null) {
            throw new GameRuleViolation('cannot_merge', "Material quality [{$quality}] cannot be merged higher.");
        }

        if ($times < 1) {
            throw new GameRuleViolation('invalid_count', 'Times must be at least 1.');
        }

        $ratio = (int) GameConfig::forgeConfig()['merge_ratio'];
        $needed = $ratio * $times;

        DB::transaction(function () use ($city, $materialKey, $quality, $next, $needed, $times) {
            $row = Material::query()
                ->where('city_id', $city->id)
                ->where('material_key', $materialKey)
                ->where('quality', $quality)
                ->lockForUpdate()
                ->first();

            if ($row === null || $row->quantity < $needed) {
                throw new GameRuleViolation('not_enough_materials', "Needs {$needed} {$materialKey} ({$quality}).");
            }

            $row->quantity -= $needed;
            $row->save();

            $this->emir->grantMaterial($city, $materialKey, $next, $times);
        });
    }

    /** Split 1 material of $quality into 3 of the lower quality. */
    public function splitMaterial(City $city, string $materialKey, string $quality, int $times = 1): void
    {
        if (! in_array($materialKey, GameConfig::materialFamilies(), true)) {
            throw new GameRuleViolation('unknown_material', "Unknown material [{$materialKey}].");
        }

        $prev = $this->previousQuality($quality);
        if ($prev === null) {
            throw new GameRuleViolation('cannot_split', 'Grey materials cannot be split further.');
        }

        if ($times < 1) {
            throw new GameRuleViolation('invalid_count', 'Times must be at least 1.');
        }

        $ratio = (int) GameConfig::forgeConfig()['split_ratio'];

        DB::transaction(function () use ($city, $materialKey, $quality, $prev, $ratio, $times) {
            $row = Material::query()
                ->where('city_id', $city->id)
                ->where('material_key', $materialKey)
                ->where('quality', $quality)
                ->lockForUpdate()
                ->first();

            if ($row === null || $row->quantity < $times) {
                throw new GameRuleViolation('not_enough_materials', "Needs {$times} {$materialKey} ({$quality}).");
            }

            $row->quantity -= $times;
            $row->save();

            $this->emir->grantMaterial($city, $materialKey, $prev, $ratio * $times);
        });
    }

    /** Start crafting a piece (grey from materials, higher quality from previous quality item + 4 materials). */
    public function craft(
        City $city,
        string $setKey,
        string $slotType,
        string $quality,
        ?int $baseItemId = null,
    ): TimedAction {
        if (! isset(GameConfig::forgeSets()[$setKey])) {
            throw new GameRuleViolation('unknown_set', "Unknown set [{$setKey}].");
        }

        if (! in_array($slotType, GameConfig::forgeConfig()['slot_types'], true)) {
            throw new GameRuleViolation('unknown_slot', "Unknown slot type [{$slotType}].");
        }

        if (! isset(GameConfig::forgeQualities()[$quality])) {
            throw new GameRuleViolation('unknown_quality', "Unknown quality [{$quality}].");
        }

        $qDef = GameConfig::forgeQuality($quality);
        if (! (bool) ($qDef['enabled'] ?? false)) {
            throw new GameRuleViolation('quality_disabled', "Quality [{$quality}] is not enabled yet.");
        }

        $this->finishDue($city);

        return DB::transaction(function () use ($city, $setKey, $slotType, $quality, $baseItemId, $qDef) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            if ($this->forgeLevel($city) < 1) {
                throw new GameRuleViolation('no_forge', 'Build the Forge first.');
            }

            if ($this->pendingActions($city)->count() >= (int) GameConfig::forgeConfig()['queues']) {
                throw new GameRuleViolation('forge_busy', 'The forge is already crafting a piece.');
            }

            $prevQuality = $this->previousQuality($quality);
            $baseItem = null;

            if ($prevQuality !== null) {
                if ($baseItemId === null) {
                    throw new GameRuleViolation('base_item_required', "Select a {$prevQuality} piece of this set and slot to upgrade.");
                }

                $baseItem = EmirItem::query()
                    ->where('city_id', $city->id)
                    ->where('id', $baseItemId)
                    ->lockForUpdate()
                    ->first();

                if (
                    $baseItem === null
                    || $baseItem->set_key !== $setKey
                    || $baseItem->slot_type !== $slotType
                    || $baseItem->quality !== $prevQuality
                    || $baseItem->crafting_locked
                ) {
                    throw new GameRuleViolation('invalid_base_item', "Base item must be an unlocked {$prevQuality} piece of the same set and slot.");
                }

                if ($baseItem->equipped_slot !== null) {
                    throw new GameRuleViolation('item_equipped', 'Unequip the item before upgrading it in the forge.');
                }
            }

            // Check & deduct 4 materials of target quality Q.
            $recipe = GameConfig::forgeSet($setKey)['recipe_materials'];
            foreach ($recipe as $matKey => $qty) {
                $row = Material::query()
                    ->where('city_id', $city->id)
                    ->where('material_key', $matKey)
                    ->where('quality', $quality)
                    ->lockForUpdate()
                    ->first();

                if ($row === null || $row->quantity < (int) $qty) {
                    throw new GameRuleViolation('not_enough_materials', "Not enough {$matKey} ({$quality}).");
                }
            }

            // Check & deduct stone + dinar.
            $cost = ['stone' => (int) $qDef['stone'], 'dinar' => (int) $qDef['dinar']];
            $live = $this->resources->current($city);
            foreach ($cost as $res => $amt) {
                if ($amt > 0 && ($live[$res]['amount'] ?? 0) < $amt) {
                    throw new GameRuleViolation('not_enough_resources', "Not enough {$res}.");
                }
            }

            foreach ($recipe as $matKey => $qty) {
                Material::query()
                    ->where('city_id', $city->id)
                    ->where('material_key', $matKey)
                    ->where('quality', $quality)
                    ->decrement('quantity', (int) $qty);
            }

            foreach ($cost as $res => $amt) {
                if ($amt > 0) {
                    $this->resources->change($city, $res, -$amt, 'forge_craft');
                }
            }

            if ($baseItem !== null) {
                $baseItem->crafting_locked = true;
                $baseItem->save();
            }

            // Snapshot bonuses at craft start (CLAUDE.md §3.3).
            $snapshot = $this->bonuses->snapshot($city, ['forge_speed']);
            $seconds = $this->bonuses->applySpeed(
                (int) $qDef['craft_seconds'],
                $snapshot['forge_speed'] ?? 0.0,
            );

            $now = now();

            return TimedAction::create([
                'city_id' => $city->id,
                'type' => self::ACTION_TYPE,
                'payload' => [
                    'set_key' => $setKey,
                    'slot_type' => $slotType,
                    'quality' => $quality,
                    'base_item_id' => $baseItem?->id,
                ],
                'bonus_snapshot' => $snapshot,
                'started_at' => $now,
                'finishes_at' => $now->copy()->addSeconds($seconds),
                'status' => TimedAction::STATUS_PENDING,
            ]);
        });
    }

    /** Dismantle an unequipped item, returning 50% of its materials (rounded down). */
    public function dismantle(City $city, EmirItem $item): void
    {
        abort_if((int) $item->city_id !== (int) $city->id, 404);

        DB::transaction(function () use ($city, $item) {
            $item = EmirItem::query()->lockForUpdate()->findOrFail($item->id);

            if ($item->equipped_slot !== null) {
                throw new GameRuleViolation('item_equipped', 'Unequip the item before dismantling it.');
            }

            if ($item->crafting_locked) {
                throw new GameRuleViolation('item_in_forge', 'Cannot dismantle an item currently in the forge.');
            }

            $recipe = GameConfig::forgeSet($item->set_key)['recipe_materials'];
            $returnRate = (float) GameConfig::forgeConfig()['dismantle_return'];
            $totalMaterials = array_sum($recipe);
            $returnCount = (int) floor($totalMaterials * $returnRate);

            $keys = array_keys($recipe);
            for ($i = 0; $i < $returnCount; $i++) {
                $matKey = $keys[$i % count($keys)];
                $this->emir->grantMaterial($city, $matKey, $item->quality, 1);
            }

            // Return any socketed gems safely to inventory before deleting the piece.
            app(GemService::class)->returnAllGems($city, $item);

            $item->delete();
        });
    }

    /** Finish every due forge crafting timer for this city. */
    public function finishDue(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $due = $city->timedActions()
            ->where('type', self::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '<=', $now)
            ->orderBy('finishes_at')
            ->get();

        foreach ($due as $action) {
            $done += $this->finish($action) ? 1 : 0;
        }

        if ($done > 0) {
            $city->refresh();
            $city->unsetRelation('emirItems');
        }

        return $done;
    }

    /** For game:finish-actions command. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $cityIds = TimedAction::query()
            ->where('type', self::ACTION_TYPE)
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '<=', $now)
            ->distinct()
            ->pluck('city_id');

        $done = 0;
        foreach (City::query()->whereIn('id', $cityIds)->get() as $city) {
            $done += $this->finishDue($city, $now);
        }

        return $done;
    }

    private function finish(TimedAction $action): bool
    {
        return DB::transaction(function () use ($action) {
            $action = TimedAction::query()->lockForUpdate()->find($action->id);

            if ($action === null || $action->status !== TimedAction::STATUS_PENDING) {
                return false;
            }

            $city = City::query()->lockForUpdate()->findOrFail($action->city_id);
            $setKey = (string) ($action->payload['set_key'] ?? '');
            $slotType = (string) ($action->payload['slot_type'] ?? '');
            $quality = (string) ($action->payload['quality'] ?? 'grey');
            $baseItemId = $action->payload['base_item_id'] ?? null;

            $action->status = TimedAction::STATUS_DONE;
            $action->save();

            if ($baseItemId !== null) {
                $base = EmirItem::query()->lockForUpdate()->find($baseItemId);
                if ($base !== null) {
                    $base->quality = $quality;
                    $base->crafting_locked = false;
                    $base->save();
                }
            } elseif ($setKey !== '' && $slotType !== '') {
                EmirItem::create([
                    'city_id' => $city->id,
                    'set_key' => $setKey,
                    'slot_type' => $slotType,
                    'quality' => $quality,
                    'equipped_slot' => null,
                    'crafting_locked' => false,
                ]);
            }

            $this->emir->syncCityPower($city);

            return true;
        });
    }
}
