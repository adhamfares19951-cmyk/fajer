<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\AllianceMember;
use App\Models\City;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\March;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

/**
 * World Map (500x500 sparse tiles, Andalusian regions, lazy population, scouting, shields) — CLAUDE.md §11.
 */
class MapService
{
    public function __construct(
        private readonly ResourceService $resources,
        private readonly ShieldService $shields,
    ) {}

    /** Andalusian region name for coordinates (x, y). */
    public function regionAt(int $x, int $y, int $size = 500): string
    {
        $centre = intdiv($size, 2);
        $distSq = ($x - $centre) ** 2 + ($y - $centre) ** 2;
        if ($distSq <= 65 ** 2) {
            return 'cordoba';
        }
        if ($y < intdiv($size, 3)) {
            return 'mountains';
        }
        if ($y > intdiv($size * 2, 3)) {
            return 'coasts';
        }

        return 'plains';
    }

    /**
     * Fetch a sparse chunk centered on ($cx, $cy), lazily populating empty space with
     * resource nodes, bandits, and themed enemies if needed.
     *
     * @return array<string, mixed>
     */
    public function chunk(City $city, int $cx, int $cy): array
    {
        $cfg = GameConfig::map();
        $size = (int) $cfg['size'];
        $radius = (int) ($cfg['chunk_radius'] ?? 6);
        $cx = max($radius, min($size - 1 - $radius, $cx));
        $cy = max($radius, min($size - 1 - $radius, $cy));

        $minX = $cx - $radius;
        $maxX = $cx + $radius;
        $minY = $cy - $radius;
        $maxY = $cy + $radius;

        $this->ensureChunkPopulated($city->kingdom, $minX, $maxX, $minY, $maxY);

        $tiles = MapTile::query()
            ->where('kingdom_id', $city->kingdom_id)
            ->whereBetween('x', [$minX, $maxX])
            ->whereBetween('y', [$minY, $maxY])
            ->with('ownerCity.allianceMember.alliance')
            ->get();

        $myAllianceId = AllianceMember::query()
            ->where('city_id', $city->id)
            ->value('alliance_id');

        $marches = March::query()
            ->where('city_id', $city->id)
            ->whereIn('status', March::ACTIVE_STATUSES)
            ->orderBy('arrives_at')
            ->get();

        return [
            'map_size' => $size,
            'center_x' => $cx,
            'center_y' => $cy,
            'radius' => $radius,
            'region' => $this->regionAt($cx, $cy, $size),
            'tiles' => $tiles->map(fn (MapTile $t) => [
                'id' => $t->id,
                'x' => $t->x,
                'y' => $t->y,
                'type' => $t->type,
                'level' => $t->level,
                'remaining' => $t->remaining,
                'data' => $t->data ?? (object) [],
                'city' => $t->ownerCity === null ? null : [
                    'id' => $t->ownerCity->id,
                    'name' => $t->ownerCity->name,
                    'palace_level' => $t->ownerCity->palace_level,
                    'power' => $t->ownerCity->power,
                    'is_mine' => (int) $t->ownerCity->id === (int) $city->id,
                    'is_ally' => $myAllianceId !== null
                        && (int) $t->ownerCity->id !== (int) $city->id
                        && $t->ownerCity->allianceMember !== null
                        && (int) $t->ownerCity->allianceMember->alliance_id === (int) $myAllianceId,
                    'alliance_tag' => $t->ownerCity->allianceMember?->alliance?->tag,
                    'shielded' => $t->ownerCity->hasShield(),
                ],
            ])->values(),
            'marches' => $marches->map(fn (March $m) => [
                'id' => $m->id,
                'purpose' => $m->purpose,
                'status' => $m->status,
                'from_x' => $m->from_x,
                'from_y' => $m->from_y,
                'to_x' => $m->to_x,
                'to_y' => $m->to_y,
                'departs_at' => $m->departs_at->toIso8601String(),
                'arrives_at' => $m->arrives_at->toIso8601String(),
                'returns_at' => $m->returns_at?->toIso8601String(),
            ])->values(),
        ];
    }

