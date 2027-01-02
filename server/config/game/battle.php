<?php

/*
| Battle simulator, formations, counter triangle, and loss rules (CLAUDE.md §10).
*/

return [

    'rounds' => 6,
    'round_factor' => 0.18,
    'rng_variance' => 0.05,        // ±5% per-round variance
    'battle_rng_variance' => 0.16, // ±16% battle momentum (one seeded roll per side per battle)
    'frontage_exponent' => 0.10,   // Limits extra-headcount Lanchester snowball so +10% troops ≈ +10% stats
    'hungry_attack_penalty' => 0.20,

    // Counter triangle: infantry > cavalry > archer > infantry.
    'counter_bonus' => 1.045,
    'counter_penalty' => 0.955,

    // Formation triangle: spearhead > skirmish > shield_wall > spearhead.
    'formation_counter_bonus' => 1.045,
    'formation_counter_penalty' => 0.955,
    'formation_beats' => [
        'spearhead' => 'skirmish',
        'skirmish' => 'shield_wall',
        'shield_wall' => 'spearhead',
    ],

    // Base stats per troop type at Tier 1 (multiplied by tier_stat_mult[tier]).
    'unit_stats' => [
        'infantry' => ['attack' => 12.0, 'defense' => 14.0, 'hp' => 23.8],
        'archer' => ['attack' => 15.2, 'defense' => 10.0, 'hp' => 19.7],
        'cavalry' => ['attack' => 13.5, 'defense' => 11.8, 'hp' => 21.8],
        'siege' => ['attack' => 16.5, 'defense' => 7.0, 'hp' => 15.0],
    ],

    // Siege Engine combat rules (Milestone 16 / 16b / 16c — CLAUDE.md §19c).
    // Stays outside the 3-way counter triangle; never alters counter_bonus, formation_beats, or tier_stat_mult.
    'siege' => [
        'bombard_rounds' => 2,              // Backline bombardment during rounds 1-2 while screened
        'bombard_attack_mult' => 1.24,      // Attack bonus in rounds 1-2 at optimal share
        'bombard_ramp_share' => 0.10,       // Smooth bombard ramp from 0% to 10% siege (no abrupt 0->5% jump)
        'backline_damage_mult' => 0.80,     // Reduced damage taken while siege share <= optimal_max_share
        'optimal_max_share' => 0.25,        // Peak effectiveness ceiling (20-25% siege)
        'mid_exposed_share' => 0.50,        // Gentle linear penalty from 25% to 50% siege (<= 6 pts per 5% step)
        'mid_exposure_factor' => 0.12,      // 12% of full exposure at 50% siege (~37% field win rate)
        'mid_exposure_curve' => 0.65,       // Concave ramp exponent (t^0.65) so 25%->50% win-rate drops evenly (~3.5-4 pts/step)
        'full_exposed_share' => 0.85,       // Full exposed penalty (x1.50 dmg / x0.72 atk) reached by 85% siege
        'exposed_damage_mult' => 1.50,      // x1.5 damage taken when fully exposed / frontline collapsed
        'exposed_attack_mult' => 0.72,      // Reduced efficiency when siege is fully exposed without frontline
        'wall_reduction_max' => 0.75,       // Reduces defender wall_bonus up to 75%
        'wall_reduction_full_share' => 0.20, // Siege share needed for full wall reduction
        'trap_reduction_max' => 0.50,       // Phase 2 trap hook (structured for future traps)
        'spearhead_vs_siege_bonus' => 0.25, // Small spearhead advantage against enemy siege (avg <= 65%)
        'defender_excludes_siege' => true,  // Defending siege (city or allied garrison) stays parked in Barracks (0 dead, 0 wounded)
    ],

    'tier_stat_mult' => [
        1 => 1.0,
        2 => 1.6,
        3 => 2.56,
        4 => 4.10,
        5 => 6.55,
    ],

    // Formations (free, chosen per march; effects stay within ±15%).
    'formations' => [
        'balanced' => [
            'infantry_defense' => 0.0,
            'archer_damage_taken' => 0.0,
            'cavalry_attack_r12' => 0.0,
            'cavalry_damage_taken' => 0.0,
            'damage_dealt' => 0.0,
            'damage_taken' => 0.0,
        ],
        'shield_wall' => [
            'infantry_defense' => 0.10,
            'archer_damage_taken' => -0.05,
            'cavalry_attack_r12' => 0.0,
            'cavalry_damage_taken' => 0.0,
            'damage_dealt' => -0.025,
            'damage_taken' => 0.0,
        ],
        'spearhead' => [
            'infantry_defense' => 0.0,
            'archer_damage_taken' => 0.0,
            'cavalry_attack_r12' => 0.14,
            'cavalry_damage_taken' => 0.04,
            'damage_dealt' => 0.02,
            'damage_taken' => 0.02,
        ],
        'skirmish' => [
            'infantry_defense' => 0.0,
            'archer_damage_taken' => 0.0,
            'cavalry_attack_r12' => 0.0,
            'cavalry_damage_taken' => 0.0,
            'damage_dealt' => -0.08,
            'damage_taken' => -0.08,
        ],
    ],

    // Loss rules (CLAUDE.md §10.4).
    'loss_rules' => [
        'pve' => ['attacker_dead' => 0.0, 'defender_dead' => 1.0],
        'pvp' => ['attacker_dead' => 0.30, 'defender_excess_dead' => 0.50],
        'kingdom_war' => ['attacker_dead' => 0.0, 'defender_dead' => 0.0],
    ],

    // What attacking a player's city costs the attacker (CityAssaultLosses, after the battle).
    'city_assault' => [
        'pursuit_gap_start' => 1.25, // the defender is this much stronger: the chase begins
        'pursuit_gap_full' => 3.0,   // and here nobody gets home
        'wall_dead_max' => 0.20,     // a full wall adds this to the dead share of the losses
        'wall_full_bonus' => 0.50,   // wall level 25
        'gap_dead_max' => 0.50,      // a full chase adds this, so 0.30 + 0.20 + 0.50 = all dead
    ],

    // Practice PvE presets (usable from the simulator before the world map is added).
    'practice_presets' => [
        'bandits_1' => [
            'xp_reward' => 40,
            'formation' => 'skirmish',
            'troops' => [
                ['type' => 'infantry', 'tier' => 1, 'count' => 150],
                ['type' => 'archer', 'tier' => 1, 'count' => 100],
            ],
        ],
        'bandits_5' => [
            'xp_reward' => 110,
            'formation' => 'shield_wall',
            'troops' => [
                ['type' => 'infantry', 'tier' => 1, 'count' => 500],
                ['type' => 'archer', 'tier' => 1, 'count' => 350],
                ['type' => 'cavalry', 'tier' => 1, 'count' => 250],
            ],
        ],
        'bandits_10' => [
            'xp_reward' => 240,
            'formation' => 'spearhead',
            'troops' => [
                ['type' => 'infantry', 'tier' => 2, 'count' => 700],
                ['type' => 'archer', 'tier' => 2, 'count' => 500],
                ['type' => 'cavalry', 'tier' => 2, 'count' => 600],
            ],
        ],
    ],

];
