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
 * Night 3 / stage 5: one tap picks the speedup that wastes least.
 *
 * The rule, from the task: the specific speedup before the general one, and never overshoot the
 * remaining time by more than the smallest speedup in the bag. Among the items that pass that
 * test, the largest one wins because it saves the most time at no waste.
 */
class SmartSpeedupService
{
    public function __construct(private readonly InventoryService $inventory) {}

    /**
     * The item to spend on this timer, or null when the bag holds no speedup.
     *
     * @return array{item_key: string, minutes: int, remaining_seconds: int, waste_seconds: int, quantity: int}|null
     */
    public function pick(City $city, TimedAction $action, ?Carbon $now = null): ?array
    {
        $now ??= now();

        abort_if((int) $action->city_id !== (int) $city->id, 404);

        if ($action->status !== TimedAction::STATUS_PENDING) {
            throw new GameRuleViolation('action_done', 'This timer has already finished.');
        }

        $remaining = max(0, (int) $now->diffInSeconds($action->finishes_at, false));

        // Nothing left to speed: a timer whose time has come is finished, and a speedup on it is
        // pure waste. The free-finish path handles those, not this one.
        if ($remaining <= 0) {
            throw new GameRuleViolation('action_done', 'This timer has already finished.');
        }

        $catalog = GameConfig::itemsConfig()['catalog'] ?? [];
        $bag = InventoryItem::query()
            ->where('city_id', $city->id)
            ->where('quantity', '>', 0)
            ->get(['item_key', 'quantity']);

        $candidates = [];
        foreach ($bag as $row) {
            $def = $catalog[$row->item_key] ?? null;
            if ($def === null || ($def['category'] ?? null) !== 'speedup') {
                continue;
            }
            $minutes = (int) ($def['minutes'] ?? 0);
            if ($minutes < 1) {
                continue;
            }
            $candidates[] = [
                'item_key' => (string) $row->item_key,
                'minutes' => $minutes,
                'quantity' => (int) $row->quantity,
                // Negative means the speedup cannot cover the whole timer; that is never waste.
                'waste_seconds' => max(0, $minutes * 60 - $remaining),
            ];
        }

        if ($candidates === []) {
            return null;
        }

        $smallest = min(array_column($candidates, 'minutes')) * 60;

        // A speedup may overshoot the remaining time by at most the smallest one the player owns.
        $fitting = array_values(array_filter(
            $candidates,
            fn (array $c): bool => $c['waste_seconds'] <= $smallest,
        ));
        if ($fitting === []) {
            $fitting = $candidates;
        }

        usort($fitting, function (array $a, array $b): int {
            return [$b['minutes'], $a['item_key']] <=> [$a['minutes'], $b['item_key']];
        });

        $chosen = $fitting[0];

        return [
            'item_key' => $chosen['item_key'],
            'minutes' => $chosen['minutes'],
            'remaining_seconds' => $remaining,
            'waste_seconds' => $chosen['waste_seconds'],
            'quantity' => $chosen['quantity'],
        ];
    }

    /** What the one-tap speedup would spend, without spending it. */
    public function preview(City $city, TimedAction $action, ?Carbon $now = null): array
    {
        $now ??= now();
        $pick = $this->pick($city, $action, $now);

        if ($pick === null) {
            return [
                'action_id' => (int) $action->id,
                'item_key' => null,
                'reason' => 'no_speedup',
            ];
        }

        return [
            'action_id' => (int) $action->id,
            'item_key' => $pick['item_key'],
            'minutes' => $pick['minutes'],
            'remaining_seconds' => $pick['remaining_seconds'],
            'remaining_after_seconds' => max(0, $pick['remaining_seconds'] - $pick['minutes'] * 60),
            'waste_seconds' => $pick['waste_seconds'],
            'quantity_before' => $pick['quantity'],
            'quantity_after' => $pick['quantity'] - 1,
            'needs_confirm' => true,
        ];
    }

    /** Spend it. Returns what was spent and what is left. */
    public function confirm(City $city, TimedAction $action, ?Carbon $now = null): array
    {
        $now ??= now();

        return DB::transaction(function () use ($city, $action, $now) {
            // The timer is locked before the city, the same order InventoryService::use() and
            // BuildingService take, so two taps of this button queue instead of both reading the
            // timer as it was before the first one spent anything.
            $locked = TimedAction::query()->lockForUpdate()->find($action->id);
            City::query()->lockForUpdate()->findOrFail($city->id);

            abort_if($locked === null || (int) $locked->city_id !== (int) $city->id, 404);

            // Pick against the locked timer, never against the copy the controller read.
            $preview = $this->preview($city, $locked, $now);

            if (($preview['item_key'] ?? null) === null) {
                return $preview;
            }

            $this->inventory->use($city, (string) $preview['item_key'], ['action_id' => (int) $locked->id], $now);

            return $preview;
        });
    }
}