    /**
     * Scout a target city tile. Ends the scouter's own shield (CLAUDE.md §10.6).
     *
     * @return array<string, mixed>
     */
    public function scout(City $city, MapTile $tile): array
    {
        if ((int) $tile->kingdom_id !== (int) $city->kingdom_id || $tile->type !== MapTile::TYPE_CITY || $tile->owner_city_id === null) {
            throw new GameRuleViolation('invalid_target', 'Only player cities can be scouted.');
        }

        if ((int) $tile->owner_city_id === (int) $city->id) {
            throw new GameRuleViolation('cannot_scout_self', 'Cannot scout your own city.');
        }

        $target = City::query()->with(['troops', 'buildings'])->findOrFail($tile->owner_city_id);

        if ($target->hasShield()) {
            throw new GameRuleViolation('target_shielded', 'This city is protected by a shield.');
        }

        // Scouting drops the scouter's own shield (including newbie shield).
        DB::transaction(fn () => $this->shields->breakFor(
            City::query()->lockForUpdate()->findOrFail($city->id),
            'scout',
        ));

        $watchtowerLvl = (int) ($city->buildings()->where('type', 'watchtower')->value('level') ?? 0);
        $liveResources = $this->resources->current($target);

        // Item 13: Scout report shows total garrisoned same-alliance reinforcing troops.
        $marchService = app(MarchService::class);
        $marchService->finishDue($target);
        $reinforcementTroops = 0;
        $garrisoned = March::query()
            ->where('target_city_id', $target->id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->where('status', March::STATUS_GARRISONED)
            ->get(['city_id', 'troops']);
        foreach ($garrisoned as $g) {
            if (! $marchService->sameAlliance($target->id, (int) $g->city_id)) {
                continue;
            }
            foreach ($g->troops ?? [] as $st) {
                $reinforcementTroops += max(0, (int) ($st['count'] ?? 0));
            }
        }

        $report = [
            'city_name' => $target->name,
            'x' => $target->x,
            'y' => $target->y,
            'palace_level' => $target->palace_level,
            'power' => $target->power,
            'total_troops' => (int) $target->troops->sum('count'),
            'reinforcement_troops' => $reinforcementTroops,
            'resources' => array_map(fn ($r) => (int) floor($r['amount']), $liveResources),
            'troops_detail' => $watchtowerLvl >= 3
                ? $target->troops->map(fn ($t) => ['type' => $t->type, 'tier' => $t->tier, 'count' => $t->count])->values()->all()
                : null,
        ];

        app(MailService::class)->sendScoutMail($city, $report);

        return $report;
    }

    private function ensureChunkPopulated(Kingdom $kingdom, int $minX, int $maxX, int $minY, int $maxY): void
    {
        $cfg = GameConfig::map();
        $minTiles = (int) ($cfg['min_tiles_per_chunk'] ?? 16);

        $existingCount = MapTile::query()
            ->where('kingdom_id', $kingdom->id)
            ->whereBetween('x', [$minX, $maxX])
            ->whereBetween('y', [$minY, $maxY])
            ->where('type', '!=', MapTile::TYPE_CITY)
            ->count();

        if ($existingCount >= $minTiles) {
            return;
        }

        $needed = $minTiles - $existingCount;
        $region = $this->regionAt(intdiv($minX + $maxX, 2), intdiv($minY + $maxY, 2), (int) $kingdom->map_size);
        $enemyTypes = array_keys($cfg['enemies']);
        $resTypes = array_keys($cfg['resource_nodes']);

        $spacing = (int) $cfg['target_spacing'];
        $taken = MapTile::query()
            ->where('kingdom_id', $kingdom->id)
            ->whereBetween('x', [$minX - $spacing, $maxX + $spacing])
            ->whereBetween('y', [$minY - $spacing, $maxY + $spacing])
            ->get(['x', 'y'])
            ->map(fn (MapTile $t) => [(int) $t->x, (int) $t->y])
            ->all();

        $spots = [];
        for ($x = $minX; $x <= $maxX; $x++) {
            for ($y = $minY; $y <= $maxY; $y++) {
                $spots[] = [$x, $y];
            }
        }
        shuffle($spots);

        foreach ($spots as [$x, $y]) {
            if ($needed <= 0) {
                break;
            }
            foreach ($taken as [$tx, $ty]) {
                if (abs($tx - $x) <= $spacing && abs($ty - $y) <= $spacing) {
                    continue 2;
                }
            }

            $isEnemy = random_int(1, 100) <= 55;
            $level = $region === 'cordoba' ? random_int(3, 6) : random_int(1, 4);

            try {
                if ($isEnemy) {
                    $enemyKey = $this->pickRegionEnemy($region, $enemyTypes);
                    MapTile::create([
                        'kingdom_id' => $kingdom->id,
                        'x' => $x,
                        'y' => $y,
                        'type' => 'enemy',
                        'level' => $level,
                        'remaining' => null,
                        'data' => ['enemy_key' => $enemyKey],
                    ]);
                } else {
                    $resKey = $this->pickRegionResource($region, $resTypes);
                    $baseStock = (int) $cfg['resource_nodes'][$resKey]['base_stock'];
                    MapTile::create([
                        'kingdom_id' => $kingdom->id,
                        'x' => $x,
                        'y' => $y,
                        'type' => 'resource',
                        'level' => $level,
                        'remaining' => $baseStock * $level,
                        'data' => ['resource' => $resKey],
                    ]);
                }
                $needed--;
                $taken[] = [$x, $y];
            } catch (QueryException) {
                // Tile already occupied; try another spot.
            }
        }
    }

    /** @param list<string> $all */
    private function pickRegionEnemy(string $region, array $all): string
    {
        if (random_int(1, 100) <= 45) {
            return match ($region) {
                'mountains' => 'mountain_raiders',
                'coasts' => 'coastal_pirates',
                'cordoba' => 'rebel_fortresses',
                default => 'bandits',
            };
        }

        return $all[random_int(0, count($all) - 1)];
    }

    /** @param list<string> $all */
    private function pickRegionResource(string $region, array $all): string
    {
        if (random_int(1, 100) <= 50) {
            return match ($region) {
                'mountains' => random_int(0, 2) === 0 ? 'iron' : 'stone',
                'coasts' => 'dinar',
                default => random_int(0, 1) === 0 ? 'wheat' : 'wood',
            };
        }

        return $all[random_int(0, count($all) - 1)];
    }

    /**
     * Read-only search for map tiles in the city's kingdom sorted by squared distance.
     *
     * @return list<array{x: int, y: int, level: int, subtype: string, remaining?: int}>
     */
    public function search(City $city, string $type, int $level, ?string $resource = null): array
    {
        $limit = max(1, (int) (GameConfig::map()['search_results_limit'] ?? 10));

        $query = MapTile::query()
            ->where('kingdom_id', $city->kingdom_id)
            ->where('type', $type)
            ->where('level', $level);

        if ($type === 'resource') {
            $query->where('remaining', '>', 0);
        }

        $tiles = $query->get();

        if ($type === 'resource' && $resource !== null) {
            $tiles = $tiles->filter(fn (MapTile $t) => ($t->data['resource'] ?? null) === $resource);
        }

        $cx = (int) $city->x;
        $cy = (int) $city->y;

        return $tiles
            ->sortBy(fn (MapTile $t) => (($t->x - $cx) ** 2) + (($t->y - $cy) ** 2))
            ->take($limit)
            ->map(function (MapTile $t) use ($type) {
                $row = [
                    'x' => (int) $t->x,
                    'y' => (int) $t->y,
                    'level' => (int) $t->level,
                    'subtype' => match ($type) {
                        'resource' => (string) ($t->data['resource'] ?? 'wheat'),
                        MapTile::TYPE_BIG_RAIDER_CAMP => (string) ($t->data['camp_key'] ?? 'big_raider_camp'),
                        default => (string) ($t->data['enemy_key'] ?? 'bandits'),
                    },
                ];
                if ($type === 'resource') {
                    $row['remaining'] = (int) $t->remaining;
                }

                return $row;
            })
            ->values()
            ->all();
    }
}
