<?php

/*
| Resources (CLAUDE.md §5.1). All numbers are tunable.
*/

return [

    // City resources. Gold is premium and lives in the account wallet, not here.
    'types' => ['wheat', 'wood', 'stone', 'dinar', 'iron'],

    // What a brand-new city starts with.
    'starting_amounts' => [
        'wheat' => 5000,
        'wood' => 5000,
        'stone' => 2000,
        'dinar' => 1000,
        'iron' => 0,
    ],

    // Storage capacity per resource before any warehouse level (and lower-bound formula).
    'base_capacity' => 100000,

    // Each warehouse level adds this much capacity per resource (levels 0..10 baseline).
    'capacity_per_warehouse_level' => 50000,

    // Batch 22a: Warehouse capacity per level (N-1 holds max level-N upgrade + 10% margin, never below legacy).
    'warehouse_capacity_by_level' => [
        0 => 100000,
        1 => 150000,
        2 => 200000,
        3 => 250000,
        4 => 300000,
        5 => 350000,
        6 => 400000,
        7 => 450000,
        8 => 500000,
        9 => 550000,
        10 => 600000,
        11 => 650000,
        12 => 700000,
        13 => 750000,
        14 => 800000,
        15 => 850000,
        16 => 900000,
        17 => 1200000,
        18 => 2200000,
        19 => 3900000,
        20 => 7100000,
        21 => 12900000,
        22 => 23300000,
        23 => 42400000,
        24 => 77000000,
        25 => 84000000,
    ],

    // Batch 22a: Loot protection — 10% of capacity up to Lv20 (710,000), then ramps smoothly
    // in protected amount up to 4,000,000 at Lv25 (never decreasing, never below legacy).
    'warehouse_protection' => [
        'base_ratio' => 0.10,
        'ratio_until_level' => 20,
        'max_level' => 25,
        'max_protected_amount' => 4000000,
        'min_base' => 1500,
        'min_per_level' => 1500,
    ],

    // Which building produces which resource.
    'producers' => [
        'farm' => 'wheat',
        'sawmill' => 'wood',
        'quarry' => 'stone',
        'market' => 'dinar',
        'iron_mine' => 'iron',
    ],

    // Gold a new account starts with.
    'starting_gold' => 500,
];
