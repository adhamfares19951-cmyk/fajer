<?php

namespace App\Console\Commands;

use App\Game\Config\GameConfig;
use App\Game\Domain\Formulas;
use App\Game\Services\GoldService;
use App\Game\Services\ResourceService;
use App\Models\Building;
use App\Models\City;
use App\Models\CityResource;
use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/**
 * Local-only helper to jump a test account's city to a target palace level with
 * matching buildings, resources, and gold (routed strictly through GoldService).
 */
class TestCity extends Command
{
    protected $signature = 'game:test-city {email : Account email} {palace : Target palace level (1-25)}';

    protected $description = 'Upgrade a test city to a target palace level with buildings, resources, and gold (APP_ENV=local only)';

    public function handle(ResourceService $resources, GoldService $gold): int
    {
        if (! app()->environment('local')) {
            $this->error('Refusing to run game:test-city outside APP_ENV=local.');

            return self::FAILURE;
        }

        $email = (string) $this->argument('email');
        $targetLevel = (int) $this->argument('palace');
        $maxPalace = (int) GameConfig::building('palace')['max'];

        if ($targetLevel < 1 || $targetLevel > $maxPalace) {
            $this->error("Palace level must be between 1 and {$maxPalace}.");

            return self::FAILURE;
        }

        $user = User::query()->where('email', $email)->first();
        if ($user === null) {
            $this->error("No user found with email [{$email}].");

            return self::FAILURE;
        }

        $city = City::query()->where('user_id', $user->id)->orderBy('id')->first();
        if ($city === null) {
            $this->error("User [{$email}] does not have a city.");

            return self::FAILURE;
        }

        $goldGrant = 50_000;
        $now = now();

        DB::transaction(function () use ($city, $user, $targetLevel, $goldGrant, $now, $resources, $gold): void {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $allTypes = config('game.buildings.types', []);
            $plotTypes = GameConfig::plotTypes();
            $plots = config('game.buildings.plots', []);
            $reservedPlots = config('game.buildings.plot_reserved_for', []);

            // 1) Inside-wall unique buildings unlocked at or below target palace level.
            foreach ($allTypes as $type => $def) {
                if (in_array($type, $plotTypes, true)) {
                    continue;
                }
                if ((int) ($def['unlock'] ?? 0) > $targetLevel) {
                    continue;
                }
                $maxLevel = (int) ($def['max'] ?? 25);
                $lvl = min($targetLevel, $maxLevel);
                $existing = Building::query()
                    ->where('city_id', $city->id)
                    ->where('type', $type)
                    ->where('plot', Building::INSIDE_WALL)
                    ->first();

                if ($existing === null) {
                    Building::create([
                        'city_id' => $city->id,
                        'type' => $type,
                        'plot' => Building::INSIDE_WALL,
                        'level' => $lvl,
                    ]);
                } elseif ($existing->level < $lvl) {
                    $existing->update(['level' => $lvl]);
                }
            }

            // 2) Resource plots unlocked at or below target palace level.
            $plotCycle = ['farm', 'sawmill', 'quarry'];
            $cycleIdx = 0;
            foreach ($plots as $plotNum => $opensAt) {
                if ((int) $opensAt > $targetLevel) {
                    continue;
                }

                $reserved = $reservedPlots[$plotNum] ?? null;
                $existingPlot = Building::query()
                    ->where('city_id', $city->id)
                    ->where('plot', (int) $plotNum)
                    ->first();

                if ($existingPlot !== null) {
                    $maxLevel = (int) ($allTypes[$existingPlot->type]['max'] ?? 25);
                    $lvl = min($targetLevel, $maxLevel);
                    if ($existingPlot->level < $lvl) {
                        $existingPlot->update(['level' => $lvl]);
                    }
                    continue;
                }

                $type = $reserved ?? $plotCycle[$cycleIdx % count($plotCycle)];
                if ($reserved === null) {
                    $cycleIdx++;
                }
                if ((int) ($allTypes[$type]['unlock'] ?? 0) > $targetLevel) {
                    $type = 'farm';
                }

                $maxLevel = (int) ($allTypes[$type]['max'] ?? 25);
                Building::create([
                    'city_id' => $city->id,
                    'type' => $type,
                    'plot' => (int) $plotNum,
                    'level' => min($targetLevel, $maxLevel),
                ]);
            }

            // 3) Sync palace_level and recompute building power.
            $power = 0;
            foreach ($city->buildings()->get() as $b) {
                $def = $allTypes[$b->type] ?? null;
                if ($def !== null) {
                    $power += Formulas::power((float) $def['base_power'], (int) $b->level);
                }
            }
            $city->update([
                'palace_level' => $targetLevel,
                'power' => max((int) $city->power, $power),
            ]);

            // 4) Recalculate warehouse capacity & fill resources to capacity.
            $resources->recalculate($city, $now);
            foreach (GameConfig::resourceTypes() as $res) {
                $row = CityResource::query()
                    ->where('city_id', $city->id)
                    ->where('resource', $res)
                    ->lockForUpdate()
                    ->first();
                if ($row !== null) {
                    $fill = (int) max($row->amount, $row->capacity);
                    $row->update([
                        'amount' => $fill,
                        'settled_at' => $now,
                    ]);
                }
            }

            // 5) Credit test gold strictly through GoldService.
            $gold->credit(
                $user->id,
                $goldGrant,
                'test_city_grant',
                "test_city:{$city->id}:{$targetLevel}:{$now->getTimestamp()}",
                $city,
            );
        });

        $this->info("City [{$city->name}] ({$email}) upgraded to Palace Lv{$targetLevel} with full warehouse resources and +{$goldGrant} gold.");

        return self::SUCCESS;
    }
}
