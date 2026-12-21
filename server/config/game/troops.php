<?php

/*
| Troops, barracks and hospital (CLAUDE.md §6). All numbers are tunable.
*/

return [

    'types' => [
        'infantry' => [
            'beats' => 'cavalry',
            'weak_to' => 'archer',
            'base_cost' => ['wheat' => 50, 'wood' => 40, 'stone' => 0, 'dinar' => 0],
        ],
        'archer' => [
            'beats' => 'infantry',
            'weak_to' => 'cavalry',
            'base_cost' => ['wheat' => 40, 'wood' => 50, 'stone' => 0, 'dinar' => 0],
        ],
        'cavalry' => [
            'beats' => 'archer',
            'weak_to' => 'infantry',
            'base_cost' => ['wheat' => 60, 'wood' => 35, 'stone' => 0, 'dinar' => 0],
        ],
    ],

    // Tier definitions (CLAUDE.md §6.2–6.3).
    'tiers' => [
        1 => ['barracks' => 1, 'cost_mult' => 1.0, 'seconds' => 12, 'power' => 1, 'upkeep' => 0.2],
        2 => ['barracks' => 5, 'cost_mult' => 2.2, 'seconds' => 22, 'power' => 2, 'upkeep' => 0.4],
        3 => ['barracks' => 10, 'cost_mult' => 4.8, 'seconds' => 40, 'power' => 4, 'upkeep' => 0.6],
        4 => ['barracks' => 16, 'cost_mult' => 10.6, 'seconds' => 72, 'power' => 8, 'upkeep' => 0.8],
        5 => ['barracks' => 22, 'cost_mult' => 23.3, 'seconds' => 130, 'power' => 16, 'upkeep' => 1.0],
    ],

    // Batch cap = batch_base + batch_per_barracks_level * barracks_level.
    'batch_base' => 100,
    'batch_per_barracks_level' => 40,

    // Queues.
    'training_queues' => 1,
    'healing_queues' => 1,

    // Hospital capacity = hospital_base + hospital_per_level * hospital_level.
    'hospital_base' => 2000,
    'hospital_per_level' => 1500,

    // Healing is 30% of training cost and 20% of training time.
    'heal_cost_factor' => 0.30,
    'heal_time_factor' => 0.20,

    // Hungry penalty when wheat hits 0.
    'hungry_attack_penalty' => 0.20,
];
