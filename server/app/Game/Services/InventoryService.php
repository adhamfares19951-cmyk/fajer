<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\InventoryItem;
use App\Models\TimedAction;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Consumable item bag (حقيبة الأغراض) — Batch 18.
 *
 * Works over the existing `inventory` table (city_id, item_key, quantity) and
 * delegates shield activation and timer completion to the core services.
 */
class InventoryService
{
    public function __construct(
        private readonly ResourceService $resources,
        private readonly ShieldService $shields,
        private readonly BuildingService $buildings,
    ) {}

    /**
     * List owned bag items (quantity > 0) enriched with catalog metadata.
     *
     * @return list<array<string, mixed>>
     */
    public function list(City $city): array
    {
        $catalog = GameConfig::itemsConfig()['catalog'] ?? [];
        $shieldDefs = GameConfig::map()['shields'] ?? [];

        $rows = InventoryItem::query()
            ->where('city_id', $city->id)
            ->where('quantity', '>', 0)
            ->get();

        $out = [];
        foreach ($rows as $row) {
            $def = $catalog[$row->item_key] ?? null;
            if ($def === null) {
                continue;
            }

            $entry = [
                'item_key' => $row->item_key,
                'category' => (string) $def['category'],
                'name' => $def['name'],
                'quantity' => (int) $row->quantity,
            ];

            if ($def['category'] === 'speedup') {
                $entry['minutes'] = (int) $def['minutes'];
            } elseif ($def['category'] === 'resource_chest') {
                $entry['resources'] = $def['resources'];
            } elseif ($def['category'] === 'shield') {
                $tier = (string) $def['shield_tier'];
                $entry['shield_tier'] = $tier;
                $entry['hours'] = (int) ($shieldDefs[$tier]['hours'] ?? 8);
            }

            $out[] = $entry;
        }

        return $this->sortBySize($out);
    }

    /**
     * Same kind together, smallest first (50k, 500k, 5M), so no sort falls back on the
     * key's letters.
     *
     * @param  list<array<string, mixed>>  $items
     * @return list<array<string, mixed>>
     */
    private function sortBySize(array $items): array
    {
        $resources = GameConfig::resourceTypes();

        $rank = function (array $item) use ($resources): array {
            $chest = $item['resources'] ?? [];

            return [
                $item['category'],
                // One-resource chests in the order of the city's bar, mixed ones after them.
                count($chest) === 1 ? (int) array_search(array_key_first($chest), $resources, true) : count($resources),
                (int) ($item['minutes'] ?? $item['hours'] ?? array_sum($chest)),
                $item['item_key'],
            ];
        };

        usort($items, fn (array $a, array $b) => $rank($a) <=> $rank($b));

        return $items;
    }

    /**
     * Consume one item from $city's bag and apply its server-authoritative effect.
     *
     * @param  array<string, mixed>|null  $target
     * @return array<string, mixed>
     */
    public function use(City $city, string $itemKey, ?array $target = null, ?Carbon $now = null): array
    {
        $catalog = GameConfig::itemsConfig()['catalog'] ?? [];
        $def = $catalog[$itemKey] ?? null;
        if ($def === null) {
            throw new GameRuleViolation('unknown_item', "Unknown item [{$itemKey}].");
        }

        $category = (string) $def['category'];
        $now ??= now();

        // Shields delegate directly to ShieldService (preserves lock order, atomic decrement, and no-shield-while-attacking rule).
        if ($category === 'shield') {
            $tier = (string) $def['shield_tier'];
            $this->shields->useItem($city, $tier, $now);
            $hours = (int) (GameConfig::map()['shields'][$tier]['hours'] ?? 0);

            return [
                'item_key' => $itemKey,
                'category' => 'shield',
                'hours' => $hours,
            ];
        }

        $finishedDue = false;

        $result = DB::transaction(function () use ($city, $itemKey, $def, $category, $target, $now, &$finishedDue) {
            // A speedup writes the timer and the city, and BuildingService locks the timer first.
            // Take the same order here, or a speedup and a cancel of the same timer can deadlock.
            $action = null;
            if ($category === 'speedup') {
                $actionId = (int) ($target['action_id'] ?? $target['id'] ?? 0);
                if ($actionId <= 0) {
                    throw new GameRuleViolation('invalid_target', 'Select a running timer to speed up.');
                }

                $action = TimedAction::query()->lockForUpdate()->find($actionId);
            }

            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $item = InventoryItem::query()
                ->where('city_id', $city->id)
                ->where('item_key', $itemKey)
                ->lockForUpdate()
                ->first();

            if ($item === null || $item->quantity < 1) {
                throw new GameRuleViolation('not_enough_items', 'Not enough of this item in your bag.');
            }

            if ($category === 'speedup') {
                if ($action === null || (int) $action->city_id !== (int) $city->id || $action->status !== TimedAction::STATUS_PENDING) {
                    throw new GameRuleViolation('invalid_target', 'Target timer is not running for this city.');
                }

                if (! empty($target['type']) && $action->type !== (string) $target['type']) {
                    throw new GameRuleViolation('invalid_target', 'Target timer type does not match.');
                }

                $minutes = max(1, (int) $def['minutes']);
                $reduced = $action->finishes_at->copy()->subMinutes($minutes);
                if ($reduced->lessThan($now)) {
                    $reduced = $now->copy();
                }
                $action->finishes_at = $reduced;
                $action->save();

                $finishedDue = ! $action->finishes_at->greaterThan($now);
                $item->decrement('quantity');

                return [
                    'item_key' => $itemKey,
                    'category' => 'speedup',
                    'minutes' => $minutes,
                    'action_id' => (int) $action->id,
                    'finishes_at' => $action->finishes_at->toIso8601String(),
                ];
            }

            if ($category === 'resource_chest') {
                $granted = [];
                foreach ($def['resources'] as $resKey => $amount) {
                    $qty = (int) $amount;
                    if ($qty > 0) {
                        $this->resources->change($city, (string) $resKey, $qty, "inventory:{$itemKey}");
                        $granted[(string) $resKey] = $qty;
                    }
                }
                $item->decrement('quantity');

                return [
                    'item_key' => $itemKey,
                    'category' => 'resource_chest',
                    'reward' => ['resources' => $granted],
                ];
            }

            throw new GameRuleViolation('unknown_item', "Unsupported item category [{$category}].");
        });

        if ($finishedDue) {
            $this->buildings->finishDue($city, $now);
            app(TroopService::class)->finishDue($city, $now);
            app(ResearchService::class)->finishDue($city, $now);
            app(ForgeService::class)->finishDue($city, $now);
        }

        return $result;
    }
}
