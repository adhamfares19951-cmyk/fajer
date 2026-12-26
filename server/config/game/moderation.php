<?php

/*
| Milestone 15b — User-Generated Content (UGC) Moderation.
| Applies to player names, city names, alliance names, alliance tags, and alliance descriptions.
| All blocked words are normalized (Arabic diacritics/alef/taa-marbuta/tatweel + English case/leetspeak).
*/

return [

    // Blocked words / phrases (Arabic & English). Short tokens (<=3 chars) use whole-word matching to avoid false positives.
    'blocked_words' => [
        'ar' => [
            'كس امك',
            'كسمك',
            'شرموط',
            'شرموطه',
            'قحبه',
            'منيوك',
            'منيك',
            'زب',
            'زبي',
            'طيز',
            'عرص',
            'خول',
            'وسخ',
            'ابن الكلب',
            'ابن الحرام',
            'يلعن',
            'ملعون',
            'حقير',
            'سافل',
            'لعنة الله',
            'داعش',
            'ارهابي',
            'نازي',
            'مشرف اللعبه',
            'اداره اللعبه',
        ],
        'en' => [
            'fuck',
            'shit',
            'bitch',
            'bastard',
            'asshole',
            'dickhead',
            'cunt',
            'whore',
            'slut',
            'nigger',
            'faggot',
            'retard',
            'hitler',
            'nazi',
            'isis',
            'terrorist',
            'admin',
            'moderator',
            'gamemaster',
        ],
    ],

    // Allowed player report reasons for POST /api/v1/reports.
    'report_reasons' => [
        'offensive_name',
        'offensive_description',
        'harassment',
        'impersonation',
        'other',
    ],

    // Per-token allowlist for chat substring matching (applies only to the exact token, never the whole message).
    'chat_allowed_words' => [
        'ar' => [
            'تحقير',
            'التحقير',
            'وتحقير',
            'للتحقير',
        ],
        'en' => [
            'crisis',
            'crises',
            'analysis',
            'basis',
            'oasis',
            'thesis',
            'synthesis',
            'administer',
            'administration',
            'administrative',
        ],
    ],

    // Safe fallback prefixes used by `php artisan game:moderate` when resetting offending UGC.
    'default_city_name_prefix' => 'مدينة الأندلس',
    'default_alliance_name_prefix' => 'تحالف الأندلس',

];
