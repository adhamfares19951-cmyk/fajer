<?php

/*
| Batch 11 — New-Player Onboarding (first 10–15 minutes + 3-day starter quests).
| All step order, beginner free speed-ups, nearby bandit camp, and 3-day starter
| quests are configured here (CLAUDE.md §0). Unlock levels in buildings.php remain untouched.
*/

return [

    'skippable' => true,

    // Beginner free speed-ups: finish early timers (<= 15 min) in seconds; expire after 7 days.
    'beginner_free_speedups' => [
        'count' => 5,
        'max_seconds' => 900, // 15 minutes
        'expires_days' => 7,
    ],

    // The very first pull of every city, on any banner, gives this hero: the same for everyone.
    // `affects_pity` false = the 40-pull legendary counter does not move.
    'guaranteed_hero' => [
        'hero_key' => 'yusuf_ibn_tashfin',
        'affects_pity' => false,
    ],

    // Easy Lv1 bandit camp spawned near every newly founded city (normal PvE rules, keeps shield).
    'nearby_bandit' => [
        'level' => 1,
        'min_dist' => 2,
        'max_dist' => 3,
    ],

    // 10 short, dead-end-free steps (~10–15 minutes).
    'steps' => [
        'upgrade_palace_2' => [
            'order' => 1,
            'target_hint' => 'palace',
            'reward' => ['wheat' => 500, 'wood' => 500],
        ],
        'build_warehouse' => [
            'order' => 2,
            'target_hint' => 'warehouse',
            'reward' => ['wood' => 500, 'stone' => 300],
        ],
        'train_first_troops' => [
            'order' => 3,
            'target' => 100,
            'target_hint' => 'army',
            'reward' => ['wheat' => 500, 'wood' => 400, 'dinar' => 150],
        ],
        'build_hero_hall' => [
            'order' => 4,
            'target_hint' => 'hero_hall',
            'reward' => ['wood' => 400, 'stone' => 300, 'dinar' => 200],
        ],
        'recruit_first_hero' => [
            'order' => 5,
            'target_hint' => 'heroes',
            'reward' => ['dinar' => 350, 'gold' => 25],
        ],
        'upgrade_palace_3' => [
            'order' => 6,
            'target_hint' => 'palace',
            'reward' => ['wheat' => 600, 'wood' => 600, 'stone' => 400],
        ],
        'first_research' => [
            'order' => 7,
            'target_hint' => 'research',
            'reward' => ['dinar' => 300, 'gold' => 25],
        ],
        'first_bandit_battle' => [
            'order' => 8,
            'target_hint' => 'map',
            'reward' => ['wheat' => 800, 'wood' => 800, 'gold' => 30],
        ],
        'open_mail' => [
            'order' => 9,
            'target_hint' => 'mail',
            'reward' => ['dinar' => 250, 'gold' => 20],
        ],
        'claim_daily_quest' => [
            'order' => 10,
            'target_hint' => 'tasks',
            'reward' => ['wheat' => 800, 'wood' => 800, 'gold' => 30],
        ],
    ],

    // Bonus granted automatically once all 10 steps are claimed.
    'completion_bonus' => [
        'gold' => 100,
        'dinar' => 500,
        'summon_seals' => 1,
    ],

    // 3-Day Starter Quests (مهام البداية — أول 3 أيام), unlocked by city age with a 7-day claim window.
    'starter_quests' => [
        'window_days' => 7,
        'items' => [
            // Day 1 (0h+)
            'd1_palace_3' => [
                'day' => 1,
                'target' => 3,
                'target_hint' => 'palace',
                'reward' => ['wheat' => 1200, 'wood' => 1200, 'stone' => 600],
            ],
            'd1_train_30' => [ // key kept from before Batch 21 (troops ×10) so claimed quests stay claimed
                'day' => 1,
                'target' => 300,
                'target_hint' => 'army',
                'reward' => ['wheat' => 1000, 'wood' => 800, 'dinar' => 250],
            ],
            'd1_gather_once' => [
                'day' => 1,
                'target' => 1,
                'target_hint' => 'map',
                'reward' => ['wheat' => 800, 'wood' => 800, 'gold' => 20],
            ],
            'd1_heroes_2' => [
                'day' => 1,
                'target' => 2,
                'target_hint' => 'heroes',
                'reward' => ['dinar' => 400, 'universal_shards' => 2],
            ],

            // Day 2 (24h+)
            'd2_palace_4' => [
                'day' => 2,
                'target' => 4,
                'target_hint' => 'palace',
                'reward' => ['wheat' => 1800, 'wood' => 1800, 'stone' => 1000],
            ],
            'd2_build_hospital' => [
                'day' => 2,
                'target' => 1,
                'target_hint' => 'hospital',
                'reward' => ['wheat' => 1200, 'wood' => 1000, 'dinar' => 300],
            ],
            'd2_join_or_create_alliance' => [
                'day' => 2,
                'target' => 1,
                'target_hint' => 'alliance',
                'reward' => ['dinar' => 500, 'gold' => 40],
            ],
            'd2_research_2' => [
                'day' => 2,
                'target' => 2,
                'target_hint' => 'research',
                'reward' => ['dinar' => 500, 'gold' => 30],
            ],

            // Day 3 (48h+)
            'd3_palace_5' => [
                'day' => 3,
                'target' => 5,
                'target_hint' => 'palace',
                'reward' => ['wheat' => 2500, 'wood' => 2500, 'stone' => 1500, 'gold' => 50],
            ],
            'd3_hero_level_5' => [
                'day' => 3,
                'target' => 5,
                'target_hint' => 'heroes',
                'reward' => ['dinar' => 700, 'universal_shards' => 3],
            ],
            'd3_win_pve_3' => [
                'day' => 3,
                'target' => 3,
                'target_hint' => 'map',
                'reward' => ['wheat' => 1500, 'dinar' => 600, 'summon_seals' => 1],
            ],
            'd3_power_1500' => [
                'day' => 3,
                'target' => 1500,
                'target_hint' => 'upgrade_any',
                'reward' => ['gold' => 80, 'summon_seals' => 2],
            ],
        ],
    ],

];
