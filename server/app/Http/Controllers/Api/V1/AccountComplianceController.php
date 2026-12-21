<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\NotificationService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

/**
 * Google Play mandatory compliance & push notifications (CLAUDE.md §19c & §23):
 * - Privacy Policy & Terms metadata
 * - FCM device token registration
 * - Delete My Account (password-confirmed, cascades user data & revokes tokens)
 */
class AccountComplianceController extends Controller
{
    /** GET /api/v1/privacy — Public privacy policy & terms URLs (Google Play requirement). */
    public function privacy(): JsonResponse
    {
        $cfg = GameConfig::shopConfig();

        return response()->json([
            'privacy_policy_url' => (string) ($cfg['privacy_policy_url'] ?? ''),
            'terms_url' => (string) ($cfg['terms_url'] ?? ''),
            'data_deletion_supported' => true,
        ]);
    }

    /** POST /api/v1/devices/fcm-token — Register or refresh a device's FCM push token. */
    public function registerFcmToken(Request $request, NotificationService $notifications): JsonResponse
    {
        $data = $request->validate([
            'device_id' => ['required', 'string', 'max:128'],
            'fcm_token' => ['required', 'string', 'max:512'],
            'platform' => ['nullable', 'string', 'in:android,ios'],
        ]);

        $token = $notifications->registerToken(
            $request->user(),
            $data['device_id'],
            $data['fcm_token'],
            $data['platform'] ?? 'android',
        );

        return response()->json([
            'registered' => true,
            'device_id' => $token->device_id,
            'platform' => $token->platform,
        ]);
    }

    /** DELETE /api/v1/account — Google Play mandatory Delete My Account flow. */
    public function deleteAccount(Request $request): JsonResponse
    {
        $data = $request->validate([
            'password' => ['required', 'string'],
        ]);

        $user = $request->user();
        if (! Hash::check($data['password'], $user->password)) {
            throw new GameRuleViolation('invalid_password', 'Incorrect password.');
        }

        DB::transaction(function () use ($user) {
            $user->tokens()->delete();
            $user->delete();
        });

        return response()->json(['deleted' => true]);
    }
}
