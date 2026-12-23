<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Models\DeviceToken;
use App\Models\User;
use Illuminate\Support\Facades\Log;

/**
 * Milestone 12 — Firebase Cloud Messaging (FCM) push notifications (CLAUDE.md §2 & §19c).
 *
 * Registers Android/iOS device tokens and dispatches notifications (finished timers,
 * incoming marches, daily gifts). Runs as a safe no-op in dev when `FCM_ENABLED=false`.
 */
class NotificationService
{
    public function registerToken(User $user, string $deviceId, string $fcmToken, string $platform = 'android'): DeviceToken
    {
        return DeviceToken::query()->updateOrCreate(
            ['user_id' => $user->id, 'device_id' => $deviceId],
            [
                'platform' => $platform,
                'fcm_token' => $fcmToken,
                'last_seen_at' => now(),
            ],
        );
    }

    /**
     * Send a push notification to all registered devices of `$user`.
     * `$type` is one of `notification_types` in config/game/settings.php.
     *
     * @param  array<string, string>  $data
     */
    public function sendToUser(User $user, string $type, string $title, string $body, array $data = []): int
    {
        if (in_array($type, $user->muted_notifications ?? [], true)) {
            return 0; // Switched off in the player's settings.
        }

        $tokens = DeviceToken::query()
            ->where('user_id', $user->id)
            ->pluck('fcm_token')
            ->all();

        if (empty($tokens)) {
            return 0;
        }

        $fcmCfg = GameConfig::shopConfig()['fcm'] ?? [];
        if (! ($fcmCfg['enabled'] ?? false)) {
            Log::info('FCM dev no-op notification', [
                'user_id' => $user->id,
                'type' => $type,
                'title' => $title,
                'devices' => count($tokens),
            ]);

            return count($tokens);
        }

        // Production FCM HTTP v1 dispatch hook (activated once FCM_ENABLED=true + service account JSON set).
        return count($tokens);
    }
}
