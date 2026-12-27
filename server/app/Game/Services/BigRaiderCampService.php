<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\March;
use App\Models\Rally;
use Illuminate\Database\QueryException;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Cache;

/**
 * Periodic Big Raider Camp (معسكر غزاة كبير) spawner and expiration manager (Batch 20b).
 *
 * Target per kingdom = min(spawn_max, spawn_base + intdiv(active_cities, spawn_per_active_cities)).
 * Active city = city whose owner has users.last_active_at within the last active_days (7 days).
 * Safe under repeated & concurrent runs via per-kingdom Cache::lock.
 */
class BigRaiderCampService
{
    /**
     * Spawn and prune Big Raider Camps across all existing kingdoms.
     *
     * @return array{spawned: int, expired: int, kingdoms: int}
     */
    public function syncAllKingdoms(?Carbon $now = null): array
    {
        $now ??= now();
        $spawned = 0;
        $expired = 0;
        $kingdoms = Kingdom::query()->orderBy('id')->get();

        foreach ($kingdoms as $kingdom) {
            try {
                $res = $this->syncKingdom($kingdom, $now);
                $spawned += $res['spawned'];
                $expired += $res['expired'];
            } catch (\Throwable $e) {
                report($e);
            }
        }

        return [
            'spawned' => $spawned,
            'expired' => $expired,
            'kingdoms' => $kingdoms->count(),
        ];
    }

    /**
     * Synchronize Big Raider Camps for one kingdom (idempotent & concurrency-safe).
     *
     * @return array{spawned: int, expired: int, target: int, total: int}
     */
    public function syncKingdom(Kingdom $kingdom, ?Carbon $now = null): array
    {
        $now ??= now();

        $lock = Cache::lock("big_raider_camp_spawn:kingdom:{$kingdom->id}", 30);
        if (! $lock->get()) {
            return ['spawned' => 0, 'expired' => 0, 'target' => 0, 'total' => $this->countCamps($kingdom->id)];
        }

        try {
            $rallyCfg = GameConfig::rallyConfig();
            $campCfg = $rallyCfg['big_raider_camp'];
            $activeDays = max(1, (int) ($rallyCfg['activity']['active_days'] ?? 7));
            $lifetimeHours = max(1, (int) ($campCfg['lifetime_hours'] ?? 24));
            $spawnBase = (int) ($campCfg['spawn_base'] ?? 20);
            $perActive = max(1, (int) ($campCfg['spawn_per_active_cities'] ?? 25));
            $spawnMax = (int) ($campCfg['spawn_max'] ?? 60);
            $nearRatio = (float) ($campCfg['near_active_ratio'] ?? 0.80);
            $minDist = max(1, (int) ($campCfg['near_min_distance'] ?? 10));
            $maxDist = max($minDist, (int) ($campCfg['near_max_distance'] ?? 40));
            $minLevel = (int) ($campCfg['min_level'] ?? 1);
            $maxLevel = (int) ($campCfg['max_level'] ?? 5);
            $attemptsPerCamp = max(10, (int) ($campCfg['spawn_attempts_per_camp'] ?? 40));

            // Step 1: Prune expired camps (>= lifetime_hours old) that do NOT have an active rally or active march.
            $expired = $this->pruneExpiredCamps($kingdom->id, $now, $lifetimeHours);

            // Step 2: Count active cities (owner last_active_at within active_days).
            $activeCutoff = $now->copy()->subDays($activeDays);
            $activeCities = City::query()
                ->where('kingdom_id', $kingdom->id)
                ->whereHas('user', fn ($q) => $q->where('last_active_at', '>=', $activeCutoff))
                ->get(['id', 'x', 'y']);

            $target = min($spawnMax, $spawnBase + intdiv($activeCities->count(), $perActive));
            $existing = $this->countCamps($kingdom->id);
            $needed = max(0, $target - $existing);

            if ($needed === 0) {
                return [
                    'spawned' => 0,
                    'expired' => $expired,
                    'target' => $target,
                    'total' => $existing,
                ];
            }

            $mapCfg = GameConfig::map();
            $mapSize = max(50, (int) ($kingdom->map_size ?: $mapCfg['size']));
            $margin = (int) ($mapCfg['edge_margin'] ?? 10);
            $spacing = max(0, (int) ($mapCfg['target_spacing'] ?? 1));
            $minCoord = $margin;
            $maxCoord = max($minCoord, $mapSize - 1 - $margin);

            // Collect coordinates reserved by active marches or active rallies so we never collide with them.
            $reservedCoords = $this->activeTargetCoords($kingdom->id);

            $nearCount = $activeCities->isNotEmpty() ? (int) round($needed * $nearRatio) : 0;
            $activeList = $activeCities->shuffle()->values()->all();
            $activeTotal = count($activeList);

            $spawned = 0;
            $expiresAtIso = $now->copy()->addHours($lifetimeHours)->toIso8601String();

            for ($i = 0; $i < $needed; $i++) {
                $preferNear = $i < $nearCount && $activeTotal > 0;
                $anchor = $preferNear ? $activeList[$i % $activeTotal] : null;
                $coords = $this->findSpot(
                    $kingdom->id,
                    $minCoord,
                    $maxCoord,
                    $spacing,
                    $reservedCoords,
                    $anchor,
                    $minDist,
                    $maxDist,
                    $attemptsPerCamp,
                );

                // Fallback to random if near-city attempts failed.
                if ($coords === null && $anchor !== null) {
                    $coords = $this->findSpot(
                        $kingdom->id,
                        $minCoord,
                        $maxCoord,
                        $spacing,
                        $reservedCoords,
                        null,
                        $minDist,
                        $maxDist,
                        $attemptsPerCamp,
                    );
                }

                if ($coords === null) {
                    continue;
                }

                [$x, $y] = $coords;
                $level = random_int($minLevel, $maxLevel);

                try {
                    MapTile::query()->create([
                        'kingdom_id' => $kingdom->id,
                        'x' => $x,
                        'y' => $y,
                        'type' => MapTile::TYPE_BIG_RAIDER_CAMP,
                        'level' => $level,
                        'remaining' => null,
                        'data' => [
                            'camp_key' => 'big_raider_camp',
                            'expires_at' => $expiresAtIso,
                        ],
                    ]);
                    $reservedCoords["{$x}:{$y}"] = true;
                    $spawned++;
                } catch (QueryException) {
                    // Concurrent tile creation at same coordinate; skip safely.
                }
            }

            return [
                'spawned' => $spawned,
                'expired' => $expired,
                'target' => $target,
                'total' => $existing + $spawned,
            ];
        } finally {
            $lock->release();
        }
    }

