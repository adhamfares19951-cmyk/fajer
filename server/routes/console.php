<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// Timers also finish lazily when a player opens the city; this covers players who are offline.
\Illuminate\Support\Facades\Schedule::command('game:finish-actions')->everyMinute()->withoutOverlapping();

// Daily compressed database backup keeping the latest 14 snapshots.
\Illuminate\Support\Facades\Schedule::command('game:backup-db --keep=14')->dailyAt('03:00')->withoutOverlapping();

Artisan::command('game:prune-chat', function (\App\Game\Services\AllianceChatService $chat) {
    $deleted = $chat->pruneExpired();
    $this->info("Pruned {$deleted} expired alliance chat messages.");
})->purpose('Delete alliance chat messages older than retention_days');

\Illuminate\Support\Facades\Schedule::command('game:prune-chat')->dailyAt('03:30')->withoutOverlapping();

// Night 3 / stage 1: old battle reports leave, the per-city counters stay.
\Illuminate\Support\Facades\Schedule::command('game:prune-battle-reports')->dailyAt('03:45')->withoutOverlapping();

// Periodic Big Raider Camp spawner & 24h expiry cleanup across all kingdoms.
\Illuminate\Support\Facades\Schedule::command('game:spawn-big-raider-camps')->everyFifteenMinutes()->withoutOverlapping();
