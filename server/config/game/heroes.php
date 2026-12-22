<?php

/*
| Historical Andalusian Heroes & Hero Hall (CLAUDE.md §8).
| All numbers, odds, shard costs, and skill bonuses live here.
*/

return [

    'max_level' => 50,
    'level_cap_per_hall' => 2,
    'level_growth' => 0.04,

    // Starting summon seals granted to a new city (non-monetized hero summon currency).
    'starting_summon_seals' => 5,

    // Universal shards granted to a new city (1 universal = 1 shard for any hero).
    'starting_universal_shards' => 10,

    // Featured legendary hero with boosted weight on the advanced banner.
    'hero_of_the_month' => 'tariq_ibn_ziyad',
    'hero_of_the_month_weight' => 3,

    // Level-up cost in dinars: base * growth^(toLevel - 2)
    'level_up_dinar_base' => 150,
    'level_up_dinar_growth' => 1.22,

    'star_mult' => [
        1 => 1.00,
        2 => 1.15,
        3 => 1.32,
        4 => 1.52,
        5 => 1.75,
    ],

    'rarities' => [
        'common' => [
            'base_stat' => 100,
            'duplicate_shards' => 5,
            'recruit_shards' => 10,
            'star_shards' => [2 => 10, 3 => 15, 4 => 25, 5 => 30], // total 90
        ],
        'rare' => [
            'base_stat' => 130,
            'duplicate_shards' => 10,
            'recruit_shards' => 10,
            'star_shards' => [2 => 20, 3 => 30, 4 => 50, 5 => 70], // total 180
        ],
        'legendary' => [
            'base_stat' => 170,
            'duplicate_shards' => 15,
            'recruit_shards' => 10,
            'star_shards' => [2 => 20, 3 => 40, 4 => 80, 5 => 120], // total 270
        ],
    ],

    // Banners accept ONLY summon_seal (أختام الاستدعاء) or free cooldown — NEVER gold (zero pay-for-power).
    'banners' => [
        'basic' => [
            'seal_cost' => 1,
            'free_cooldown_hours' => 24,
            'pity_threshold' => 0,
            'odds' => ['common' => 75, 'rare' => 22, 'legendary' => 3],
        ],
        'advanced' => [
            'seal_cost' => 5,
            'free_cooldown_hours' => 72,
            'pity_threshold' => 40,
            'odds' => ['common' => 45, 'rare' => 45, 'legendary' => 10],
        ],
    ],

    'roster' => [
        'tariq_ibn_ziyad' => [
            'rarity' => 'legendary',
            'specialty' => 'infantry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.15, 'defense' => 0.95, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'burn_the_ships', 'stat' => 'infantry_attack', 'base' => 0.10, 'per_star' => 0.02],
                3 => ['key' => 'jabal_tariq', 'stat' => 'all_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'conqueror_andalus', 'stat' => 'all_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'abd_al_rahman_i' => [
            'rarity' => 'legendary',
            'specialty' => 'all_command',
            'scope' => 'march',
            'weights' => ['attack' => 1.05, 'defense' => 1.05, 'leadership' => 1.15],
            'skills' => [
                1 => ['key' => 'falcon_of_quraysh', 'stat' => 'all_attack', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'emirate_banner', 'stat' => 'all_defense', 'base' => 0.07, 'per_star' => 0.01],
                5 => ['key' => 'cordoba_legacy', 'stat' => 'all_attack', 'base' => 0.06, 'per_star' => 0.0],
            ],
        ],
        'al_mansur' => [
            'rarity' => 'legendary',
            'specialty' => 'cavalry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.18, 'defense' => 0.92, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'summer_campaign', 'stat' => 'cavalry_attack', 'base' => 0.10, 'per_star' => 0.02],
                3 => ['key' => 'unbroken_charge', 'stat' => 'all_attack', 'base' => 0.05, 'per_star' => 0.01],
                5 => ['key' => 'victorious_standard', 'stat' => 'cavalry_attack', 'base' => 0.08, 'per_star' => 0.0],
            ],
        ],
        'yusuf_ibn_tashfin' => [
            'rarity' => 'rare',
            'specialty' => 'defense',
            'scope' => 'march',
            'weights' => ['attack' => 0.95, 'defense' => 1.15, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'zallaqa_shield', 'stat' => 'all_defense', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'desert_resolve', 'stat' => 'wall_defense', 'base' => 0.08, 'per_star' => 0.01],
                5 => ['key' => 'iron_discipline', 'stat' => 'all_defense', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'musa_ibn_nusayr' => [
            'rarity' => 'rare',
            'specialty' => 'training',
            'scope' => 'city',
            'weights' => ['attack' => 1.00, 'defense' => 1.00, 'leadership' => 1.15],
            'skills' => [
                1 => ['key' => 'grand_muster', 'stat' => 'training_speed', 'base' => 0.06, 'per_star' => 0.015],
                3 => ['key' => 'campaign_logistics', 'stat' => 'hospital_capacity', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'supreme_rally', 'stat' => 'training_speed', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'abd_al_rahman_iii' => [
            'rarity' => 'rare',
            'specialty' => 'building',
            'scope' => 'city',
            'weights' => ['attack' => 0.92, 'defense' => 1.05, 'leadership' => 1.15],
            'skills' => [
                1 => ['key' => 'madinat_al_zahra', 'stat' => 'construction_speed', 'base' => 0.06, 'per_star' => 0.015],
                3 => ['key' => 'royal_treasury', 'stat' => 'warehouse_capacity', 'base' => 0.07, 'per_star' => 0.01],
                5 => ['key' => 'golden_caliphate', 'stat' => 'construction_speed', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'abbas_ibn_firnas' => [
            'rarity' => 'rare',
            'specialty' => 'research',
            'scope' => 'city',
            'weights' => ['attack' => 0.88, 'defense' => 1.00, 'leadership' => 1.12],
            'skills' => [
                1 => ['key' => 'wings_of_cordoba', 'stat' => 'research_speed', 'base' => 0.06, 'per_star' => 0.015],
                3 => ['key' => 'crystal_optics', 'stat' => 'healing_speed', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'polymath_genius', 'stat' => 'research_speed', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'ziryab' => [
            'rarity' => 'common',
            'specialty' => 'economy',
            'scope' => 'city',
            'weights' => ['attack' => 0.85, 'defense' => 0.95, 'leadership' => 1.10],
            'skills' => [
                1 => ['key' => 'cordoba_court', 'stat' => 'dinar_production', 'base' => 0.05, 'per_star' => 0.01],
                3 => ['key' => 'andalusian_harvest', 'stat' => 'wheat_production', 'base' => 0.05, 'per_star' => 0.01],
                5 => ['key' => 'patron_of_arts', 'stat' => 'dinar_production', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],
        'archer_captain' => [
            'rarity' => 'common',
            'specialty' => 'archer_defense',
            'scope' => 'march',
            'weights' => ['attack' => 1.05, 'defense' => 1.05, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'volley_fire', 'stat' => 'archer_attack', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'tower_watch', 'stat' => 'wall_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'keen_eyes', 'stat' => 'archer_attack', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],
        'caravan_sheikh' => [
            'rarity' => 'common',
            'specialty' => 'gathering',
            'scope' => 'city',
            'weights' => ['attack' => 0.85, 'defense' => 0.95, 'leadership' => 1.10],
            'skills' => [
                1 => ['key' => 'timber_routes', 'stat' => 'wood_production', 'base' => 0.05, 'per_star' => 0.01],
                3 => ['key' => 'quarry_guilds', 'stat' => 'stone_production', 'base' => 0.05, 'per_star' => 0.01],
                5 => ['key' => 'silk_caravans', 'stat' => 'warehouse_capacity', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
    ],

];
