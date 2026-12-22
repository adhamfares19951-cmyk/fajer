<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\AntiCheatAuditLog;
use App\Models\City;
use App\Models\User;
use Illuminate\Support\Carbon;

/**
 * Milestone 12 — Anti-Cheat Service (CLAUDE.md §19c).
 *
 * CRITICAL POLICY FOR GAZA / SHARED-INTERNET PLAYERS:
 * - NEVER ban or block account creation by IP address.
 * - Enforce max accounts strictly by `device_id`.
 * - IP is recorded ONLY as a passive audit signal to flag repeated resource transfers / looting
 *   between accounts sharing an IP for manual human review — NEVER auto-ban.
 */
class AntiCheatService
{
    /**
     * Enforce account creation limit strictly by `device_id` (NEVER by IP).
     */
    public function assertDeviceRegistrationAllowed(?string $deviceId): void
    {
        if ($deviceId === null || trim($deviceId) === '') {
            return;
        }

        $maxPerDevice = (int) (GameConfig::antiCheatConfig()['max_accounts_per_device'] ?? 3);
        $existingCount = User::query()->where('device_id', $deviceId)->count();

        if ($existingCount >= $maxPerDevice) {
            AntiCheatAuditLog::query()->create([
                'device_id' => $deviceId,
                'event_type' => 'device_registration_limit',
                'severity' => AntiCheatAuditLog::SEVERITY_FLAG,
                'details' => ['existing_count' => $existingCount, 'max' => $maxPerDevice],
            ]);

            throw new GameRuleViolation(
                'device_account_limit',
                'Maximum number of accounts reached for this device.',
            );
        }
    }

    /** Record passive device & IP metadata on register/login (never blocks on IP). */
    public function recordAuthActivity(User $user, ?string $deviceId, ?string $ip): void
    {
        $dirty = false;
        if ($deviceId !== null && trim($deviceId) !== '' && $user->device_id !== $deviceId) {
            $user->device_id = $deviceId;
            $dirty = true;
        }
        if ($ip !== null && $ip !== '' && $user->last_ip !== $ip) {
            $user->last_ip = $ip;
            $dirty = true;
        }
        if ($dirty) {
            $user->save();
        }
    }

    /**
     * Passive monitoring for PvP looting / transfers between two cities.
     * If both players share the same `last_ip`, logs an audit entry and raises a manual-review
     * flag once repeated interactions cross the configured threshold. NEVER auto-bans.
     */
    public function recordSharedIpInteraction(
        City $actorCity,
        City $targetCity,
        string $eventType,
        array $details = [],
        ?Carbon $now = null,
    ): bool {
        $cfg = GameConfig::antiCheatConfig();
        if (! ($cfg['ip_audit_enabled'] ?? true)) {
            return false;
        }

        $actor = $actorCity->user;
        $target = $targetCity->user;
        if ($actor === null || $target === null || $actor->id === $target->id) {
            return false;
        }

        if (empty($actor->last_ip) || $actor->last_ip !== $target->last_ip) {
            return false;
        }

        $now ??= now();
        $windowHours = (int) ($cfg['ip_transfer_flag_window_hours'] ?? 24);
        $threshold = (int) ($cfg['ip_transfer_flag_threshold'] ?? 3);

        $recentCount = AntiCheatAuditLog::query()
            ->where('user_id', $actor->id)
            ->where('target_user_id', $target->id)
            ->where('ip_address', $actor->last_ip)
            ->where('event_type', $eventType)
            ->where('created_at', '>=', $now->copy()->subHours($windowHours))
            ->count();

        $flagged = ($recentCount + 1) >= $threshold;

        AntiCheatAuditLog::query()->create([
            'user_id' => $actor->id,
            'target_user_id' => $target->id,
            'device_id' => $actor->device_id,
            'ip_address' => $actor->last_ip,
            'event_type' => $eventType,
            'severity' => $flagged ? AntiCheatAuditLog::SEVERITY_FLAG : AntiCheatAuditLog::SEVERITY_INFO,
            'details' => array_merge($details, [
                'shared_ip_count_in_window' => $recentCount + 1,
                'manual_review_only' => true,
            ]),
        ]);

        return $flagged;
    }
}
