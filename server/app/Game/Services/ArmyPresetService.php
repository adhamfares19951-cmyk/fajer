<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\ArmyPreset;
use App\Models\City;

/**
 * Saved army composition templates (تركيبات الجيش) — Batch 16.
 *
 * A preset is a troop-only template shared across all march purposes;
 * live troop stock is validated at dispatch time, not when saving a preset.
 */
class ArmyPresetService
{
    public function slotsCount(): int
    {
        return max(1, (int) (GameConfig::map()['march']['presets_count'] ?? 3));
    }

    /**
     * Return all configured preset slots (1..presets_count) for $city.
     *
     * @return list<array{slot: int, name: ?string, troops: list<array{type: string, tier: int, count: int}>}>
     */
    public function list(City $city): array
    {
        $maxSlots = $this->slotsCount();
        $saved = ArmyPreset::query()
            ->where('city_id', $city->id)
            ->get()
            ->keyBy('slot');

        $out = [];
        for ($slot = 1; $slot <= $maxSlots; $slot++) {
            $row = $saved->get($slot);
            $out[] = [
                'slot' => $slot,
                'name' => $row?->name,
                'troops' => $row !== null ? array_values($row->troops ?? []) : [],
            ];
        }

        return $out;
    }

    /**
     * Save or update a preset in slot 1..presets_count.
     *
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     * @return array{slot: int, name: ?string, troops: list<array{type: string, tier: int, count: int}>}
     */
    public function save(City $city, int $slot, array $troops, ?string $name = null): array
    {
        $maxSlots = $this->slotsCount();
        if ($slot < 1 || $slot > $maxSlots) {
            throw new GameRuleViolation('invalid_preset_slot', "Preset slot must be between 1 and {$maxSlots}.");
        }

        $validTypes = GameConfig::troopTypes();
        $merged = [];
        foreach ($troops as $stack) {
            $type = (string) ($stack['type'] ?? '');
            $tier = (int) ($stack['tier'] ?? 0);
            $count = (int) ($stack['count'] ?? 0);

            if (! in_array($type, $validTypes, true)) {
                throw new GameRuleViolation('invalid_troop_type', "Unknown troop type [{$type}].");
            }
            if ($tier < 1 || $tier > 5) {
                throw new GameRuleViolation('invalid_troop_tier', "Troop tier must be between 1 and 5.");
            }
            if ($count < 1) {
                throw new GameRuleViolation('invalid_troop_count', 'Troop count must be at least 1.');
            }

            $key = "{$type}:{$tier}";
            if (! isset($merged[$key])) {
                $merged[$key] = ['type' => $type, 'tier' => $tier, 'count' => 0];
            }
            $merged[$key]['count'] += $count;
        }

        $normalized = array_values($merged);
        if ($normalized === []) {
            throw new GameRuleViolation('empty_army', 'Select at least one troop.');
        }

        $cleanName = $name !== null ? trim($name) : null;
        if ($cleanName === '') {
            $cleanName = null;
        }

        $preset = ArmyPreset::query()->updateOrCreate(
            ['city_id' => $city->id, 'slot' => $slot],
            ['name' => $cleanName, 'troops' => $normalized],
        );

        return [
            'slot' => (int) $preset->slot,
            'name' => $preset->name,
            'troops' => array_values($preset->troops ?? []),
        ];
    }
}
