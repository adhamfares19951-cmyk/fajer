<?php

namespace App\Game\Services;

use App\Models\City;

/**
 * Single source of truth for a city's total displayed power.
 *
 * Every subsystem that mutates power (buildings, troops, research, heroes, emir, pets)
 * must call sync() so no component such as emirPower is ever omitted.
 */
class CityPowerService
{
    /** @return array<string, int> part => power, in the order players see */
    public function parts(City $city): array
    {
        return [
            'buildings' => app(BuildingService::class)->powerOf($city),
            'troops' => app(TroopService::class)->displayedTroopPower($city),
            'research' => app(ResearchService::class)->researchPower($city),
            'heroes' => app(HeroService::class)->displayedHeroPower($city),
            'emir' => app(EmirService::class)->displayedEmirPower($city),
            'pets' => app(PetHuntService::class)->petPower($city),
        ];
    }

    public function totalPower(City $city): int
    {
        return array_sum($this->parts($city));
    }

    public function sync(City $city): int
    {
        $city->power = $this->totalPower($city);
        $city->save();

        return $city->power;
    }

    /**
     * Where the city's own power comes from. For its owner only.
     *
     * @return array{total: int, parts: list<array{key: string, power: int}>}
     */
    public function breakdown(City $city): array
    {
        $parts = $this->parts($city);

        // The stored number may be a moment old (an army that just fought and is still coming back).
        if (array_sum($parts) !== (int) $city->power) {
            $city->power = array_sum($parts);
            $city->save();
        }

        return [
            'total' => array_sum($parts),
            'parts' => array_map(
                fn (string $key, int $power) => ['key' => $key, 'power' => $power],
                array_keys($parts),
                array_values($parts),
            ),
        ];
    }
}
