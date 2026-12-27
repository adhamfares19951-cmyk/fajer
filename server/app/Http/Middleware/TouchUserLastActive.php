<?php

namespace App\Http\Middleware;

use App\Game\Config\GameConfig;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpFoundation\Response;

/**
 * Throttled user activity tracker: updates users.last_active_at at most once per
 * configured interval using a single conditional query without touching updated_at.
 */
class TouchUserLastActive
{
    public function handle(Request $request, Closure $next): Response
    {
        $user = $request->user();
        if ($user !== null) {
            try {
                $minutes = max(1, (int) (GameConfig::rallyConfig()['activity']['touch_interval_minutes'] ?? 10));
                $now = now();
                $cutoff = $now->copy()->subMinutes($minutes);

                DB::table('users')
                    ->where('id', $user->id)
                    ->where(function ($q) use ($cutoff) {
                        $q->whereNull('last_active_at')
                            ->orWhere('last_active_at', '<=', $cutoff);
                    })
                    ->update(['last_active_at' => $now]);
            } catch (\Throwable $e) {
                report($e);
            }
        }

        return $next($request);
    }
}
