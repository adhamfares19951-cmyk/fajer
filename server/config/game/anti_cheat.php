<?php

/*
| Milestone 12 — Anti-Cheat Policy (CLAUDE.md §19c).
|
| CRITICAL FOR GAZA / SHARED-INTERNET PLAYERS:
| - NEVER ban or limit account creation by IP address (shared Wi-Fi, CGNAT, camps, cafes).
| - Enforce account limits strictly by device identifier (`device_id` + Play Integrity).
| - Use IP strictly as a passive audit/monitoring signal for manual review — never auto-ban.
*/

return [

    // NEVER enable IP-based registration bans or limits.
    'enforce_by_ip' => false,

    // Maximum accounts allowed per unique device_id.
    'max_accounts_per_device' => 3,

    // The app always sends its own device_id; only production refuses sign-up and login without it.
    'device_id_required' => (bool) env('DEVICE_ID_REQUIRED', env('APP_ENV') === 'production'),

    // Passive IP monitoring: flag accounts sharing an IP that repeatedly loot/transfer between each other.
    'ip_audit_enabled' => true,
    'ip_transfer_flag_window_hours' => 24,
    'ip_transfer_flag_threshold' => 3,

    // Play Integrity enforcement (off in dev, toggle on for Google Play production).
    'play_integrity_required' => (bool) env('PLAY_INTEGRITY_REQUIRED', false),

];
