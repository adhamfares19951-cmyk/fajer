<?php

namespace App\Game\Services;

use App\Models\BattleReport;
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
        return [
            'attack_wins' => $this->count($city, 'pvp', 'attacker', true),
            'attack_losses' => $this->count($city, 'pvp', 'defender', true),
            'defense_wins' => $this->count($city, 'pvp', 'defender', false),
            'defense_losses' => $this->count($city, 'pvp', 'attacker', false),
            'pve_wins' => $this->count($city, 'pve', 'attacker', true),
            'pve_losses' => $this->count($city, 'pve', 'defender', true),
        ];
    }

    /** [asAttacker] true counts the battles this city started, false the ones fought at home. */
    private function count(City $city, string $mode, string $winner, bool $asAttacker): int
    {
        return BattleReport::query()
            ->where($asAttacker ? 'attacker_city_id' : 'defender_city_id', $city->id)
            ->where('mode', $mode)
            ->where('winner', $winner)
            ->count();
    }
}