    private function countCamps(int $kingdomId): int
    {
        return MapTile::query()
            ->where('kingdom_id', $kingdomId)
            ->where('type', MapTile::TYPE_BIG_RAIDER_CAMP)
            ->count();
    }

    private function pruneExpiredCamps(int $kingdomId, Carbon $now, int $lifetimeHours): int
    {
        $cutoff = $now->copy()->subHours($lifetimeHours);

        $camps = MapTile::query()
            ->where('kingdom_id', $kingdomId)
            ->where('type', MapTile::TYPE_BIG_RAIDER_CAMP)
            ->get();

        $activeRallyTileIds = Rally::query()
            ->where('kingdom_id', $kingdomId)
            ->whereIn('status', Rally::ACTIVE_STATUSES)
            ->whereNotNull('target_tile_id')
            ->pluck('target_tile_id')
            ->map(fn ($id) => (int) $id)
            ->all();

        $activeMarchTileIds = March::query()
            ->whereIn('status', March::ACTIVE_STATUSES)
            ->whereNotNull('target_tile_id')
            ->pluck('target_tile_id')
            ->map(fn ($id) => (int) $id)
            ->all();

        $protectedIds = array_flip(array_merge($activeRallyTileIds, $activeMarchTileIds));
        $deleted = 0;

        foreach ($camps as $camp) {
            if (isset($protectedIds[(int) $camp->id])) {
                continue;
            }
            $expiresAtStr = $camp->data['expires_at'] ?? null;
            $isExpired = $expiresAtStr !== null
                ? Carbon::parse($expiresAtStr)->lte($now)
                : ($camp->created_at !== null && $camp->created_at->lte($cutoff));

            if ($isExpired) {
                $camp->delete();
                $deleted++;
            }
        }

        return $deleted;
    }

    /** @return array<string, bool> */
    private function activeTargetCoords(int $kingdomId): array
    {
        $coords = [];

        $marches = March::query()
            ->whereIn('status', March::ACTIVE_STATUSES)
            ->whereHas('city', fn ($q) => $q->where('kingdom_id', $kingdomId))
            ->get(['to_x', 'to_y']);
        foreach ($marches as $m) {
            $coords["{$m->to_x}:{$m->to_y}"] = true;
        }

        $rallies = Rally::query()
            ->where('kingdom_id', $kingdomId)
            ->whereIn('status', Rally::ACTIVE_STATUSES)
            ->get(['target_x', 'target_y']);
        foreach ($rallies as $r) {
            $coords["{$r->target_x}:{$r->target_y}"] = true;
        }

        return $coords;
    }

    /**
     * @param  array<string, bool>  $reservedCoords
     * @return array{0: int, 1: int}|null
     */
    private function findSpot(
        int $kingdomId,
        int $minCoord,
        int $maxCoord,
        int $spacing,
        array $reservedCoords,
        ?City $anchor,
        int $minDist,
        int $maxDist,
        int $attempts,
    ): ?array {
        for ($a = 0; $a < $attempts; $a++) {
            if ($anchor !== null) {
                $angle = (random_int(0, 35999) / 36000.0) * 2.0 * M_PI;
                $dist = random_int($minDist, $maxDist);
                $x = (int) round($anchor->x + cos($angle) * $dist);
                $y = (int) round($anchor->y + sin($angle) * $dist);
                if ($x < $minCoord || $x > $maxCoord || $y < $minCoord || $y > $maxCoord) {
                    continue;
                }
                $actualDist = hypot($x - $anchor->x, $y - $anchor->y);
                if ($actualDist < $minDist || $actualDist > $maxDist) {
                    continue;
                }
            } else {
                $x = random_int($minCoord, $maxCoord);
                $y = random_int($minCoord, $maxCoord);
            }

            if (isset($reservedCoords["{$x}:{$y}"])) {
                continue;
            }

            $occupied = MapTile::query()
                ->where('kingdom_id', $kingdomId)
                ->whereBetween('x', [$x - $spacing, $x + $spacing])
                ->whereBetween('y', [$y - $spacing, $y + $spacing])
                ->exists();

            if (! $occupied) {
                return [$x, $y];
            }
        }

        return null;
    }
}
