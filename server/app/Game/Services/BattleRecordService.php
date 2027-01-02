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
        $winner = (string) $report->winner;

        $this->bump((int) $report->attacker_city_id, $winner === 'attacker');

        if ($report->defender_city_id !== null) {
            $this->bump((int) $report->defender_city_id, $winner === 'defender');
        }
    }

    private function bump(int $cityId, bool $won): void
    {
        $row = CityBattleRecord::query()->firstOrCreate(['city_id' => $cityId]);

        CityBattleRecord::query()->whereKey($row->getKey())->update([
            'reports' => $row->reports + 1,
            'wins' => $row->wins + ($won ? 1 : 0),
            'losses' => $row->losses + ($won ? 0 : 1),
        ]);
    }
}
