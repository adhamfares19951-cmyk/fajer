<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;

class TimeController extends Controller
{
    /**
     * GET /api/v1/time — the app stores (server time − device time) and uses it for every countdown,
     * so a wrong phone clock never breaks timers (CLAUDE.md §2).
     */
    public function __invoke(): JsonResponse
    {
        $now = now();

        return response()->json([
            'server_time' => $now->toIso8601String(),
            'unix_ms' => $now->getTimestampMs(),
        ]);
    }
}
