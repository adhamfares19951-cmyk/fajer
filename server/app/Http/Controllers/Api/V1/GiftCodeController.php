<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\GiftCodeService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;

/** Night 3 / stage 6: redeem a gift code. */
class GiftCodeController extends Controller
{
    public function redeem(Request $request, GiftCodeService $codes): JsonResponse
    {
        $data = $request->validate([
            'code' => ['required', 'string', 'max:32'],
        ]);

        $user = $request->user();
        $config = (array) config('game.gift_codes', []);

        $minuteKey = "gift-code:minute:{$user->id}";
        $dayKey = "gift-code:day:{$user->id}";
        $perMinute = (int) ($config['attempts_per_minute'] ?? 5);
        $perDay = (int) ($config['attempts_per_day'] ?? 20);

        if (RateLimiter::tooManyAttempts($minuteKey, $perMinute)
            || RateLimiter::tooManyAttempts($dayKey, $perDay)) {
            return response()->json([
                'code' => 'too_many_attempts',
                'message' => 'Too many tries. Wait a little.',
            ], 429);
        }

        RateLimiter::hit($minuteKey, 60);
        RateLimiter::hit($dayKey, 86400);

        $city = CityController::cityOf($request);

        try {
            $result = $codes->redeem($user, $city, (string) $data['code']);
        } catch (GameRuleViolation $e) {
            return response()->json([
                'code' => $e->errorCode,
                'message' => $e->getMessage(),
            ], 422);
        }

        return response()->json([
            'code' => $result['code'],
            'granted' => $result['granted'],
            'city' => CityController::present($city)->resolve($request),
        ]);
    }
}
