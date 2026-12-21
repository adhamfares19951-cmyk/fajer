<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// Timers also finish lazily when a player opens the city; this covers players who are offline.
\Illuminate\Support\Facades\Schedule::command('game:finish-actions')->everyMinute()->withoutOverlapping();
