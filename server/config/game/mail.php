<?php

/*
| Mailbox settings: categories, report retention (expiry in days), limits, and welcome system mail.
| All tunable values live here (CLAUDE.md §0).
*/

return [

    'categories' => ['battle', 'scout', 'system'],

    // Days until reports/messages expire and are removed from the server.
    'retention_days' => [
        'battle' => 14,
        'scout' => 7,
        'system' => 30,
    ],

    // Maximum mails returned per list request and retained per category per city.
    'list_limit' => 50,
    'max_per_category' => 100,

    // Reason summary thresholds for battle reports (read-only analysis; never alters BattleSimulator math).
    'reason_thresholds' => [
        'type_counter_edge' => 0.12,
        'army_power_ratio' => 1.25,
        'hero_bonus_edge' => 0.03,
        'max_reasons' => 3,
    ],

    // Claimable starter letter delivered to every newly founded city (never alters starting resources until claimed).
    'welcome_mail' => [
        'enabled' => true,
        'title_key' => 'mail_welcome_title',
        'body_key' => 'mail_welcome_body',
        'attachments' => [
            'resources' => [
                'wheat' => 300,
                'wood' => 300,
                'dinar' => 100,
            ],
        ],
    ],

];
