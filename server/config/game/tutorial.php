<?php

/*
| Milestone 13 — Guided New-Player Tutorial (الشرح التفاعلي للاعب الجديد — CLAUDE.md §19c).
| First ~15 minutes onboarding: 6 server-verified steps, skippable at any time, with fair starter rewards.
*/

return [

    'skippable' => true,

    'steps' => [
        'welcome_palace' => [
            'order' => 1,
            'target_hint' => 'city',
            'reward' => ['wheat' => 500, 'wood' => 500],
        ],
        'train_first_troops' => [
            'order' => 2,
            'target_hint' => 'army',
            'reward' => ['wheat' => 400, 'wood' => 400, 'dinar' => 150],
        ],
        'build_warehouse' => [
            'order' => 3,
            'target_hint' => 'city',
            'reward' => ['wood' => 500, 'stone' => 300],
        ],
        'start_first_research' => [
            'order' => 4,
            'target_hint' => 'research',
            'reward' => ['dinar' => 300, 'gold' => 25],
        ],
        'recruit_first_hero' => [
            'order' => 5,
            'target_hint' => 'heroes',
            'reward' => ['dinar' => 400, 'gold' => 30],
        ],
        'first_world_march' => [
            'order' => 6,
            'target_hint' => 'map',
            'reward' => ['wheat' => 1000, 'wood' => 1000, 'gold' => 50],
        ],
    ],

    // Bonus granted automatically once all 6 steps are claimed.
    'completion_bonus' => [
        'gold' => 100,
        'dinar' => 500,
    ],

];
