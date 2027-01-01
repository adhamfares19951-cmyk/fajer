<?php

/*
| Buildings (CLAUDE.md §5.2–5.3). All numbers are tunable.
|
| cost(n)  = base_cost × cost_growth^(n−1)
| time(n)  = base_time × time_growth^(n−1)   (seconds)
| power(n) = base_power × building_curve[n]   (config/game/power.php). base_power is the weight:
|            military buildings weigh more than civil ones.
| production_per_hour(n) = production_base × n × production_growth^(n−1)
*/

return [

    'cost_growth' => 1.35,
    'cost_growth_after_level' => 10,
    'cost_growth_high' => 1.778,
    'cost_growth_high_overrides' => [
        'palace' => [
            'wood' => 1.818,
        ],
    ],
    'time_growth' => 1.45,
    'time_growth_after_level' => 15,
    'time_growth_high' => 1.852,
    'production_base' => 100,
    'production_growth' => 1.12,

    // Upgrades shorter than this finish for free.
    'free_finish_seconds' => 180,

    // How many buildings can be under construction at the same time (permanent & free).
    'builder_queues' => 1,
    'builder_queues_by_palace' => [
        1 => 1,
        10 => 2,
    ],
    'second_builder_palace_level' => 10,

    // Gold to finish a timer now, per started minute left (money buys time, never power).
    'speedup_gold_per_minute' => 1,

    'iron_cost_from_level' => 16,
    'iron_cost_wood_ratio' => 0.10,

    // Resource plots (outside the wall). Index = plot number, value = palace level that opens it.
    // Plot 9 is dedicated exclusively to the Iron Mine (Batch 22a).
    'plots' => [1 => 1, 2 => 1, 3 => 1, 4 => 1, 5 => 5, 6 => 10, 7 => 15, 8 => 20, 9 => 15],

    // Buildings that must stand on a plot. Every other building is unique per city.
    'plot_types' => ['farm', 'sawmill', 'quarry', 'iron_mine'],

    // Plots restricted to a single building type.
    'plot_reserved_for' => [
        9 => 'iron_mine',
    ],

    // Military training camps (Batch 23 — 4 parallel camps replacing single barracks).
    'camp_types' => ['infantry_camp', 'archery_camp', 'cavalry_camp', 'siege_workshop'],

    // Batch 23: Building demolition rules (1 level at a time, 50% time capped at 30 min).
    'demolish' => [
        'protected_types' => ['palace', 'wall', 'warehouse', 'iron_mine', 'infantry_camp'],
        'time_factor' => 0.50,
        'max_seconds' => 1800,
        'refund_ratio_resource' => 0.0,
        'refund_ratio_other' => 0.10,
    ],

    // Batch 22a + Batch 23: Palace upgrade prerequisites. Each threshold applies from that level onward,
    // requiring every listed building to be at (target_palace_level - 1). `any_camp` means at least one camp.
    'palace_requires_previous_level' => [
        8 => ['wall', 'any_camp'],
        16 => ['wall', 'any_camp', 'warehouse'],
    ],

    'types' => [
        'palace' => ['max' => 25, 'unlock' => 0, 'base_time' => 120, 'base_power' => 50,
            'base_cost' => ['wheat' => 600, 'wood' => 600, 'stone' => 300, 'dinar' => 0]],
        'farm' => ['max' => 25, 'unlock' => 0, 'base_time' => 30, 'base_power' => 4,
            'base_cost' => ['wheat' => 50, 'wood' => 120, 'stone' => 0, 'dinar' => 0]],
        'sawmill' => ['max' => 25, 'unlock' => 0, 'base_time' => 30, 'base_power' => 4,
            'base_cost' => ['wheat' => 120, 'wood' => 50, 'stone' => 0, 'dinar' => 0]],
        'quarry' => ['max' => 25, 'unlock' => 3, 'base_time' => 30, 'base_power' => 4,
            'base_cost' => ['wheat' => 120, 'wood' => 120, 'stone' => 0, 'dinar' => 0]],
        'iron_mine' => ['max' => 25, 'unlock' => 15, 'base_time' => 30, 'base_power' => 4,
            'production_multiplier' => 0.5, 'only_plot' => 9,
            'base_cost' => ['wheat' => 120, 'wood' => 120, 'stone' => 0, 'dinar' => 0]],
        'market' => ['max' => 25, 'unlock' => 5, 'base_time' => 60, 'base_power' => 6,
            'base_cost' => ['wheat' => 200, 'wood' => 200, 'stone' => 100, 'dinar' => 0]],
        'warehouse' => ['max' => 25, 'unlock' => 2, 'base_time' => 60, 'base_power' => 6,
            'base_cost' => ['wheat' => 150, 'wood' => 250, 'stone' => 100, 'dinar' => 0]],
        // Batch 23: 4 parallel camps (40% of legacy barracks cost & time; the 0 power jump of that batch used weights 3+3+2+2 = 10).
        'infantry_camp' => ['max' => 25, 'unlock' => 0, 'base_time' => 24, 'base_power' => 8,
            'base_cost' => ['wheat' => 100, 'wood' => 100, 'stone' => 20, 'dinar' => 0]],
        'archery_camp' => ['max' => 25, 'unlock' => 2, 'base_time' => 24, 'base_power' => 8,
            'base_cost' => ['wheat' => 100, 'wood' => 100, 'stone' => 20, 'dinar' => 0]],
        'cavalry_camp' => ['max' => 25, 'unlock' => 3, 'base_time' => 24, 'base_power' => 8,
            'base_cost' => ['wheat' => 100, 'wood' => 100, 'stone' => 20, 'dinar' => 0]],
        'siege_workshop' => ['max' => 25, 'unlock' => 5, 'base_time' => 24, 'base_power' => 8,
            'base_cost' => ['wheat' => 100, 'wood' => 100, 'stone' => 20, 'dinar' => 0]],
        'drill_ground' => ['max' => 25, 'unlock' => 4, 'base_time' => 60, 'base_power' => 14,
            'base_cost' => ['wheat' => 250, 'wood' => 300, 'stone' => 100, 'dinar' => 0]],
        'hospital' => ['max' => 25, 'unlock' => 4, 'base_time' => 60, 'base_power' => 12,
            'base_cost' => ['wheat' => 300, 'wood' => 250, 'stone' => 100, 'dinar' => 0]],
        'house_of_wisdom' => ['max' => 25, 'unlock' => 3, 'base_time' => 60, 'base_power' => 12,
            'base_cost' => ['wheat' => 200, 'wood' => 300, 'stone' => 100, 'dinar' => 50]],
        'wall' => ['max' => 25, 'unlock' => 6, 'base_time' => 60, 'base_power' => 16,
            'base_cost' => ['wheat' => 200, 'wood' => 300, 'stone' => 400, 'dinar' => 0]],
        'hero_hall' => ['max' => 25, 'unlock' => 2, 'base_time' => 60, 'base_power' => 14,
            'base_cost' => ['wheat' => 300, 'wood' => 300, 'stone' => 100, 'dinar' => 100]],
        'forge' => ['max' => 25, 'unlock' => 6, 'base_time' => 60, 'base_power' => 12,
            'base_cost' => ['wheat' => 200, 'wood' => 300, 'stone' => 400, 'dinar' => 100]],
        'embassy' => ['max' => 25, 'unlock' => 5, 'base_time' => 60, 'base_power' => 10,
            'base_cost' => ['wheat' => 250, 'wood' => 250, 'stone' => 150, 'dinar' => 50]],
        'watchtower' => ['max' => 25, 'unlock' => 7, 'base_time' => 60, 'base_power' => 8,
            'base_cost' => ['wheat' => 200, 'wood' => 300, 'stone' => 200, 'dinar' => 0]],
        'mews' => ['max' => 25, 'unlock' => 8, 'base_time' => 60, 'base_power' => 6,
            'base_cost' => ['wheat' => 300, 'wood' => 300, 'stone' => 100, 'dinar' => 100]],
    ],

    // What a new city gets on sign-up: [type, plot (null = inside the wall), level].
    'starting_buildings' => [
        ['palace', null, 1],
        ['infantry_camp', null, 1],
        ['farm', 1, 1],
        ['sawmill', 2, 1],
    ],
];
