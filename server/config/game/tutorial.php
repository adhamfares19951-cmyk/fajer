<?php

/*
| Milestone 13 / Batch 11 — Guided New-Player Onboarding (تجربة اللاعب الجديد).
| 10 server-verified steps across the first 3 days, skippable with confirmation,
| resumable from Settings, with fair starter rewards and zero pay-to-win.
*/

return [

    'skippable' => true,

    // Guaranteed rare combat hero (same rule for every player, does NOT affect gacha pity).
    'guaranteed_hero' => [
        'hero_key' => 'yusuf_ibn_tashfin',
        'rarity' => 'rare',
        'scope' => 'march',
        'affects_pity' => false,
    ],

    // Nearby level-1 bandit camp hint for the player's first battle (no 0%-death exception).
    'first_battle_camp' => [
        'type' => 'bandit_camp',
        'level' => 1,
        'max_distance' => 3,
    ],

    // 5 starter speedups, each up to 15 minutes (900s), expiring after 7 days.
    'starter_speedups' => [
        'count' => 5,
        'max_seconds' => 900,
        'expires_after_days' => 7,
    ],

    // First 3 days milestones (Day 2: join or create an alliance).
    'days' => [
        1 => ['tasks' => ['welcome_palace', 'train_first_troops', 'build_warehouse', 'upgrade_palace_3']],
        2 => ['tasks' => ['day2_alliance', 'start_first_research', 'recruit_first_hero']],
        3 => ['tasks' => ['first_world_march', 'day1_check', 'day3_growth']],
    ],

    'steps' => [
        'welcome_palace' => [
            'order' => 1,
            'day' => 1,
            'target_hint' => 'city',
            'reward' => ['wheat' => 500, 'wood' => 500],
        ],
        'train_first_troops' => [
            'order' => 2,
            'day' => 1,
            'target_hint' => 'army',
            'reward' => ['wheat' => 400, 'wood' => 400, 'dinar' => 150],
        ],
        'build_warehouse' => [
            'order' => 3,
            'day' => 1,
            'target_hint' => 'city',
            'reward' => ['wood' => 500, 'stone' => 300],
        ],
        // House of Wisdom requires Palace 3, so this step precedes research.
        'upgrade_palace_3' => [
            'order' => 4,
            'day' => 1,
            'target_hint' => 'city',
            'reward' => ['wheat' => 600, 'wood' => 600, 'stone' => 400],
        ],
        'start_first_research' => [
            'order' => 5,
            'day' => 2,
            'target_hint' => 'research',
            'reward' => ['dinar' => 300, 'gold' => 25],
        ],
        'recruit_first_hero' => [
            'order' => 6,
            'day' => 2,
            'target_hint' => 'heroes',
            'reward' => ['dinar' => 400, 'gold' => 30],
        ],
        'first_world_march' => [
            'order' => 7,
            'day' => 3,
            'target_hint' => 'map',
            'reward' => ['wheat' => 1000, 'wood' => 1000, 'gold' => 50],
        ],
        'day1_check' => [
            'order' => 8,
            'day' => 1,
            'target_hint' => 'city',
            'reward' => ['wheat' => 500, 'stone' => 500],
        ],
        'day2_alliance' => [
            'order' => 9,
            'day' => 2,
            'target_hint' => 'alliance',
            'reward' => ['dinar' => 500, 'gold' => 40],
        ],
        'day3_growth' => [
            'order' => 10,
            'day' => 3,
            'target_hint' => 'army',
            'reward' => ['wheat' => 1200, 'wood' => 1200, 'gold' => 60],
        ],
    ],

    // Bonus granted automatically once all 10 steps are claimed.
    'completion_bonus' => [
        'gold' => 100,
        'dinar' => 500,
    ],

];
