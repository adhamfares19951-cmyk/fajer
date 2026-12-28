<?php

/*
| Milestone 11 — Pets & Daily Hunt (الحيوانات والصيد اليومي — CLAUDE.md §12 & §19c).
| All game numbers live here; never hardcode them in services or controllers.
*/

return [

    // Minimum Mews (دار الصقور) building level required to use Pets & Daily Hunt.
    // Building `mews` itself unlocks at Palace level 8 (config/game/buildings.php).
    'mews_required_level' => 1,

    // Pet progression bounds.
    'max_level' => 60,
    'starting_free_pet' => 'saker_falcon',
    'recruit_shards' => 10,

    // Food cost to level up from level L to L+1: base + (L - 1) * step.
    'food_cost_base' => 10,
    'food_cost_step' => 5,

    // Andalusian pets (CLAUDE.md §12.2).
    // Only ONE pet is active at a time; BonusResolver enforces the 10% `pets` cap per stat.
    'pets' => [
        'saker_falcon' => [
            'stat' => 'scouting_speed',
            'per_level' => 0.001, // +6.0% at lv60
            'reveals_formation_level' => 10,
            'skills' => [
                10 => ['key' => 'keen_eye', 'stat' => 'scouting_speed', 'bonus' => 0.010],
                30 => ['key' => 'sky_dive', 'stat' => 'march_speed', 'bonus' => 0.015],
                60 => ['key' => 'andalus_wing', 'stat' => 'scouting_speed', 'bonus' => 0.030],
            ],
        ],
        'arabian_horse' => [
            'stat' => 'march_speed',
            'per_level' => 0.001,
            'skills' => [
                10 => ['key' => 'swift_stride', 'stat' => 'march_speed', 'bonus' => 0.010],
                30 => ['key' => 'desert_endurance', 'stat' => 'gather_speed', 'bonus' => 0.015],
                60 => ['key' => 'noble_charge', 'stat' => 'march_speed', 'bonus' => 0.030],
            ],
        ],
        'saluki' => [
            'stat' => 'gather_speed',
            'per_level' => 0.001,
            'skills' => [
                10 => ['key' => 'keen_scent', 'stat' => 'gather_speed', 'bonus' => 0.010],
                30 => ['key' => 'pack_runner', 'stat' => 'march_speed', 'bonus' => 0.015],
                60 => ['key' => 'golden_hound', 'stat' => 'gather_speed', 'bonus' => 0.030],
            ],
        ],
        'andalusian_lynx' => [
            'stat' => 'cavalry_attack',
            'per_level' => 0.001,
            'skills' => [
                10 => ['key' => 'silent_stalk', 'stat' => 'cavalry_attack', 'bonus' => 0.010],
                30 => ['key' => 'mountain_fang', 'stat' => 'all_attack', 'bonus' => 0.015],
                60 => ['key' => 'sierra_predator', 'stat' => 'cavalry_attack', 'bonus' => 0.030],
            ],
        ],
        'desert_eagle' => [
            'stat' => 'archer_attack',
            'per_level' => 0.001,
            'skills' => [
                10 => ['key' => 'high_sight', 'stat' => 'archer_attack', 'bonus' => 0.010],
                30 => ['key' => 'wind_talon', 'stat' => 'all_attack', 'bonus' => 0.015],
                60 => ['key' => 'lord_of_skies', 'stat' => 'archer_attack', 'bonus' => 0.030],
            ],
        ],
    ],

    // Daily Hunt (CLAUDE.md §12.1 & §19c).
    // Uses its own daily arrows counter resetting at 00:00 in kingdom timezone — NEVER Energy or Stamina.
    'hunt' => [
        'daily_arrows' => 20, // Tunable (CLAUDE.md §12.1)
        'max_targets_per_run' => 10,
        'bullseye_ratio' => 0.30,      // Inner 30% of the target window counts as a bullseye
        'bullseye_multiplier' => 1.5,  // 1.5x points on bullseye
        'points_per_food' => 5,        // floor(points / 5) pet food per run (min 1 on any hit)
        'points_per_token' => 4,       // floor(points / 4) hunt tokens per run (min 1 on any hit)
        'rare_shard_drop_chance' => 0.35, // Chance for a bonus pet shard when hitting white_oryx
        'bullseye_gem_threshold' => 3, // >= 3 bullseyes in a single run grants 1 grade-1 gem

        // Plausibility check of the tap timings (CLAUDE.md §3.6). A suspicious run is logged in
        // the anti-cheat audit log for a human to review and gets only the smallest reward.
        'plausibility' => [
            'min_reaction_ms' => 150,   // faster than this after the animal appears is not a human reaction
            'max_early_taps' => 1,      // one lucky early tap is fine, more is suspicious
            'perfect_ratio' => 0.02,    // tap within 2% of the exact centre (about 14–22 ms)
            'max_perfect_share' => 0.8, // more hits than this share being that exact is suspicious
            'min_hits_to_judge' => 6,   // too few hits say nothing about accuracy
            'suspicious_reward' => ['points' => 1, 'pet_food' => 1, 'hunt_tokens' => 1],
        ],

        'animals' => [
            'hare' => [
                'points' => 10,
                'weight' => 3200,
                'duration_ms' => 2200,
                'rare' => false,
            ],
            'partridge' => [
                'points' => 15,
                'weight' => 2800,
                'duration_ms' => 1900,
                'rare' => false,
            ],
            'gazelle' => [
                'points' => 25,
                'weight' => 2200,
                'duration_ms' => 1650,
                'rare' => false,
            ],
            'boar' => [
                'points' => 30,
                'weight' => 1300,
                'duration_ms' => 1800,
                'rare' => false,
            ],
            'white_oryx' => [
                'points' => 60,
                'weight' => 500,
                'duration_ms' => 1400,
                'rare' => true,
            ],
        ],
    ],

    // Hunt Shop — spent exclusively with Hunt Tokens (never gold).
    'shop' => [
        'pet_food_pack' => [
            'cost_tokens' => 20,
            'reward' => ['pet_food' => 30],
        ],
        'shard_arabian_horse' => [
            'cost_tokens' => 35,
            'reward' => ['pet_shard' => ['key' => 'arabian_horse', 'qty' => 2]],
        ],
        'shard_saluki' => [
            'cost_tokens' => 35,
            'reward' => ['pet_shard' => ['key' => 'saluki', 'qty' => 2]],
        ],
        'shard_andalusian_lynx' => [
            'cost_tokens' => 45,
            'reward' => ['pet_shard' => ['key' => 'andalusian_lynx', 'qty' => 2]],
        ],
        'shard_desert_eagle' => [
            'cost_tokens' => 45,
            'reward' => ['pet_shard' => ['key' => 'desert_eagle', 'qty' => 2]],
        ],
        'gem_chest' => [
            'cost_tokens' => 60,
            'reward' => ['gem_grade1' => 1],
        ],
        'summon_seal_pack' => [
            'cost_tokens' => 50,
            'reward' => ['summon_seals' => 1],
        ],
    ],

];
