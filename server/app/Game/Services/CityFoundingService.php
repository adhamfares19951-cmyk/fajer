<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Exceptions\NoKingdomAvailable;
use App\Game\Exceptions\NoFreeSpot;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\Emir;
use App\Models\HeroRecruitState;
use App\Models\Kingdom;
use App\Models\MapTile;
use App\Models\ResourceLedger;
use App\Models\User;
use App\Models\UserWallet;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\DB;

/**
 * Creates a new player's city when they sign up (CLAUDE.md §19, milestone 1).
 */
class CityFoundingService
{
    public function __construct(private ResourceService $resources) {}

    public function found(User $user, string $cityName): City
    {
        app(ContentModerationService::class)->assertClean($cityName, 'city_name');
        $kingdom = $this->pickKingdom();

        $city = DB::transaction(function () use ($user, $cityName, $kingdom) {
            UserWallet::firstOrCreate(['user_id' => $user->id], ['gold' => GameConfig::startingGold()]);

            [$x, $y] = $this->reserveSpot($kingdom);

            $newbieHours = (int) (GameConfig::map()['newbie_shield']['hours'] ?? 72);

            $city = City::create([
                'user_id' => $user->id,
                'kingdom_id' => $kingdom->id,
                'name' => $cityName,
                'x' => $x,
                'y' => $y,
                'palace_level' => 1,
                'shield_until' => now()->addHours($newbieHours),
                'newbie_shield' => true,
            ]);

            MapTile::query()
                ->where('kingdom_id', $kingdom->id)->where('x', $x)->where('y', $y)
                ->update(['owner_city_id' => $city->id]);

            $power = 0;
            foreach (GameConfig::startingBuildings() as [$type, $plot, $level]) {
                Building::create([
                    'city_id' => $city->id,
                    'type' => $type,
                    'plot' => $plot ?? Building::INSIDE_WALL,
                    'level' => $level,
                ]);
                $power += Formulas::power(GameConfig::building($type)['base_power'], $level);
            }

            $now = now();
            foreach (GameConfig::resourceTypes() as $resource) {
                $amount = GameConfig::startingResources()[$resource] ?? 0;

                CityResource::create([
                    'city_id' => $city->id,
                    'resource' => $resource,
                    'amount' => $amount,
                    'rate_per_hour' => 0,
                    'capacity' => GameConfig::capacity(0),
                    'settled_at' => $now,
                ]);

                ResourceLedger::create([
                    'city_id' => $city->id,
                    'resource' => $resource,
                    'delta' => $amount,
                    'reason' => 'starting_grant',
                ]);
            }

            $city->update(['power' => $power]);
            HeroRecruitState::firstOrCreate(
                ['city_id' => $city->id],
                [
                    'advanced_pity' => 0,
                    'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                    'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                ],
            );
            Emir::firstOrCreate(
                ['city_id' => $city->id],
                ['level' => 1, 'xp' => 0, 'energy' => 100, 'stamina' => 100, 'starter_chest_claimed' => false],
            );
            $kingdom->increment('player_count');
            $this->spawnNearbyBanditCamp($kingdom, $x, $y);

            return $city;
        });

        $this->resources->recalculate($city);
        app(TutorialService::class)->ensureState($city);
        app(MailService::class)->sendWelcomeMail($city);

        return $city->fresh(['buildings', 'resources', 'kingdom']);
    }

    /**
     * Spawn a Lv1 bandit camp within 1..3 tiles of a newly founded city so the player
     * has an approachable first PvE battle without any special combat rules.
     */
    private function spawnNearbyBanditCamp(Kingdom $kingdom, int $cx, int $cy): void
    {
        $cfg = GameConfig::tutorialConfig()['nearby_bandit'] ?? [];
        $level = max(1, (int) ($cfg['level'] ?? 1));
        $minDist = max(1, (int) ($cfg['min_dist'] ?? 1));
        $maxDist = max($minDist, (int) ($cfg['max_dist'] ?? 3));
        $size = (int) $kingdom->map_size;

        $candidates = [];
        for ($dx = -$maxDist; $dx <= $maxDist; $dx++) {
            for ($dy = -$maxDist; $dy <= $maxDist; $dy++) {
                $dist = max(abs($dx), abs($dy));
                if ($dist < $minDist || $dist > $maxDist) {
                    continue;
                }
                $tx = $cx + $dx;
                $ty = $cy + $dy;
                if ($tx < 0 || $tx >= $size || $ty < 0 || $ty >= $size) {
                    continue;
                }
                $candidates[] = [$tx, $ty];
            }
        }

        shuffle($candidates);

        foreach ($candidates as [$tx, $ty]) {
            $exists = MapTile::query()
                ->where('kingdom_id', $kingdom->id)
                ->where('x', $tx)
                ->where('y', $ty)
                ->exists();
            if ($exists) {
                continue;
            }

            try {
                MapTile::create([
                    'kingdom_id' => $kingdom->id,
                    'x' => $tx,
                    'y' => $ty,
                    'type' => 'enemy',
                    'level' => $level,
                    'remaining' => null,
                    'data' => ['enemy_key' => 'bandits'],
                ]);

                return;
            } catch (QueryException) {
                // Tile claimed concurrently; try next candidate.
            }
        }
    }

    private function pickKingdom(): Kingdom
    {
        $kingdom = Kingdom::query()
            ->where('open_for_signup', true)
            ->where('player_count', '<', (int) GameConfig::map()['kingdom_capacity'])
            ->orderBy('id')
            ->first();

        if ($kingdom === null) {
            throw new NoKingdomAvailable;
        }

        return $kingdom;
    }

    /**
     * Claim a free tile by inserting it; the unique index on (kingdom_id, x, y) settles any race.
     *
     * @return array{0: int, 1: int}
     */
    private function reserveSpot(Kingdom $kingdom): array
    {
        $map = GameConfig::map();
        $size = $kingdom->map_size;
        $margin = (int) $map['edge_margin'];
        $centre = intdiv($size, 2);
        $exclusion = (int) $map['centre_exclusion_radius'];

        for ($attempt = 0; $attempt < (int) $map['placement_attempts']; $attempt++) {
            $x = random_int($margin, $size - 1 - $margin);
            $y = random_int($margin, $size - 1 - $margin);

            if (($x - $centre) ** 2 + ($y - $centre) ** 2 < $exclusion ** 2) {
                continue;
            }

            try {
                DB::transaction(fn () => MapTile::create([
                    'kingdom_id' => $kingdom->id,
                    'x' => $x,
                    'y' => $y,
                    'type' => MapTile::TYPE_CITY,
                    'level' => 1,
                ]));

                return [$x, $y];
            } catch (QueryException) {
                // Tile already taken: try another one.
            }
        }

        throw new NoFreeSpot;
    }
}
