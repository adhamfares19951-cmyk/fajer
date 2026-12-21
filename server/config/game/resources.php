<?php

/*
| Resources (CLAUDE.md §5.1). All numbers are tunable.
*/

return [

    // City resources. Gold is premium and lives in the account wallet, not here.
    'types' => ['wheat', 'wood', 'stone', 'dinar'],

    // What a brand-new city starts with.
    'starting_amounts' => [
        'wheat' => 5000,
        'wood' => 5000,
        'stone' => 2000,
        'dinar' => 1000,
    ],

    // Storage capacity per resource before any warehouse level.
    'base_capacity' => 100000,

    // Each warehouse level adds this much capacity per resource.
    'capacity_per_warehouse_level' => 50000,

    // Which building produces which resource.
    'producers' => [
        'farm' => 'wheat',
        'sawmill' => 'wood',
        'quarry' => 'stone',
        'market' => 'dinar',
    ],

    // Gold a new account starts with.
    'starting_gold' => 500,
];
