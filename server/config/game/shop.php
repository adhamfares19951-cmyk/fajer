<?php

/*
| Milestone 12 — Shop, VIP & Billing (المتجر وVIP والفوترة — CLAUDE.md §16 & §19c).
| Core rule: money buys time, comfort, and cosmetics ONLY — never combat power.
*/

return [

    // Master switch for real-money purchases. Off: the server refuses every receipt and the app shows no products.
    'billing_enabled' => (bool) env('GAME_BILLING_ENABLED', false),

    // 'fake' for local/dev testing; 'google_play' for production Google Play Developer API.
    'billing_mode' => env('GAME_BILLING_MODE', 'fake'),

    // Google Play Developer API (Service Account) — ready to activate when Play Console is set up.
    'google_play' => [
        'enabled' => (bool) env('GOOGLE_PLAY_BILLING_ENABLED', false),
        'package_name' => env('GOOGLE_PLAY_PACKAGE_NAME', 'com.fajrandalus.game'),
        'service_account_json' => env('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON', ''),
    ],

    // Firebase Cloud Messaging (HTTP v1) — no-op in dev until enabled.
    'fcm' => [
        'enabled' => (bool) env('FCM_ENABLED', false),
        'project_id' => env('FCM_PROJECT_ID', ''),
        'service_account_json' => env('FCM_SERVICE_ACCOUNT_JSON', ''),
    ],

    // Google Play mandatory compliance links (served as Blade HTML pages).
    'privacy_policy_url' => env('GAME_PRIVACY_POLICY_URL', rtrim((string) env('APP_URL', 'https://fajr-andalus.example'), '/') . '/privacy'),
    'account_delete_url' => env('GAME_ACCOUNT_DELETE_URL', rtrim((string) env('APP_URL', 'https://fajr-andalus.example'), '/') . '/account/delete'),
    'terms_url' => env('GAME_TERMS_URL', rtrim((string) env('APP_URL', 'https://fajr-andalus.example'), '/') . '/privacy#terms'),

    // VIP levels 0..7 — strictly comfort, slots & cosmetics (ZERO combat power, ZERO extra hunt arrows).
    'vip' => [
        'daily_login_points' => 25,
        'levels' => [
            0 => ['points' => 0, 'free_finish_seconds' => 180, 'extra_loadout_slots' => 0, 'auto_help' => false, 'frame' => null],
            1 => ['points' => 100, 'free_finish_seconds' => 240, 'extra_loadout_slots' => 0, 'auto_help' => false, 'frame' => null],
            2 => ['points' => 300, 'free_finish_seconds' => 300, 'extra_loadout_slots' => 0, 'auto_help' => false, 'frame' => 'bronze_andalus'],
            3 => ['points' => 600, 'free_finish_seconds' => 360, 'extra_loadout_slots' => 1, 'auto_help' => false, 'frame' => 'bronze_andalus'],
            4 => ['points' => 1200, 'free_finish_seconds' => 420, 'extra_loadout_slots' => 1, 'auto_help' => true, 'frame' => 'silver_cordoba'],
            5 => ['points' => 2000, 'free_finish_seconds' => 480, 'extra_loadout_slots' => 1, 'auto_help' => true, 'frame' => 'silver_cordoba'],
            6 => ['points' => 3500, 'free_finish_seconds' => 540, 'extra_loadout_slots' => 2, 'auto_help' => true, 'frame' => 'gold_alhambra'],
            7 => ['points' => 6000, 'free_finish_seconds' => 600, 'extra_loadout_slots' => 2, 'auto_help' => true, 'frame' => 'gold_alhambra'],
        ],
    ],

    // Google Play SKU catalog — time, comfort, subscription, and cosmetics only.
    'products' => [
        'gold_pouch_100' => [
            'category' => 'gold',
            'price_usd' => '0.99',
            'gold' => 100,
            'vip_points' => 100,
            'monthly_cap' => null,
        ],
        'gold_chest_500' => [
            'category' => 'gold',
            'price_usd' => '4.99',
            'gold' => 550,
            'vip_points' => 500,
            'monthly_cap' => null,
        ],
        'monthly_andalus_pass' => [
            'category' => 'subscription',
            'price_usd' => '4.99',
            'gold' => 300,
            'vip_points' => 300,
            'subscription_days' => 30,
            'monthly_cap' => 1,
        ],
        'speedup_bundle_small' => [
            'category' => 'bundle',
            'price_usd' => '2.99',
            'gold' => 250,
            'vip_points' => 250,
            'monthly_cap' => 3,
        ],
        'frame_alhambra_gold' => [
            'category' => 'cosmetic',
            'price_usd' => '1.99',
            'gold' => 50,
            'vip_points' => 150,
            'cosmetic_frame' => 'alhambra_gold',
            'monthly_cap' => 1,
        ],
        'castle_skin_zahra' => [
            'category' => 'cosmetic',
            'price_usd' => '3.99',
            'gold' => 100,
            'vip_points' => 300,
            'cosmetic_castle_skin' => 'zahra_marble',
            'monthly_cap' => 1,
        ],
    ],

];
