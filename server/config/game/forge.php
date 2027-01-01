<?php

/*
| Emir profile, 8 equipment slots, 7 sets, materials, and Forge (CLAUDE.md §9).
| Red (Glory) quality is defined here for Phase 2 and disabled in Phase 1.
*/

return [

    'emir' => [
        'max_level' => 100,
        'xp_base' => 100,
        'xp_growth' => 1.18,
    ],

    'queues' => 1,
    'merge_ratio' => 4,       // 4 of Q -> 1 of Q+1
    'split_ratio' => 3,       // 1 of Q -> 3 of Q-1
    'dismantle_return' => 0.50,

    'daily_chest' => [
        'cooldown_hours' => 24,
        'drop_count' => 8,
        'green_chance' => 20, // % chance each drop is green instead of grey
    ],

    // Trial chest for new/existing players before the world map exists.
    'starter_chest_per_material' => 2, // 2 * 6 families = 12 grey materials

    'slots' => [
        'head' => 'head',
        'chest' => 'chest',
        'weapon' => 'weapon',
        'gloves' => 'gloves',
        'boots' => 'boots',
        'accessory_1' => 'accessory',
        'accessory_2' => 'accessory',
        'accessory_3' => 'accessory',
    ],

    'slot_types' => ['head', 'chest', 'weapon', 'gloves', 'boots', 'accessory'],

    'qualities' => [
        'grey' => [
            'rank' => 1,
            'emir_level' => 1,
            'enabled' => true,
            'stat_mult' => 1.0,
            'power' => 25,
            'craft_seconds' => 120,
            'stone' => 150,
            'dinar' => 100,
        ],
        'green' => [
            'rank' => 2,
            'emir_level' => 15,
            'enabled' => true,
            'stat_mult' => 1.6,
            'power' => 600,
            'craft_seconds' => 3600,
            'stone' => 500,
            'dinar' => 350,
        ],
        'blue' => [
            'rank' => 3,
            'emir_level' => 30,
            'enabled' => true,
            'stat_mult' => 2.4,
            'power' => 6_000,
            'craft_seconds' => 10800,
            'stone' => 1400,
            'dinar' => 950,
        ],
        'purple' => [
            'rank' => 4,
            'emir_level' => 45,
            'enabled' => true,
            'stat_mult' => 3.4,
            'power' => 45_000,
            'craft_seconds' => 28800,
            'stone' => 3500,
            'dinar' => 2400,
        ],
        'gold' => [
            'rank' => 5,
            'emir_level' => 60,
            'enabled' => true,
            'stat_mult' => 4.8,
            'power' => 280_000,
            'craft_seconds' => 57600,
            'stone' => 8000,
            'dinar' => 5500,
        ],
        // Phase 2 (Glory / المجد) — defined in config, disabled in Phase 1.
        'red' => [
            'rank' => 6,
            'emir_level' => 80,
            'enabled' => false,
            'stat_mult' => 6.5,
            'power' => 1_500_000,
            'craft_seconds' => 86400,
            'stone' => 16000,
            'dinar' => 11000,
        ],
    ],

    'materials' => [
        'map_scroll', // خريطة
        'hilt',       // مقبض
        'fang',       // ناب
        'lantern',    // قنديل
        'manuscript', // مخطوطة
        'bone',       // عظم
    ],

    // 7 historical Andalusian sets (CLAUDE.md §9.6).
    // Each craft uses 4 materials of target quality Q (from `recipe_materials`).
    // Set bonuses activate at 2, 4, and 6 equipped pieces of the same set.
    'sets' => [
        'murabitun' => [
            'enemy' => 'mountain_raiders',
            'recipe_materials' => ['hilt' => 1, 'bone' => 1, 'fang' => 1, 'map_scroll' => 1],
            'piece_stats' => [
                'head' => ['all_defense' => 0.012, 'wall_defense' => 0.010],
                'chest' => ['all_defense' => 0.015, 'hospital_capacity' => 0.012],
                'weapon' => ['infantry_attack' => 0.015, 'all_defense' => 0.008],
                'gloves' => ['infantry_attack' => 0.012, 'training_speed' => 0.010],
                'boots' => ['all_defense' => 0.010, 'wheat_production' => 0.012],
                'accessory' => ['all_defense' => 0.010, 'infantry_attack' => 0.008],
            ],
            'set_bonuses' => [
                2 => ['all_defense' => 0.03],
                4 => ['infantry_attack' => 0.04],
                6 => ['all_defense' => 0.06, 'wall_defense' => 0.05],
            ],
        ],
        'muwahhidun' => [
            'enemy' => 'border_riders',
            'recipe_materials' => ['fang' => 1, 'hilt' => 1, 'lantern' => 1, 'bone' => 1],
            'piece_stats' => [
                'head' => ['cavalry_attack' => 0.012, 'all_defense' => 0.010],
                'chest' => ['cavalry_attack' => 0.014, 'all_defense' => 0.012],
                'weapon' => ['cavalry_attack' => 0.016, 'all_attack' => 0.008],
                'gloves' => ['cavalry_attack' => 0.012, 'training_speed' => 0.010],
                'boots' => ['cavalry_attack' => 0.012, 'wheat_production' => 0.010],
                'accessory' => ['cavalry_attack' => 0.010, 'all_attack' => 0.008],
            ],
            'set_bonuses' => [
                2 => ['cavalry_attack' => 0.03],
                4 => ['all_attack' => 0.04],
                6 => ['cavalry_attack' => 0.06, 'all_defense' => 0.04],
            ],
        ],
        'thughur_archers' => [
            'enemy' => 'forest_bandits',
            'recipe_materials' => ['bone' => 1, 'map_scroll' => 1, 'hilt' => 1, 'lantern' => 1],
            'piece_stats' => [
                'head' => ['archer_attack' => 0.012, 'wall_defense' => 0.012],
                'chest' => ['archer_attack' => 0.014, 'all_defense' => 0.010],
                'weapon' => ['archer_attack' => 0.016, 'all_attack' => 0.008],
                'gloves' => ['archer_attack' => 0.014, 'training_speed' => 0.008],
                'boots' => ['archer_attack' => 0.010, 'wood_production' => 0.012],
                'accessory' => ['archer_attack' => 0.010, 'wall_defense' => 0.010],
            ],
            'set_bonuses' => [
                2 => ['archer_attack' => 0.03],
                4 => ['wall_defense' => 0.05],
                6 => ['archer_attack' => 0.06, 'all_attack' => 0.04],
            ],
        ],
        'fleet' => [
            'enemy' => 'coastal_pirates',
            'recipe_materials' => ['map_scroll' => 1, 'lantern' => 1, 'hilt' => 1, 'manuscript' => 1],
            'piece_stats' => [
                'head' => ['all_attack' => 0.010, 'warehouse_capacity' => 0.012],
                'chest' => ['all_defense' => 0.012, 'wood_production' => 0.012],
                'weapon' => ['all_attack' => 0.014, 'training_speed' => 0.010],
                'gloves' => ['training_speed' => 0.014, 'dinar_production' => 0.010],
                'boots' => ['all_attack' => 0.010, 'warehouse_capacity' => 0.012],
                'accessory' => ['all_attack' => 0.008, 'dinar_production' => 0.012],
            ],
            'set_bonuses' => [
                2 => ['training_speed' => 0.03],
                4 => ['all_attack' => 0.04],
                6 => ['all_attack' => 0.05, 'warehouse_capacity' => 0.06],
            ],
        ],
        'caliphs_guard' => [
            'enemy' => 'rebel_fortresses',
            'recipe_materials' => ['hilt' => 1, 'fang' => 1, 'manuscript' => 1, 'bone' => 1],
            'piece_stats' => [
                'head' => ['all_attack' => 0.012, 'all_defense' => 0.012],
                'chest' => ['all_defense' => 0.015, 'hospital_capacity' => 0.015],
                'weapon' => ['all_attack' => 0.016, 'infantry_attack' => 0.010],
                'gloves' => ['all_attack' => 0.012, 'healing_speed' => 0.012],
                'boots' => ['all_defense' => 0.012, 'hospital_capacity' => 0.012],
                'accessory' => ['all_attack' => 0.010, 'all_defense' => 0.010],
            ],
            'set_bonuses' => [
                2 => ['all_attack' => 0.03],
                4 => ['all_defense' => 0.04, 'hospital_capacity' => 0.05],
                6 => ['all_attack' => 0.06, 'all_defense' => 0.05],
            ],
        ],
        'zahra_builders' => [
            'enemy' => 'ruins_exploration',
            'recipe_materials' => ['manuscript' => 1, 'lantern' => 1, 'bone' => 1, 'map_scroll' => 1],
            'piece_stats' => [
                'head' => ['construction_speed' => 0.015, 'stone_production' => 0.012],
                'chest' => ['construction_speed' => 0.016, 'wood_production' => 0.012],
                'weapon' => ['construction_speed' => 0.014, 'warehouse_capacity' => 0.015],
                'gloves' => ['construction_speed' => 0.018, 'stone_production' => 0.010],
                'boots' => ['construction_speed' => 0.012, 'wood_production' => 0.014],
                'accessory' => ['construction_speed' => 0.014, 'warehouse_capacity' => 0.012],
            ],
            'set_bonuses' => [
                2 => ['construction_speed' => 0.04],
                4 => ['stone_production' => 0.05, 'wood_production' => 0.05],
                6 => ['construction_speed' => 0.08],
            ],
        ],
        'cordoba_scholars' => [
            'enemy' => 'caravan_events',
            'recipe_materials' => ['manuscript' => 1, 'map_scroll' => 1, 'lantern' => 1, 'fang' => 1],
            'piece_stats' => [
                'head' => ['research_speed' => 0.016, 'dinar_production' => 0.012],
                'chest' => ['research_speed' => 0.015, 'wheat_production' => 0.014],
                'weapon' => ['research_speed' => 0.014, 'healing_speed' => 0.012],
                'gloves' => ['research_speed' => 0.018, 'dinar_production' => 0.010],
                'boots' => ['research_speed' => 0.012, 'wheat_production' => 0.012],
                'accessory' => ['research_speed' => 0.014, 'dinar_production' => 0.012],
            ],
            'set_bonuses' => [
                2 => ['research_speed' => 0.04],
                4 => ['dinar_production' => 0.06, 'wheat_production' => 0.05],
                6 => ['research_speed' => 0.08],
            ],
        ],
        'siege_engineers' => [
            'enemy' => 'rebel_fortresses',
            'recipe_materials' => ['manuscript' => 1, 'hilt' => 1, 'bone' => 1, 'lantern' => 1],
            'piece_stats' => [
                'head' => ['siege_attack' => 0.012, 'siege_defense' => 0.010],
                'chest' => ['siege_attack' => 0.014, 'all_defense' => 0.010],
                'weapon' => ['siege_attack' => 0.016, 'all_attack' => 0.008],
                'gloves' => ['siege_attack' => 0.014, 'training_speed' => 0.008],
                'boots' => ['siege_defense' => 0.012, 'stone_production' => 0.012],
                'accessory' => ['siege_attack' => 0.010, 'siege_defense' => 0.010],
            ],
            'set_bonuses' => [
                2 => ['siege_attack' => 0.03],
                4 => ['all_attack' => 0.04],
                6 => ['siege_attack' => 0.06, 'siege_defense' => 0.05],
            ],
        ],
    ],

];
