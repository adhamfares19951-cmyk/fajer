<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;

/**
 * What every Palace level opens, built from the settings only (night 1, stage 2).
 * Nothing here is a hand-written list: buildings come from each type's `unlock`,
 * plots from the plot table, the extra builder from the queue tiers, and the
 * upgrade requirements from the palace-requirement rules.
 */
class PalaceMilestonesService
{
    /**
     * @return list<array{level: int, reached: bool, opens: list<array{kind: string, key: string, value: int}>}>
     */
    public function milestones(int $palaceLevel): array
    {
        $max = (int) GameConfig::building('palace')['max'];
        $opens = [];

        foreach (GameConfig::buildingTypes() as $type) {
            $unlock = (int) (GameConfig::building($type)['unlock'] ?? 0);
            if ($unlock > 0 && $unlock <= $max) {
                $opens[$unlock][] = ['kind' => 'building', 'key' => $type, 'value' => $unlock];
            }
        }

        foreach (GameConfig::plots() as $plot => $level) {
            $level = (int) $level;
            if ($level > 0 && $level <= $max) {
                $opens[$level][] = ['kind' => 'plot', 'key' => (string) $plot, 'value' => $level];
            }
        }

        $queues = GameConfig::builderQueues(1);
        for ($level = 2; $level <= $max; $level++) {
            $next = GameConfig::builderQueues($level);
            if ($next > $queues) {
                $opens[$level][] = ['kind' => 'builder', 'key' => 'queues', 'value' => $next];
            }
            $queues = $next;
        }

        $known = [];
        for ($level = 1; $level <= $max; $level++) {
            foreach (GameConfig::palaceRequiredBuildings($level) as $type => $requiredLevel) {
                if (in_array($type, $known, true)) {
                    continue;
                }
                $known[] = $type;
                $opens[$level][] = [
                    'kind' => 'requires',
                    'key' => (string) $type,
                    'value' => (int) $requiredLevel,
                ];
            }
        }

        ksort($opens);

        $rows = [];
        foreach ($opens as $level => $list) {
            usort($list, static fn (array $a, array $b): int => [$a['kind'], $a['key']] <=> [$b['kind'], $b['key']]);
            $rows[] = [
                'level' => (int) $level,
                'reached' => $palaceLevel >= (int) $level,
                'opens' => $list,
            ];
        }

        return $rows;
    }
}
