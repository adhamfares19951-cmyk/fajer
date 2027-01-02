<?php

namespace App\Game\Services;

use App\Models\BattleReport;
use App\Models\CityBattleRecord;

/**
 * Night 3 / stage 1: keeps the permanent per-city battle counter.
 *
 * Called in the same transaction that saves the report, so the counter and the report can never
 * disagree. The reports themselves may be pruned after the retention window; the counter stays.
 */
class BattleRecordService
{
    public function record(BattleReport $report): void
    {
        $pve = (string) $report->mode === 'pve';
        $winner = (string) $report->winner;

        $this->bump((int) $report->attacker_city_id, $pve
            ? ($winner === 'attacker' ? 'pve_wins' : 'pve_losses')
            : ($winner === 'attacker' ? 'attack_wins' : 'attack_losses'));

        if ($report->defender_city_id !== null) {
            $this->bump((int) $report->defender_city_id, $pve
                ? ($winner === 'defender' ? 'pve_wins' : 'pve_losses')
                : ($winner === 'defender' ? 'defense_wins' : 'defense_losses'));
        }
    }

    /**
     * A rally: every participant counts the battle once, whoever led it, and an attacked city once.
     *
     * @param  iterable<int|null>  $participantCityIds
     */
    public function recordRally(BattleReport $report, iterable $participantCityIds): void
    {
        $pve = (string) $report->mode === 'pve';
        $winner = (string) $report->winner;

        // A participant whose account is gone has no city left to count for.
        $cityIds = collect($participantCityIds)->filter()->map(fn ($id) => (int) $id)->unique();
        foreach ($cityIds as $cityId) {
            $this->bump($cityId, $pve
                ? ($winner === 'attacker' ? 'pve_wins' : 'pve_losses')
                : ($winner === 'attacker' ? 'attack_wins' : 'attack_losses'));
        }

        if ($report->defender_city_id !== null) {
            $this->bump((int) $report->defender_city_id, $winner === 'defender' ? 'defense_wins' : 'defense_losses');
        }
    }

    private function bump(int $cityId, string $column): void
    {
        $row = CityBattleRecord::query()->firstOrCreate(['city_id' => $cityId]);

        CityBattleRecord::query()->whereKey($row->getKey())->increment($column);
    }
}
