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

        // --- Hero training books (كتب تدريب الأبطال) — night 2, stage 3. Power only: never sold. ---
        'hero_book_small' => [
            'category' => 'hero_book',
            'name' => ['ar' => 'كتاب تدريب صغير', 'en' => 'Small Training Book'],
            'hero_xp' => 5000,
        ],
        'hero_book_medium' => [
            'category' => 'hero_book',
            'name' => ['ar' => 'كتاب تدريب متوسط', 'en' => 'Medium Training Book'],
            'hero_xp' => 20000,
        ],
        'hero_book_large' => [
            'category' => 'hero_book',
            'name' => ['ar' => 'كتاب تدريب كبير', 'en' => 'Large Training Book'],
            'hero_xp' => 100000,
        ],
        'hero_book_royal' => [
            'category' => 'hero_book',
            'name' => ['ar' => 'كتاب تدريب ملكي', 'en' => 'Royal Training Book'],
            'hero_xp' => 500000,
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
        // Batch 22a: Large resource chests (50k / 500k / 5M) — gameplay & events only, never sold.
        'chest_wheat_50k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق قمح (50 ألف)', 'en' => 'Wheat Chest (50K)'],
            'resources' => ['wheat' => 50000],
        ],
        'chest_wood_50k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق خشب (50 ألف)', 'en' => 'Wood Chest (50K)'],
            'resources' => ['wood' => 50000],
        ],
        'chest_stone_50k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق حجر (50 ألف)', 'en' => 'Stone Chest (50K)'],
            'resources' => ['stone' => 50000],
        ],
        'chest_dinar_50k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق دينار (50 ألف)', 'en' => 'Dinar Chest (50K)'],
            'resources' => ['dinar' => 50000],
        ],
        'chest_iron_50k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق حديد (50 ألف)', 'en' => 'Iron Chest (50K)'],
            'resources' => ['iron' => 50000],
        ],
        'chest_resources_50k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق موارد (50 ألف)', 'en' => 'Resource Chest (50K)'],
            'resources' => ['wheat' => 50000, 'wood' => 50000, 'stone' => 50000, 'dinar' => 50000],
        ],
        'chest_wheat_500k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق قمح (500 ألف)', 'en' => 'Wheat Chest (500K)'],
            'resources' => ['wheat' => 500000],
        ],
        'chest_wood_500k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق خشب (500 ألف)', 'en' => 'Wood Chest (500K)'],
            'resources' => ['wood' => 500000],
        ],
        'chest_stone_500k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق حجر (500 ألف)', 'en' => 'Stone Chest (500K)'],
            'resources' => ['stone' => 500000],
        ],
        'chest_dinar_500k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق دينار (500 ألف)', 'en' => 'Dinar Chest (500K)'],
            'resources' => ['dinar' => 500000],
        ],
        'chest_iron_500k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق حديد (500 ألف)', 'en' => 'Iron Chest (500K)'],
            'resources' => ['iron' => 500000],
        ],
        'chest_resources_500k' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق موارد (500 ألف)', 'en' => 'Resource Chest (500K)'],
            'resources' => ['wheat' => 500000, 'wood' => 500000, 'stone' => 500000, 'dinar' => 500000],
        ],
        'chest_wheat_5m' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق قمح (5 مليون)', 'en' => 'Wheat Chest (5M)'],
            'resources' => ['wheat' => 5000000],
        ],
        'chest_wood_5m' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق خشب (5 مليون)', 'en' => 'Wood Chest (5M)'],
            'resources' => ['wood' => 5000000],
        ],
        'chest_stone_5m' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق حجر (5 مليون)', 'en' => 'Stone Chest (5M)'],
            'resources' => ['stone' => 5000000],
        ],
        'chest_dinar_5m' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق دينار (5 مليون)', 'en' => 'Dinar Chest (5M)'],
            'resources' => ['dinar' => 5000000],
        ],
        'chest_iron_5m' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق حديد (5 مليون)', 'en' => 'Iron Chest (5M)'],
            'resources' => ['iron' => 5000000],
        ],
        'chest_resources_5m' => [
            'category' => 'resource_chest',
            'name' => ['ar' => 'صندوق موارد (5 مليون)', 'en' => 'Resource Chest (5M)'],
            'resources' => ['wheat' => 5000000, 'wood' => 5000000, 'stone' => 5000000, 'dinar' => 5000000],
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
