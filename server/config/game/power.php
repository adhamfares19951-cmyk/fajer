<?php

/*
| Displayed power (القوة) — Batch 23b-1.
|
| Shown to players and used for rankings only. The battle simulator never reads any of it, and
| money never buys it. Every part is summed in one place: CityPowerService.
|
| building power = base_power (weight, config/game/buildings.php) × building_curve[level]
| pet power      = pet_weight × level³, for every unlocked pet (not only the active one)
| emir power     = emir_power_cube × (level³ − 1) + the equipped gear (config/game/forge.php)
| troop power    = troop_tier_power[tier] × soldiers, floored once at the end
| hero power     = the old hero power + hero_full_power[rarity] × (level/100)⁴ × hero_star_power[stars]
| research keeps its own numbers in config/game/research.php. Healthy soldiers count wherever
| they are; wounded ones count again once healed.
|
| None of this feeds the battle simulator: MarchService::preview keeps using
| HeroService::statsFor(...)['power'] and the old stacksPower(), so difficulty never moves.
|
| After changing anything here, on a server with players: php artisan game:recalc-power
*/

return [

    // The approved shares of a full player's ~300,000,000 (owner, 2027-01-02). Buildings, pets,
    // troops, heroes and the emir are there now; research gets its numbers in the research stage.
    'target_total' => 300_000_000,
    'target_shares' => [
        'heroes' => 0.44, 'research' => 0.18, 'troops' => 0.16,
        'buildings' => 0.12, 'emir' => 0.06, 'pets' => 0.04,
    ],

    // One curve for every building. Same as level² up to 10, then it follows the real cost of the
    // levels, and the last level doubles as its reward.
    'building_curve' => [
        1 => 1, 2 => 4, 3 => 9, 4 => 16, 5 => 25,
        6 => 36, 7 => 49, 8 => 64, 9 => 81, 10 => 100,
        11 => 160, 12 => 260, 13 => 420, 14 => 670, 15 => 1_080,
        16 => 1_730, 17 => 2_800, 18 => 4_500, 19 => 7_200, 20 => 11_600,
        21 => 18_600, 22 => 30_000, 23 => 48_000, 24 => 77_000, 25 => 154_000,
    ],

    'pet_weight' => 11,

    // Troops (16% of the total). Floored once, after the whole army is summed.
    'troop_tier_power' => [1 => 0.1, 2 => 0.3, 3 => 1.0, 4 => 3.1, 5 => 9.6],

    // Heroes (44% of the total): 26 heroes at level 100 and five stars add up to 132,000,000.
    // A star multiplier above 1.00 (a later batch) is multiplied in as it is.
    'hero_full_power' => [
        'legendary' => 10_150_000,
        'rare' => 5_075_000,
        'common' => 2_537_500,
    ],
    'hero_star_power' => [1 => 0.10, 2 => 0.20, 3 => 0.35, 4 => 0.60, 5 => 1.00],

    // Emir and gear (6% of the total): 6 × (level³ − 1), about 6,000,000 at level 100.
    'emir_power_cube' => 6,

    // The old flat emir number, kept only for the pre-stage-5 estimate.
    'emir_per_level' => 20,

];
