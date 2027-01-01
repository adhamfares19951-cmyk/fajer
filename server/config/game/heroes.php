<?php

/*
| Historical Andalusian Heroes & Hero Hall (CLAUDE.md §8 & §19c Milestone 17).
| 20 Army Heroes (5 per troop type: 1 Legendary, 2 Rare, 2 Common) + 6 City Heroes = 26 total.
| Equal-rarity army heroes stay within ±3% power parity across all 4 troop types.
| All numbers, odds, shard costs, and skill bonuses live here.
*/

return [

    'max_level' => 100,
    // Level cap per Hero Hall level (night 2, stage 3): fast at the start, slower after.
    'level_cap_by_hall' => [
        1 => 5, 2 => 10, 3 => 15, 4 => 20, 5 => 25, 6 => 30, 7 => 35, 8 => 40, 9 => 45, 10 => 50,
        11 => 53, 12 => 57, 13 => 60, 14 => 63, 15 => 67, 16 => 70, 17 => 73, 18 => 77, 19 => 80, 20 => 83,
        21 => 87, 22 => 90, 23 => 93, 24 => 97, 25 => 100,
    ],
    'level_growth' => 1.96 / 99,

    // Starting summon seals granted to a new city (non-monetized hero summon currency).
    'starting_summon_seals' => 5,

    // Universal shards granted to a new city (1 universal = 1 shard for any hero).
    'starting_universal_shards' => 10,

    // Weekly cap on converting universal shards into Legendary heroes (resets Monday 00:00 kingdom TZ).
    // Keeps F2P Legendary ★5 pace within ±15% of pre-M17 baseline while Common/Rare stay uncapped.
    'legendary_universal_weekly_cap' => 10,

    // Featured legendary hero with boosted weight on the advanced banner.
    'hero_of_the_month' => 'tariq_ibn_ziyad',
    'hero_of_the_month_weight' => 3,

    // Level-up cost in dinars: base * growth^(toLevel - 2)
    'level_up_dinar_base' => 150,
    'level_up_dinar_growth' => 1.10,

    'star_mult' => [
        1 => 1.00,
        2 => 1.15,
        3 => 1.32,
        4 => 1.52,
        5 => 1.75,
    ],

    // Duplicate shard yields tuned in Milestone 17 (C: 5->8, R: 10->14, L: 15) alongside free daily
    // universal shards so F2P time-to-★5 does not increase by >25% across the 26-hero roster.
    'rarities' => [
        'common' => [
            'base_stat' => 100,
            'duplicate_shards' => 8,
            'recruit_shards' => 10,
            'star_shards' => [2 => 10, 3 => 15, 4 => 25, 5 => 30], // total 90
        ],
        'rare' => [
            'base_stat' => 130,
            'duplicate_shards' => 14,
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
            'odds' => ['common' => 7500, 'rare' => 2200, 'legendary' => 300],
        ],
        'advanced' => [
            'seal_cost' => 5,
            'free_cooldown_hours' => 72,
            'pity_threshold' => 40,
            'odds' => ['common' => 4500, 'rare' => 4500, 'legendary' => 1000],
        ],
    ],

    'roster' => [

        // =====================================================================
        // INFANTRY ARMY HEROES (5: 1 Legendary, 2 Rare, 2 Common)
        // =====================================================================
        'tariq_ibn_ziyad' => [
            'rarity' => 'legendary',
            'troop_type' => 'infantry',
            'specialty' => 'infantry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.15, 'defense' => 0.95, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'burn_the_ships', 'stat' => 'infantry_attack', 'base' => 0.10, 'per_star' => 0.02],
                3 => ['key' => 'jabal_tariq', 'stat' => 'all_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'conqueror_andalus', 'stat' => 'all_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'yusuf_ibn_tashfin' => [
            'rarity' => 'rare',
            'troop_type' => 'infantry',
            'specialty' => 'infantry_defense',
            'scope' => 'march',
            'weights' => ['attack' => 0.95, 'defense' => 1.15, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'zallaqa_shield', 'stat' => 'infantry_defense', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'desert_resolve', 'stat' => 'wall_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'iron_discipline', 'stat' => 'all_defense', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'al_samh_ibn_malik' => [
            'rarity' => 'rare',
            'troop_type' => 'infantry',
            'specialty' => 'infantry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.08, 'defense' => 1.02, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'cordoba_bridge', 'stat' => 'infantry_attack', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'northern_march', 'stat' => 'infantry_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'khawlani_order', 'stat' => 'all_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'standard_bearer' => [
            'rarity' => 'common',
            'troop_type' => 'infantry',
            'specialty' => 'infantry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.08, 'defense' => 1.02, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'hold_the_line', 'stat' => 'infantry_attack', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'banner_resolve', 'stat' => 'infantry_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'steadfast_rank', 'stat' => 'infantry_attack', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],
        'frontier_guard_sheikh' => [
            'rarity' => 'common',
            'troop_type' => 'infantry',
            'specialty' => 'infantry_defense',
            'scope' => 'march',
            'weights' => ['attack' => 0.98, 'defense' => 1.12, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'fortress_watch', 'stat' => 'infantry_defense', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'gate_defense', 'stat' => 'wall_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'border_veteran', 'stat' => 'infantry_defense', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],

        // =====================================================================
        // CAVALRY ARMY HEROES (5: 1 Legendary, 2 Rare, 2 Common)
        // =====================================================================
        'al_mansur' => [
            'rarity' => 'legendary',
            'troop_type' => 'cavalry',
            'specialty' => 'cavalry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.18, 'defense' => 0.92, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'summer_campaign', 'stat' => 'cavalry_attack', 'base' => 0.10, 'per_star' => 0.02],
                3 => ['key' => 'unbroken_charge', 'stat' => 'all_attack', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'victorious_standard', 'stat' => 'cavalry_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'abd_al_rahman_al_ghafiqi' => [
            'rarity' => 'rare',
            'troop_type' => 'cavalry',
            'specialty' => 'cavalry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.12, 'defense' => 0.98, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'pyrenees_charge', 'stat' => 'cavalry_attack', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'united_banners', 'stat' => 'all_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'swift_pursuit', 'stat' => 'cavalry_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'ghalib_al_nasiri' => [
            'rarity' => 'rare',
            'troop_type' => 'cavalry',
            'specialty' => 'cavalry_defense',
            'scope' => 'march',
            'weights' => ['attack' => 1.00, 'defense' => 1.10, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'medinaceli_guard', 'stat' => 'cavalry_defense', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'frontier_patrol', 'stat' => 'cavalry_attack', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'middle_march_shield', 'stat' => 'all_defense', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'tarif_ibn_malik' => [
            'rarity' => 'common',
            'troop_type' => 'cavalry',
            'specialty' => 'cavalry_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.10, 'defense' => 1.00, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'tarifa_landing', 'stat' => 'cavalry_attack', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'swift_scouts', 'stat' => 'cavalry_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'vanguard_raid', 'stat' => 'cavalry_attack', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],
        'desert_rider' => [
            'rarity' => 'common',
            'troop_type' => 'cavalry',
            'specialty' => 'cavalry_defense',
            'scope' => 'march',
            'weights' => ['attack' => 1.02, 'defense' => 1.08, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'hit_and_run', 'stat' => 'cavalry_defense', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'flank_strike', 'stat' => 'cavalry_attack', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'nomad_endurance', 'stat' => 'cavalry_defense', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],

        // =====================================================================
        // ARCHER ARMY HEROES (5: 1 Legendary, 2 Rare, 2 Common)
        // =====================================================================
        'yaqub_al_mansur_muwahhidi' => [
            'rarity' => 'legendary',
            'troop_type' => 'archer',
            'specialty' => 'archer_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.16, 'defense' => 0.94, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'battle_of_alarcos', 'stat' => 'archer_attack', 'base' => 0.10, 'per_star' => 0.02],
                3 => ['key' => 'muwahhid_volley', 'stat' => 'all_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'caliph_precision', 'stat' => 'archer_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'granada_archer_captain' => [
            'rarity' => 'rare',
            'troop_type' => 'archer',
            'specialty' => 'archer_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.12, 'defense' => 0.98, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'alpujarras_bow', 'stat' => 'archer_attack', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'highland_volley', 'stat' => 'archer_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'granada_marksmen', 'stat' => 'all_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'fleet_archer' => [
            'rarity' => 'rare',
            'troop_type' => 'archer',
            'specialty' => 'archer_defense',
            'scope' => 'march',
            'weights' => ['attack' => 1.02, 'defense' => 1.08, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'sea_volley', 'stat' => 'archer_defense', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'galley_discipline', 'stat' => 'archer_attack', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'mediterranean_watch', 'stat' => 'all_defense', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'archer_captain' => [
            'rarity' => 'common',
            'troop_type' => 'archer',
            'specialty' => 'archer_defense',
            'scope' => 'march',
            'weights' => ['attack' => 1.05, 'defense' => 1.05, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'volley_fire', 'stat' => 'archer_attack', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'tower_watch', 'stat' => 'wall_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'keen_eyes', 'stat' => 'archer_attack', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],
        'mountain_hunter' => [
            'rarity' => 'common',
            'troop_type' => 'archer',
            'specialty' => 'archer_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.10, 'defense' => 1.00, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'sierra_ambush', 'stat' => 'archer_attack', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'ridge_cover', 'stat' => 'archer_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'sure_shot', 'stat' => 'archer_attack', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],

        // =====================================================================
        // SIEGE ARMY HEROES (5: 1 Legendary, 2 Rare, 2 Common — siege stats ONLY)
        // =====================================================================
        'abd_al_mumin_ibn_ali' => [
            'rarity' => 'legendary',
            'troop_type' => 'siege',
            'specialty' => 'siege_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.18, 'defense' => 0.92, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'marrakesh_siege', 'stat' => 'siege_attack', 'base' => 0.10, 'per_star' => 0.02],
                3 => ['key' => 'almohad_engines', 'stat' => 'siege_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'wall_shatterer', 'stat' => 'siege_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'siege_master' => [
            'rarity' => 'rare',
            'troop_type' => 'siege',
            'specialty' => 'siege_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.14, 'defense' => 0.96, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'calculated_arc', 'stat' => 'siege_attack', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'bastion_breach', 'stat' => 'siege_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'master_engineer', 'stat' => 'siege_attack', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'mangonel_sheikh' => [
            'rarity' => 'rare',
            'troop_type' => 'siege',
            'specialty' => 'siege_defense',
            'scope' => 'march',
            'weights' => ['attack' => 1.06, 'defense' => 1.04, 'leadership' => 1.05],
            'skills' => [
                1 => ['key' => 'heavy_counterweight', 'stat' => 'siege_defense', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'opening_barrage', 'stat' => 'siege_attack', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'steady_crews', 'stat' => 'siege_defense', 'base' => 0.05, 'per_star' => 0.0],
            ],
        ],
        'ram_crew_chief' => [
            'rarity' => 'common',
            'troop_type' => 'siege',
            'specialty' => 'siege_attack',
            'scope' => 'march',
            'weights' => ['attack' => 1.10, 'defense' => 1.00, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'iron_ram', 'stat' => 'siege_attack', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'shielded_approach', 'stat' => 'siege_defense', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'gate_breaker', 'stat' => 'siege_attack', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],
        'tower_builder' => [
            'rarity' => 'common',
            'troop_type' => 'siege',
            'specialty' => 'siege_defense',
            'scope' => 'march',
            'weights' => ['attack' => 1.02, 'defense' => 1.08, 'leadership' => 0.95],
            'skills' => [
                1 => ['key' => 'timber_plating', 'stat' => 'siege_defense', 'base' => 0.06, 'per_star' => 0.01],
                3 => ['key' => 'assault_bridge', 'stat' => 'siege_attack', 'base' => 0.06, 'per_star' => 0.01],
                5 => ['key' => 'field_carpenter', 'stat' => 'siege_defense', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],

        // =====================================================================
        // CITY HEROES (6: scope = city)
        // =====================================================================
        'abd_al_rahman_i' => [
            'rarity' => 'legendary',
            'troop_type' => 'city',
            'specialty' => 'all_command',
            'scope' => 'city',
            'weights' => ['attack' => 1.05, 'defense' => 1.05, 'leadership' => 1.15],
            'skills' => [
                1 => ['key' => 'falcon_of_quraysh', 'stat' => 'all_attack', 'base' => 0.07, 'per_star' => 0.015],
                3 => ['key' => 'emirate_banner', 'stat' => 'all_defense', 'base' => 0.07, 'per_star' => 0.01],
                5 => ['key' => 'cordoba_legacy', 'stat' => 'all_attack', 'base' => 0.06, 'per_star' => 0.0],
            ],
        ],
        'musa_ibn_nusayr' => [
            'rarity' => 'rare',
            'troop_type' => 'city',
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
            'troop_type' => 'city',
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
            'troop_type' => 'city',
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
            'troop_type' => 'city',
            'specialty' => 'economy',
            'scope' => 'city',
            'weights' => ['attack' => 0.85, 'defense' => 0.95, 'leadership' => 1.10],
            'skills' => [
                1 => ['key' => 'cordoba_court', 'stat' => 'dinar_production', 'base' => 0.05, 'per_star' => 0.01],
                3 => ['key' => 'andalusian_harvest', 'stat' => 'wheat_production', 'base' => 0.05, 'per_star' => 0.01],
                5 => ['key' => 'patron_of_arts', 'stat' => 'dinar_production', 'base' => 0.04, 'per_star' => 0.0],
            ],
        ],
        'caravan_sheikh' => [
            'rarity' => 'common',
            'troop_type' => 'city',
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
