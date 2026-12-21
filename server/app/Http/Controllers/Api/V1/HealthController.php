<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Redis;

/**
 * GET /api/v1/health — Production liveness & readiness check.
 *
 * Public response returns ONLY `{ "status": "ok" | "degraded" }`.
 * Detailed diagnostics (`checks`, `timestamp`) are returned ONLY when the request
 * carries a valid `X-Health-Secret` header matching `HEALTH_CHECK_SECRET` from `.env`.
 */
class HealthController extends Controller
{
    public function __invoke(Request $request): JsonResponse
    {
        $checks = [
            'database' => $this->checkDatabase(),
            'redis' => $this->checkRedis(),
            'queue' => $this->checkQueue(),
        ];

        $allHealthy = collect($checks)->every(fn (array $c) => ($c['ok'] ?? false) === true);
        $status = $allHealthy ? 'ok' : 'degraded';
        $httpCode = $allHealthy ? 200 : 503;

        if (! $this->hasValidSecret($request)) {
            return response()->json(['status' => $status], $httpCode);
        }

        return response()->json([
            'status' => $status,
            'checks' => $checks,
            'timestamp' => now()->toIso8601String(),
        ], $httpCode);
    }

    private function hasValidSecret(Request $request): bool
    {
        $expected = trim((string) config('app.health_secret', ''));
        if ($expected === '') {
            return false;
        }

        $provided = (string) $request->header('X-Health-Secret', '');

        return $provided !== '' && hash_equals($expected, $provided);
    }

    /** @return array<string, mixed> */
    private function checkDatabase(): array
    {
        try {
            DB::select('SELECT 1');

            return [
                'ok' => true,
                'driver' => config('database.default'),
            ];
        } catch (\Throwable $e) {
            return [
                'ok' => false,
                'driver' => config('database.default'),
                'error' => $e->getMessage(),
            ];
        }
    }

    /** @return array<string, mixed> */
    private function checkRedis(): array
    {
        $cacheDriver = (string) config('cache.default');
        $queueDriver = (string) config('queue.default');
        $usesRedis = $cacheDriver === 'redis' || $queueDriver === 'redis';

        try {
            if ($usesRedis) {
                $pong = Redis::connection()->ping();

                return [
                    'ok' => true,
                    'driver' => 'redis',
                    'ping' => (string) $pong,
                ];
            }

            $key = 'health:ping:' . uniqid('', true);
            Cache::put($key, '1', 10);
            $val = Cache::get($key);
            Cache::forget($key);

            return [
                'ok' => $val === '1',
                'driver' => $cacheDriver,
            ];
        } catch (\Throwable $e) {
            return [
                'ok' => false,
                'driver' => $usesRedis ? 'redis' : $cacheDriver,
                'error' => $e->getMessage(),
            ];
        }
    }

    /** @return array<string, mixed> */
    private function checkQueue(): array
    {
        $driver = (string) config('queue.default');
        try {
            $size = Queue::size();

            return [
                'ok' => true,
                'driver' => $driver,
                'pending_jobs' => $size,
            ];
        } catch (\Throwable $e) {
            return [
                'ok' => false,
                'driver' => $driver,
                'error' => $e->getMessage(),
            ];
        }
    }
}
