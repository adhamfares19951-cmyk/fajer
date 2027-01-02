<?php

namespace App\Game\Services;

use App\Models\CityBattleRecord;
use App\Models\City;

/**
 * The player's own battle record for the Emir info page (night 1, stage 3).
 * Counts only: no report rows are loaded and no JSON column is read.
 */
class CityRecordService
{
    /**
     * @return array{attack_wins: int, attack_losses: int, defense_wins: int, defense_losses: int, pve_wins: int, pve_losses: int}
     */
    public function record(City $city): array
    {
        // Night 3 / stage 1: the counters are permanent, so pruning old reports cannot shrink
        // the player's record.
        $row = CityBattleRecord::query()->where('city_id', $city->id)->first();

        return [
            'attack_wins' => (int) ($row->attack_wins ?? 0),
            'attack_losses' => (int) ($row->attack_losses ?? 0),
            'defense_wins' => (int) ($row->defense_wins ?? 0),
            'defense_losses' => (int) ($row->defense_losses ?? 0),
            'pve_wins' => (int) ($row->pve_wins ?? 0),
            'pve_losses' => (int) ($row->pve_losses ?? 0),
        ];
    }
}
