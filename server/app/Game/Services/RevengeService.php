<?php

namespace App\Game\Services;

use App\Models\BattleReport;
use App\Game\Config\GameConfig;
use App\Models\City;
use Illuminate\Support\Carbon;

/**
 * Night 3 / stage 4: who hit this city in the last three days, and what it cost.
 *
 * Read-only and bonus-free: nothing here changes a march, a cooldown or a reward. The button only
 * points at the attacker's current position.
 */
class RevengeService
{
    private const WINDOW_DAYS = 3;

    /**
     * @return list<array<string, mixed>>
     */
    public function attackers(City $city): array
    {
        $since = Carbon::now()->subDays(self::WINDOW_DAYS);

        $reports = BattleReport::query()
            ->where('defender_city_id', $city->id)
            ->where('created_at', '>=', $since)
            ->orderByDesc('id')
            ->limit(200)
            ->get();

        $byAttacker = [];
        foreach ($reports as $report) {
            $attackerId = (int) $report->attacker_city_id;
            $loot = (array) ($report->result['loot'] ?? []);
            $entry = $byAttacker[$attackerId] ?? [
                'city_id' => $attackerId,
                'attacks' => 0,
                'last_at' => null,
                'loot' => [],
            ];

            $entry['attacks']++;
            $entry['last_at'] = $entry['last_at'] ?? $report->created_at?->toIso8601String();
            foreach ($loot as $resource => $amount) {
                $entry['loot'][$resource] = (int) ($entry['loot'][$resource] ?? 0) + (int) $amount;
            }
            $byAttacker[$attackerId] = $entry;
        }

        $out = [];
        foreach ($byAttacker as $entry) {
            $attacker = City::query()->find($entry['city_id']);
            if ($attacker === null) {
                continue;
            }

            $blocked = $this->blockedReason($city, $attacker);
            $out[] = [
                'city_id' => (int) $attacker->id,
                'name' => $attacker->name,
                'alliance_tag' => $attacker->alliance_id === null
                    ? null
                    : \App\Models\Alliance::query()->whereKey($attacker->alliance_id)->value('tag'),
                'x' => (int) $attacker->x,
                'y' => (int) $attacker->y,
                'attacks' => (int) $entry['attacks'],
                'last_at' => $entry['last_at'],
                'loot' => $entry['loot'],
                'can_attack' => $blocked === null,
                'blocked_reason' => $blocked,
            ];
        }

        return $out;
    }

    /** Null when the city may be attacked, otherwise the reason the button is off. */
    private function blockedReason(City $mine, City $target): ?string
    {
        // They may have joined my alliance after the attack; allies never attack each other.
        if ($mine->alliance_id !== null && (int) $mine->alliance_id === (int) $target->alliance_id) {
            return 'same_alliance';
        }

        if ($target->shield_until !== null && $target->shield_until->isFuture()) {
            return 'shielded';
        }

        // The game's own rule (MarchService::assertPalaceGapAllowed): a Palace 5+ levels lower
        // cannot be attacked. It is one-directional, and the gap comes from the config.
        $maxGap = (int) (GameConfig::map()['march']['pvp_max_palace_gap'] ?? 5);
        if ((int) $mine->palace_level - (int) $target->palace_level >= $maxGap) {
            return 'palace_gap';
        }

        return null;
    }
}
