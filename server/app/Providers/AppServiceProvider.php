<?php

namespace App\Providers;

use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // The Flutter app reads plain objects, without a "data" wrapper.
        JsonResource::withoutWrapping();

        // Auth rate limiting keyed on device_id / email — NEVER IP alone (CLAUDE.md §19c shared-IP policy).
        RateLimiter::for('auth-device', function (Request $request) {
            $deviceId = trim((string) $request->input('device_id', ''));
            $email = strtolower(trim((string) $request->input('email', '')));
            $key = $deviceId !== '' ? "dev:{$deviceId}" : ($email !== '' ? "email:{$email}" : 'anon:' . $request->userAgent());

            return Limit::perMinute(10)->by($key);
        });
    }
}
