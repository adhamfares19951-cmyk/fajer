<?php

/*
| Alliance Rallies & Big Raider Camps configuration (Batch 20b).
| All numbers are tunable at the current scale (before x10).
*/

return [

    // Allowed gathering countdowns in minutes before launch.
    'durations_minutes' => [5, 10, 15],

    // Participant limits (including leader).
    'min_participants' => 2,
    'max_participants' => 10,

    // Total rally troop capacity = capacity_multiplier * leader_march_cap.
    'capacity_multiplier' => 10,

    // Maximum total PvP loot for a single rally (split proportionally by surviving load).
    'pvp_max_loot' => 50000,

    // Player activity window for active cities & middleware touch throttling.
    'activity' => [
        'active_days' => 7,
        'touch_interval_minutes' => 10,
    ],

    // Big Raider Camp (معسكر غزاة كبير) — rally-only PvE target.
    'big_raider_camp' => [
        'min_level' => 1,
        'max_level' => 5,
        'troops_per_level' => 15000,
        'energy_cost' => 10,
        'daily_reward_cap' => 5,
        'spawn_base' => 20,
        'spawn_per_active_cities' => 25,
        'spawn_max' => 60,
        'lifetime_hours' => 24,
        'near_active_ratio' => 0.80,
        'near_min_distance' => 10,
        'near_max_distance' => 40,
        'spawn_attempts_per_camp' => 40,
        // Fixed rewards per participant by camp level (NO legendary hero shards).
        'rewards_by_level' => [
            1 => [
                'resources' => ['wheat' => 1500, 'wood' => 1500, 'stone' => 800, 'dinar' => 600],
                'xp' => 120,
                'materials' => [['material_key' => 'hilt', 'quality' => 'grey', 'quantity' => 2]],
                'gems' => [],
                'items' => [['item_key' => 'hero_book_small', 'quantity' => 1]],
            ],
            2 => [
                'resources' => ['wheat' => 2500, 'wood' => 2500, 'stone' => 1400, 'dinar' => 1000],
                'xp' => 220,
                'materials' => [['material_key' => 'fang', 'quality' => 'grey', 'quantity' => 3]],
                'gems' => [],
                'items' => [['item_key' => 'hero_book_small', 'quantity' => 2]],
            ],
            3 => [
                'resources' => ['wheat' => 4000, 'wood' => 4000, 'stone' => 2200, 'dinar' => 1600],
                'xp' => 350,
                'materials' => [['material_key' => 'manuscript', 'quality' => 'green', 'quantity' => 2]],
                'gems' => [['gem_key' => 'infantry_attack', 'grade' => 1, 'quantity' => 1]],
                'items' => [['item_key' => 'hero_book_medium', 'quantity' => 1]],
            ],
            4 => [
                'resources' => ['wheat' => 6000, 'wood' => 6000, 'stone' => 3500, 'dinar' => 2400],
                'xp' => 500,
                'materials' => [['material_key' => 'lantern', 'quality' => 'green', 'quantity' => 3]],
                'gems' => [['gem_key' => 'cavalry_attack', 'grade' => 1, 'quantity' => 1]],
                'items' => [['item_key' => 'hero_book_medium', 'quantity' => 2]],
            ],
            5 => [
                'resources' => ['wheat' => 9000, 'wood' => 9000, 'stone' => 5000, 'dinar' => 3500],
                'xp' => 700,
                'materials' => [['material_key' => 'map_scroll', 'quality' => 'green', 'quantity' => 4]],
                'gems' => [['gem_key' => 'archer_attack', 'grade' => 1, 'quantity' => 2]],
                'items' => [['item_key' => 'hero_book_large', 'quantity' => 1]],
            ],
        ],
    ],

];
