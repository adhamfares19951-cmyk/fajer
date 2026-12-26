<?php

/*
| Consumable item catalog for the City Bag (حقيبة الأغراض) — Batch 18.
| All tunable effect values live here; shield hours are read from config/game/map.php (no duplication).
*/

return [

    'catalog' => [
        // --- Speedups (تسريعات) ---
        'speedup_5m' => [
            'category' => 'speedup',
            'name' => ['ar' => 'تسريع 5 دقائق', 'en' => '5m Speedup'],
            'minutes' => 5,
        ],
        'speedup_15m' => [
            'category' => 'speedup',
            'name' => ['ar' => 'تسريع 15 دقيقة', 'en' => '15m Speedup'],
            'minutes' => 15,
        ],
        'speedup_60m' => [
            'category' => 'speedup',
            'name' => ['ar' => 'تسريع ساعة', 'en' => '60m Speedup'],
            'minutes' => 60,
        ],
        'speedup_beginner' => [
            'category' => 'speedup',
            'name' => ['ar' => 'تسريع البداية (15 د)', 'en' => 'Starter Speedup (15m)'],
            'minutes' => 15,
        ],
        'speedup_bundle_small' => [
            'category' => 'speedup',
            'name' => ['ar' => 'حزمة تسريع صغيرة (15 د)', 'en' => 'Small Speedup Bundle (15m)'],
            'minutes' => 15,
        ],

        // --- Resource Chests (صناديق موارد) ---
        'chest_wheat_small' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق قمح صغير', 'en' => 'Small Wheat Chest'],
            'resources' => ['wheat' => 1000],
        ],
        'chest_wood_small' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق خشب صغير', 'en' => 'Small Wood Chest'],
            'resources' => ['wood' => 1000],
        ],
        'chest_stone_small' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق حجر صغير', 'en' => 'Small Stone Chest'],
            'resources' => ['stone' => 800],
        ],
        'chest_dinar_small' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق دينار صغير', 'en' => 'Small Dinar Chest'],
            'resources' => ['dinar' => 500],
        ],
        'chest_resources_small' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق موارد صغير', 'en' => 'Small Resource Chest'],
            'resources' => ['wheat' => 1000, 'wood' => 1000, 'stone' => 600, 'dinar' => 400],
        ],
        'chest_resources_medium' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق موارد متوسط', 'en' => 'Medium Resource Chest'],
            'resources' => ['wheat' => 3000, 'wood' => 3000, 'stone' => 2000, 'dinar' => 1200],
        ],

        // --- Shields (دروع — hours delegated to config/game/map.php shields.*) ---
        'shield_8h' => [
            'category' => 'shield',
            'name' => ['ar' => 'درع حماية 8 ساعات', 'en' => '8h Peace Shield'],
            'shield_tier' => '8h',
        ],
        'shield_24h' => [
            'category' => 'shield',
            'name' => ['ar' => 'درع حماية 24 ساعة', 'en' => '24h Peace Shield'],
            'shield_tier' => '24h',
        ],
        'shield_3d' => [
            'category' => 'shield',
            'name' => ['ar' => 'درع حماية 3 أيام', 'en' => '3-Day Peace Shield'],
            'shield_tier' => '3d',
        ],
    ],

];
