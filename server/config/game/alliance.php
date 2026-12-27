<?php

/*
| Alliance configuration (CLAUDE.md §13).
| Creation costs dinar (never gold); Alliance Shop uses honor points only (never gold).
*/

return [

    'create_cost_dinar' => 500,
    'tag_length' => 3,
    'max_members' => 50,
    'leader_inactive_days' => 7,
    'rejoin_cooldown_hours' => 24,
    'reinforcement_capacity_per_embassy_level' => 2000,

    'emblems' => [
        'crescent',
        'falcon',
        'castle',
        'sword',
        'palm',
        'star',
    ],

    'join_modes' => ['open', 'approval'],

    // Help rules: -1% of original duration or 60s (larger), max 10 helps per timer, daily honor cap 500.
    'help' => [
        'max_per_action' => 10,
        'percent' => 0.01,
        'min_seconds' => 60,
        'honor_reward' => 25,
        'daily_honor_cap' => 500,
        'eligible_types' => ['building_upgrade', 'research', 'troop_heal', 'forge_craft'],
    ],

    // Donations & Alliance Tech (bonuses flow through BonusResolver under 'alliance' cap 10%).
    'daily_donations_cap' => 10,
    'tech_xp_base' => 500,
    'tech_xp_growth' => 1.6,

    'donations' => [
        'wheat' => ['amount' => 500, 'xp' => 100, 'honor' => 50],
        'wood' => ['amount' => 500, 'xp' => 100, 'honor' => 50],
        'stone' => ['amount' => 400, 'xp' => 120, 'honor' => 60],
        'dinar' => ['amount' => 300, 'xp' => 150, 'honor' => 80],
    ],

    'techs' => [
        'collective_builders' => [
            'max_level' => 5,
            'effects' => ['construction_speed' => 0.02],
        ],
        'scholars_guild' => [
            'max_level' => 5,
            'effects' => ['research_speed' => 0.02],
        ],
        'brotherhood_steel' => [
            'max_level' => 5,
            'effects' => ['all_attack' => 0.015],
        ],
        'united_granaries' => [
            'max_level' => 5,
            'effects' => [
                'wheat_production' => 0.02,
                'wood_production' => 0.02,
                'stone_production' => 0.02,
                'dinar_production' => 0.02,
            ],
        ],
    ],

    // Alliance shop — honor points only (never gold).
    'shop' => [
        'shield_8h' => [
            'honor' => 400,
            'reward_type' => 'shield',
            'hours' => 8,
        ],
        'material_chest' => [
            'honor' => 300,
            'reward_type' => 'materials',
            'count' => 3,
        ],
        'gem_pouch' => [
            'honor' => 350,
            'reward_type' => 'gem',
            'grade' => 1,
        ],
        'universal_shard' => [
            'honor' => 500,
            'reward_type' => 'universal_shard',
            'count' => 1,
            'weekly_cap' => 5,
        ],
        'summon_seal' => [
            'honor' => 400,
            'reward_type' => 'summon_seal',
            'count' => 1,
            'weekly_cap' => 2,
        ],
        'wheat_crate' => [
            'honor' => 200,
            'reward_type' => 'resource',
            'resource' => 'wheat',
            'amount' => 2500,
        ],
        'dinar_pouch' => [
            'honor' => 250,
            'reward_type' => 'resource',
            'resource' => 'dinar',
            'amount' => 1500,
        ],
    ],

];
