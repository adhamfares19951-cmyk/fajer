<?php

/*
| World map, regions, marches, energy, enemies, and shields (CLAUDE.md §11).
| All numbers are tunable.
*/

return [

    'size' => 500,
    'edge_margin' => 10,
    'centre_exclusion_radius' => 60,
    'placement_attempts' => 60,
    'kingdom_capacity' => 3000,
    'timezone' => 'Asia/Riyadh',

    // Lazy chunk viewport radius (radius 6 => 13x13 grid around center).
    'chunk_radius' => 6,
    'min_tiles_per_chunk' => 16,
    // Empty squares kept around every target and city, so their pictures do not cover each other.
    'target_spacing' => 1,
    'search_results_limit' => 10,
    'favorites_max' => 10,

    // Read-only difficulty thresholds for attack_pve march preview (ratio = your_power / recommended_power).
    'preview_difficulty' => [
        'easy_min_ratio' => 1.3,
        'even_min_ratio' => 0.8,
    ],

    // Emir Energy (الهمة) lazy regeneration (CLAUDE.md §9.1).
    'energy' => [
        'max' => 100,
        'regen_seconds' => 360, // +1 every 6 minutes = 10/hour
        'pve_attack_cost' => 10,
    ],

    // March rules.
    'march' => [
        'base_seconds_per_tile' => 4,
        'min_seconds' => 5,
        'load_per_troop' => 2.5,
        'presets_count' => 3,
        'march_cap_base' => 5000,
        'march_cap_per_drill_ground_level' => 3000,
        'pvp_max_palace_gap' => 5,
        'defense_line_base' => 150000,
        'defense_line_per_wall_level' => 20000,
        'pvp_loot_ratio' => 0.25,
        'pvp_max_loot_per_attack' => 25000,
        'warehouse_protected_base' => 1500,
        'warehouse_protected_per_level' => 1500,
        'slots_by_palace' => [
            1 => 1,
            5 => 2,
            10 => 3,
            15 => 4,
            20 => 5,
        ],
    ],

    // New player automatic protection.
    'newbie_shield' => [
        'hours' => 72,
        'drop_palace_level' => 6,
    ],

    // Shields (CLAUDE.md §10.6).
    'shields' => [
        '8h' => ['hours' => 8, 'gold' => 150],
        '24h' => ['hours' => 24, 'gold' => 350],
        '3d' => ['hours' => 72, 'gold' => 900],
    ],

    // Gold can buy a shield once per this many hours; items from the bag have no such limit.
    'shield_purchase_cooldown_hours' => 24,

    // Hostile acts that end your own shield (march purposes, plus scouting).
    // `rally` is ready for alliance rallies, which do not exist yet.
    'shield_broken_by' => ['attack_city', 'scout', 'rally'],

    'auto_shield_loss_ratio' => 0.40,
    'auto_shield_hours' => 8,

    // Resource nodes on the map.
    'resource_nodes' => [
        'wheat' => ['base_stock' => 1000],
        'wood' => ['base_stock' => 1000],
        'stone' => ['base_stock' => 800],
        'dinar' => ['base_stock' => 600],
        'iron' => ['base_stock' => 400],
    ],

    // Map enemies: generic bandits + the 7 themed enemies linked to the 7 Forge sets.
    'enemies' => [
        'bandits' => [
            'set' => null,
            'dinar_per_level' => 120,
            'xp_per_level' => 35,
            'gem_chance' => 35, // % chance to drop a grade-1 gem
            'troops_per_level' => 120,
        ],
        'mountain_raiders' => [
            'set' => 'murabitun',
            'dinar_per_level' => 100,
            'xp_per_level' => 40,
            'gem_chance' => 20,
            'troops_per_level' => 140,
        ],
        'border_riders' => [
            'set' => 'muwahhidun',
            'dinar_per_level' => 100,
            'xp_per_level' => 40,
            'gem_chance' => 20,
            'troops_per_level' => 140,
        ],
        'forest_bandits' => [
            'set' => 'thughur_archers',
            'dinar_per_level' => 100,
            'xp_per_level' => 40,
            'gem_chance' => 20,
            'troops_per_level' => 140,
        ],
        'coastal_pirates' => [
            'set' => 'fleet',
            'dinar_per_level' => 130,
            'xp_per_level' => 45,
            'gem_chance' => 25,
            'troops_per_level' => 150,
        ],
        'rebel_fortresses' => [
            'set' => 'caliphs_guard',
            'dinar_per_level' => 150,
            'xp_per_level' => 55,
            'gem_chance' => 35,
            'troops_per_level' => 180,
        ],
        'ruins_exploration' => [
            'set' => 'zahra_builders',
            'dinar_per_level' => 110,
            'xp_per_level' => 40,
            'gem_chance' => 20,
            'troops_per_level' => 130,
        ],
        'caravan_events' => [
            'set' => 'cordoba_scholars',
            'dinar_per_level' => 160,
            'xp_per_level' => 45,
            'gem_chance' => 25,
            'troops_per_level' => 130,
        ],
    ],

];
