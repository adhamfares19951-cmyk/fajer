<?php

/*
| Troops, barracks and hospital (CLAUDE.md §6). All numbers are tunable.
| Batch 21 (troops ×10): counts are ten times larger and every per-soldier value (cost, seconds,
| power, upkeep, load) is ten times smaller, so an army of the same strength costs the same.
| Per-soldier values may be fractions: totals are computed on the whole batch, then rounded.
*/

return [

    'types' => [
        'infantry' => [
            'camp' => 'infantry_camp',
            'beats' => 'cavalry',
            'weak_to' => 'archer',
            'base_cost' => ['wheat' => 5, 'wood' => 4, 'stone' => 0, 'dinar' => 0],
        ],
        'archer' => [
            'camp' => 'archery_camp',
            'beats' => 'infantry',
            'weak_to' => 'cavalry',
            'base_cost' => ['wheat' => 4, 'wood' => 5, 'stone' => 0, 'dinar' => 0],
        ],
        'cavalry' => [
            'camp' => 'cavalry_camp',
            'beats' => 'archer',
            'weak_to' => 'infantry',
            'base_cost' => ['wheat' => 6, 'wood' => 3.5, 'stone' => 0, 'dinar' => 0],
        ],
        // 4th troop type: Siege Engines (outside 3-way counter triangle; unlocked via siege_engineering Lv1).
        // Repair uses wood & stone instead of wheat via the same hospital capacity & queue.
        'siege' => [
            'camp' => 'siege_workshop',
            'beats' => null,
            'weak_to' => null,
            'is_machine' => true,
            'base_cost' => ['wheat' => 0, 'wood' => 8.5, 'stone' => 7.5, 'dinar' => 3.5],
            'repair_cost_base' => ['wheat' => 0, 'wood' => 8.5, 'stone' => 7.5, 'dinar' => 0],
            'upkeep_mult' => 0.0,
            'load_mult' => 1.8,
            'march_slow_max' => 0.28, // 25-30% march slowdown proportional to siege share
            'requires_research' => ['siege_engineering' => 1],
            'tier_names' => [
                1 => 'battering_ram',
                2 => 'arrada',
                3 => 'light_mangonel',
                4 => 'heavy_mangonel',
                5 => 'siege_tower',
            ],
        ],
    ],

    // Tier definitions (CLAUDE.md §6.2–6.3; Batch 23: seconds scaled ×2.2 for 4 parallel camps -> ~1.82x net growth).
    'tiers' => [
        1 => ['camp_level' => 1, 'cost_mult' => 1.0, 'seconds' => 2.6, 'power' => 0.1, 'upkeep' => 0.02],
        2 => ['camp_level' => 5, 'cost_mult' => 2.2, 'seconds' => 4.8, 'power' => 0.2, 'upkeep' => 0.04],
        3 => ['camp_level' => 10, 'cost_mult' => 4.8, 'seconds' => 8.8, 'power' => 0.4, 'upkeep' => 0.06],
        4 => ['camp_level' => 16, 'cost_mult' => 10.6, 'seconds' => 15.8, 'power' => 0.8, 'upkeep' => 0.07],
        5 => ['camp_level' => 22, 'cost_mult' => 23.3, 'seconds' => 28.6, 'power' => 1.6, 'upkeep' => 0.08],
    ],

    // Batch cap per camp = batch_base + batch_per_camp_level * camp_level.
    'batch_base' => 1000,
    'batch_per_camp_level' => 400,

    // Each camp grants +1% training speed per level to its OWN troop type only (max +25% at Lv25).
    // Routed through BonusResolver under caps.php; zero combat stats.
    'camp_training_speed_per_level' => 0.01,

    // Troop promotion (upgrade lower tier -> higher unlocked tier):
    // cost = cost(to) - cost(from); time = (seconds(to) - seconds(from)) * upgrade_time_factor.
    // Must stay >= 1.0: below it, training T1 and promoting beats training the high tier directly.
    'upgrade_time_factor' => 1.0,

    // Queues: 4 parallel training queues (1 per camp), 1 hospital queue.
    'training_queues' => 4,
    'healing_queues' => 1,

    // Hospital capacity = hospital_base + hospital_per_level * hospital_level.
    'hospital_base' => 20000,
    'hospital_per_level' => 15000,

    // Healing is 30% of training cost and 20% of training time.
    'heal_cost_factor' => 0.30,
    'heal_time_factor' => 0.20,

    // Hungry penalty when wheat hits 0.
    'hungry_attack_penalty' => 0.20,
];
