<?php

namespace App\Game\Services;

use App\Models\City;

/**
 * Single source of truth for a city's total displayed power.
 *
 * Every subsystem that mutates power (buildings, troops, research, heroes, emir)
 * must call sync() so no component such as emirPower is ever omitted.
 */
class CityPowerService
{
    public function totalPower(City $city): int
    {
        return app(BuildingService::class)->powerOf($city)
            + app(TroopService::class)->troopPower($city)
            + app(ResearchService::class)->researchPower($city)
            + app(HeroService::class)->heroPower($city)
            + app(EmirService::class)->emirPower($city);
    }

    public function sync(City $city): int
    {
        $city->power = $this->totalPower($city);
        $city->save();

        return $city->power;
    }
}
