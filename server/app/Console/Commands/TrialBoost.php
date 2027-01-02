<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Services\CityPowerService;
use App\Game\Services\ResourceService;
use App\Game\Services\RewardService;
use App\Models\Building;
use App\Models\City;
use App\Models\Troop;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Makes trial accounts strong enough to walk through docs/PHONE-TEST.md.
 * It gives power for free, so it only works where GAME_TRIAL_TOOLS=true (never the live server).
 *
 *   php artisan game:trial-boost              lists the cities
 *   php artisan game:trial-boost 1            one city
 *   php artisan game:trial-boost 2 --level=5  a smaller one
 */
class TrialBoost extends Command
{
    private const RESOURCES = ['wheat' => 2_000_000, 'wood' => 2_000_000, 'stone' => 2_000_000, 'dinar' => 2_000_000, 'iron' => 200_000];

    private const GOLD = 5_000;

    private const ITEMS = [
        'speedup_5m' => 20, 'speedup_15m' => 20, 'speedup_60m' => 20,
        'hero_book_small' => 10, 'hero_book_medium' => 10, 'hero_book_large' => 5, 'hero_book_royal' => 2,
        'shield_8h' => 3,
    ];

    /** @var array<int, int> soldiers of each of the three basic types, by tier */
    private const TROOPS = [1 => 3_000, 2 => 2_000];

    protected $signature = 'game:trial-boost
        {cities?* : City numbers from the list}
        {--level=10 : Palace and building level}';

    protected $description = 'Trial servers only: give cities resources, items, troops and buildings';

    public function handle(RewardService $rewards, ResourceService $resources, CityPowerService $power): int
    {
        if (! config('app.trial_tools')) {
            $this->error('Trial tools are off on this server.');

            return self::FAILURE;
        }

        $ids = (array) $this->argument('cities');
        if ($ids === []) {
            $this->table(['Number', 'City', 'Player', 'Palace'], City::query()->with('user')->orderBy('id')->get()
                ->map(fn (City $c) => [$c->id, $c->name, $c->user?->name, $c->palace_level])->all());

            return self::SUCCESS;
        }

        $level = filter_var($this->option('level'), FILTER_VALIDATE_INT, ['options' => ['min_range' => 1, 'max_range' => 25]]);
        if ($level === false) {
            $this->error('--level must be a number from 1 to 25.');

            return self::FAILURE;
        }

        $failed = false;
        foreach ($ids as $id) {
            $done = ctype_digit((string) $id) && DB::transaction(function () use ($id, $level, $rewards, $resources, $power): bool {
                $city = City::query()->lockForUpdate()->find((int) $id);
                if ($city === null) {
                    return false;
                }

                $resources->settle($city);
                $this->raiseBuildings($city, $level);
                $this->addTroops($city);

                // No shield: the steps about being exposed and about revenge need one without it.
                $city->palace_level = max((int) $city->palace_level, $level);
                $city->shield_until = null;
                $city->newbie_shield = false;
                $city->save();

                $rewards->grant($city, [
                    'resources' => self::RESOURCES, 'gold' => self::GOLD, 'items' => self::ITEMS,
                ], 'trial_boost', 'trial:'.Str::uuid());

                $power->sync($city);
                $resources->recalculate($city);

                return true;
            });

            $failed = $failed || ! $done;
            $done ? $this->info("City {$id} is ready.") : $this->error("There is no city {$id}.");
        }

        return $failed ? self::FAILURE : self::SUCCESS;
    }

    private function raiseBuildings(City $city, int $level): void
    {
        $plotTypes = ['farm', 'sawmill', 'quarry'];
        $reserved = (array) config('game.buildings.plot_reserved_for', []);

        foreach (GameConfig::plots() as $plot => $palaceNeeded) {
            if ($palaceNeeded <= $level && ! isset($reserved[$plot])) {
                Building::query()->firstOrCreate(
                    ['city_id' => $city->id, 'plot' => $plot],
                    ['type' => $plotTypes[($plot - 1) % 3], 'level' => 0],
                );
            }
        }

        foreach (GameConfig::buildingTypes() as $type) {
            $config = GameConfig::building($type);
            if ((int) $config['unlock'] <= $level && ! in_array($type, [...$plotTypes, 'iron_mine'], true)) {
                Building::query()->firstOrCreate(
                    ['city_id' => $city->id, 'type' => $type],
                    ['plot' => Building::INSIDE_WALL, 'level' => 0],
                );
            }
        }

        Building::query()->where('city_id', $city->id)->where('level', '<', $level)->update(['level' => $level]);
    }

    private function addTroops(City $city): void
    {
        foreach (['infantry', 'archer', 'cavalry'] as $type) {
            foreach (self::TROOPS as $tier => $count) {
                Troop::query()->firstOrCreate(
                    ['city_id' => $city->id, 'type' => $type, 'tier' => $tier],
                    ['count' => 0, 'wounded' => 0],
                )->increment('count', $count);
            }
        }
    }
}
