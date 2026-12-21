<?php

/*
| Emir Skill Tree (مهارات الأمير) — CLAUDE.md §9.9.
| 1 skill point per Emir level; stages I, II, III; free weekly reset.
*/

return [

    'free_reset_days' => 7,
    'early_reset_gold' => 200,

    // Points required in previous stages to unlock each stage.
    'stage_requirements' => [
        1 => 0,
        2 => 5,
        3 => 10,
    ],

    // Passive nodes (contributed via BonusResolver::emirSkillBonuses, capped at 15%).
    'passive_nodes' => [
        'emir_construction' => [
            'stage' => 1,
            'max' => 5,
            'stat' => 'construction_speed',
            'per_level' => 0.02,
        ],
        'emir_research' => [
            'stage' => 1,
            'max' => 5,
            'stat' => 'research_speed',
            'per_level' => 0.02,
        ],
        'emir_infantry' => [
            'stage' => 1,
            'max' => 5,
            'stat' => 'infantry_attack',
            'per_level' => 0.02,
        ],
        'emir_training' => [
            'stage' => 2,
            'max' => 5,
            'stat' => 'training_speed',
            'per_level' => 0.02,
        ],
        'emir_cavalry' => [
            'stage' => 2,
            'max' => 5,
            'stat' => 'cavalry_attack',
            'per_level' => 0.02,
        ],
        'emir_archer' => [
            'stage' => 2,
            'max' => 5,
            'stat' => 'archer_attack',
            'per_level' => 0.02,
        ],
        'emir_all_attack' => [
            'stage' => 3,
            'max' => 4,
            'stat' => 'all_attack',
            'per_level' => 0.025,
        ],
        'emir_all_defense' => [
            'stage' => 3,
            'max' => 4,
            'stat' => 'all_defense',
            'per_level' => 0.025,
        ],
        'emir_economy' => [
            'stage' => 3,
            'max' => 4,
            'stat' => 'wheat_production',
            'per_level' => 0.03,
        ],
    ],

    // Active skills (cooldown 24h; timed buffs flow through BonusResolver::buffBonuses, capped at 20%).
    'active_skills' => [
        'al_nafir' => [
            'stage' => 1,
            'cooldown_hours' => 24,
            'duration_seconds' => 3600,
            'buff' => ['all_attack' => 0.05],
        ],
        'bayt_al_mal' => [
            'stage' => 2,
            'cooldown_hours' => 24,
            'instant_resources' => ['wheat' => 1000, 'wood' => 1000, 'stone' => 500, 'dinar' => 400],
        ],
        'master_artisan' => [
            'stage' => 3,
            'cooldown_hours' => 24,
            'duration_seconds' => 3600,
            'buff' => ['forge_speed' => 0.15],
        ],
    ],

];
