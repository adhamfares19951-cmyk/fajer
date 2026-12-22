<?php

/*
| Gems (الأحجار) and Equipment Loadouts (الأطقم الجاهزة) — CLAUDE.md §9.7–9.8.
*/

return [

    'sockets_per_item' => 4,
    'merge_ratio' => 3, // 3 gems of grade G -> 1 gem of grade G+1

    // Grades 1..5 (grey -> gold): +1.0% / +1.8% / +2.7% / +3.6% / +4.5%.
    'grades' => [
        1 => ['quality' => 'grey', 'bonus' => 0.010],
        2 => ['quality' => 'green', 'bonus' => 0.018],
        3 => ['quality' => 'blue', 'bonus' => 0.027],
        4 => ['quality' => 'purple', 'bonus' => 0.036],
        5 => ['quality' => 'gold', 'bonus' => 0.045],
    ],

    // Gem types: gem_key => stat_key
    'types' => [
        'ruby_infantry' => 'infantry_attack',
        'emerald_archer' => 'archer_attack',
        'amber_cavalry' => 'cavalry_attack',
        'obsidian_siege' => 'siege_attack',
        'onyx_defense' => 'all_defense',
        'topaz_builder' => 'construction_speed',
        'sapphire_scholar' => 'research_speed',
        'garnet_trainer' => 'training_speed',
    ],

    // Loadouts config (CLAUDE.md §9.8)
    'loadouts' => [
        'free_slots' => 2,
        'max_slots' => 4,
        'extra_slot_gold' => 500,
    ],

    // Starter gems granted once with the starter chest so players can try socketing & merging.
    'starter_gems' => [
        'topaz_builder' => 3,
        'sapphire_scholar' => 3,
    ],

];
