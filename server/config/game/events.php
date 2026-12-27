<?php

/*
| Milestone 10: Daily quests, 7-day sign-in, achievements, titles (<=10% via BonusResolver),
| weekly Andalusian Race of Emirs, and date-toggled seasonal events (Ramadan, Eid al-Fitr, Eid al-Adha).
| All rewards are granted through existing core services (ResourceService, EmirService, GemService,
| HeroRecruitState, UserWallet).
*/

return [

    // Daily quests — reset at 00:00 in the kingdom's timezone.
    'daily_quests' => [
        'daily_login' => ['target' => 1, 'points' => 20],
        'upgrade_building' => ['target' => 1, 'points' => 20],
        'train_troops' => ['target' => 1, 'points' => 20],
        'start_research' => ['target' => 1, 'points' => 20],
        'alliance_action' => ['target' => 1, 'points' => 20],
        'map_march' => ['target' => 1, 'points' => 20],
    ],

    // Daily milestone chests at 20 / 40 / 60 / 80 / 100 points.
    'daily_chests' => [
        20 => ['resources' => ['wheat' => 1500, 'wood' => 1500]],
        40 => ['resources' => ['stone' => 1200, 'dinar' => 800]],
        60 => ['materials' => 2, 'universal_shards' => 1],
        80 => ['resources' => ['dinar' => 1200], 'gems' => 1],
        100 => ['universal_shards' => 1, 'summon_seals' => 1, 'gold' => 50, 'items' => ['shield_8h' => 1]],
    ],

    // 7-day rolling sign-in cycle (resets after day 7).
    'sign_in_rewards' => [
        1 => ['resources' => ['wheat' => 2000, 'wood' => 2000]],
        2 => ['resources' => ['stone' => 1500, 'dinar' => 1000]],
        3 => ['materials' => 3],
        4 => ['resources' => ['dinar' => 2000], 'gold' => 30],
        5 => ['gems' => 1],
        6 => ['materials' => 4],
        7 => ['universal_shards' => 2, 'summon_seals' => 2, 'gold' => 100, 'gems' => 1, 'items' => ['shield_24h' => 1]],
    ],

    // Titles (1 equipped at a time; bonuses pass through BonusResolver under 'titles' cap 10%).
    'titles' => [
        'architect_of_zahra' => ['effects' => ['construction_speed' => 0.04]],
        'sword_of_andalus' => ['effects' => ['all_attack' => 0.04]],
        'scholar_of_cordoba' => ['effects' => ['research_speed' => 0.04]],
        'banner_bearer' => ['effects' => ['all_defense' => 0.04]],
        'master_smith' => ['effects' => ['forge_speed' => 0.05]],
        'ally_of_honor' => ['effects' => ['wheat_production' => 0.04, 'dinar_production' => 0.04]],
    ],

    // Achievements — unlock rewards + titles.
    'achievements' => [
        'palace_builder' => [
            'metric' => 'palace_level',
            'target' => 5,
            'title' => 'architect_of_zahra',
            'reward' => ['resources' => ['dinar' => 1500]],
        ],
        'lord_of_hosts' => [
            'metric' => 'total_troops',
            'target' => 1000,
            'title' => 'sword_of_andalus',
            'reward' => ['resources' => ['wheat' => 3000]],
        ],
        'wisdom_seeker' => [
            'metric' => 'research_levels',
            'target' => 3,
            'title' => 'scholar_of_cordoba',
            'reward' => ['resources' => ['dinar' => 1500]],
        ],
        'hero_commander' => [
            'metric' => 'recruited_heroes',
            'target' => 2,
            'title' => 'banner_bearer',
            'reward' => ['universal_shards' => 1],
        ],
        'forge_master' => [
            'metric' => 'emir_items',
            'target' => 1,
            'title' => 'master_smith',
            'reward' => ['materials' => 3],
        ],
        'brotherhood_pillar' => [
            'metric' => 'in_alliance',
            'target' => 1,
            'title' => 'ally_of_honor',
            'reward' => ['resources' => ['dinar' => 1000]],
        ],
    ],

    // Weekly Race of Emirs (سباق الأمراء — ISO weekday 1=Mon .. 7=Sun, Andalusian day names, CLAUDE.md §14.2).
    'weekly_race' => [
        'days' => [
            1 => ['key' => 'zahra_architecture', 'quest' => 'upgrade_building'],
            2 => ['key' => 'toledo_councils', 'quest' => 'start_research'],
            3 => ['key' => 'cordoba_knights', 'quest' => 'hero_action'],
            4 => ['key' => 'thughur_camps', 'quest' => 'train_troops'],
            5 => ['key' => 'cordoba_market', 'quest' => 'alliance_action'],
            6 => ['key' => 'day_of_march', 'quest' => 'map_march'],
            7 => ['key' => 'grand_citadel', 'quest' => 'any'],
        ],
        'milestones' => [
            50 => ['resources' => ['wheat' => 2000, 'wood' => 2000]],
            150 => ['resources' => ['dinar' => 1500], 'materials' => 2],
            300 => ['universal_shards' => 1, 'summon_seals' => 1, 'gems' => 1],
        ],
    ],

    // Hijri seasonal events — computed dynamically via PHP IntlCalendar (islamic-umalqura).
    // moon_offset_days (±1) allows admin adjustment for moon sighting (CLAUDE.md §14.6).
    'seasonal_events' => [
        'ramadan' => [
            'enabled' => true,
            'calendar' => 'hijri',
            'hijri_month' => 9, // Ramadan (1-based: 1=Muharram .. 9=Ramadan .. 12=Dhu al-Hijjah)
            'hijri_day' => 1,
            'full_hijri_month' => true, // Automatically 29 or 30 days depending on Hijri year
            'moon_offset_days' => 0,
            'daily_gift' => ['resources' => ['wheat' => 3000, 'dinar' => 1500], 'materials' => 2, 'gold' => 40],
        ],
        'eid_al_fitr' => [
            'enabled' => true,
            'calendar' => 'hijri',
            'hijri_month' => 10, // Shawwal
            'hijri_day' => 1,
            'duration_days' => 3, // 1–3 Shawwal
            'moon_offset_days' => 0,
            'daily_gift' => ['resources' => ['dinar' => 2500], 'universal_shards' => 1, 'summon_seals' => 1, 'gems' => 1, 'items' => ['shield_8h' => 1]],
        ],
        'eid_al_adha' => [
            'enabled' => true,
            'calendar' => 'hijri',
            'hijri_month' => 12, // Dhu al-Hijjah
            'hijri_day' => 10,
            'duration_days' => 4, // 10–13 Dhu al-Hijjah
            'moon_offset_days' => 0,
            'daily_gift' => ['resources' => ['dinar' => 2500], 'materials' => 3, 'universal_shards' => 1, 'summon_seals' => 1, 'items' => ['shield_8h' => 1]],
        ],
    ],

];
