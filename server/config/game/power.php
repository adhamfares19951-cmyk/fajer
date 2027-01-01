<?php

/*
| Displayed power (القوة) — Batch 23b-1.
|
| Shown to players and used for rankings only. The battle simulator never reads any of it, and
| money never buys it. Every part is summed in one place: CityPowerService.
|
| building power = base_power (weight, config/game/buildings.php) × building_curve[level]
| pet power      = pet_weight × level³, for every unlocked pet (not only the active one)
| emir power     = emir_per_level × (level − 1) + the equipped gear (config/game/forge.php)
| Troops, research and heroes keep their own numbers in their own files. Healthy soldiers count
| wherever they are; wounded ones count again once healed.
|
| After changing anything here, on a server with players: php artisan game:recalc-power
*/

return [

    // The approved shares of a full player's ~300,000,000 (owner, 2027-01-02). Buildings and pets are
    // there already; the other four get their numbers in batch 23b-2, with hero level 100 and the
    // second research stage.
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

    'emir_per_level' => 20,

];
