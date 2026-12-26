<?php

/*
| Alliance chat settings (Batch 15a).
| All tunable limits and retention windows live here (CLAUDE.md §0).
*/

return [

    // Maximum message length in Unicode characters (mb_strlen UTF-8, matched by Dart runes.length).
    'max_length' => 300,

    // Maximum messages a single player may send per 60-second window.
    'rate_limit_per_minute' => 12,

    // Messages older than this many days are hidden from queries and pruned daily.
    'retention_days' => 14,

    // Default and maximum page size for GET /api/v1/alliance/chat.
    'page_size' => 30,
    'max_page_size' => 50,

    // Recommended polling interval in seconds while the chat screen is active.
    'poll_interval_seconds' => 5,

    // Slower polling for the one-line latest message strip over the city and the map (Batch 15b).
    'preview_poll_interval_seconds' => 20,

];
