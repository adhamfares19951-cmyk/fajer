<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\AllianceMember;
use App\Models\AllianceMessage;
use App\Models\City;
use App\Models\PlayerBlock;
use Illuminate\Contracts\Cache\LockTimeoutException;
use Illuminate\Database\QueryException;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\RateLimiter;

/**
 * Alliance chat service (Batch 15a):
 * - Enforces live AllianceMember membership on every read and send.
 * - Limits visibility to messages at or after the member's joined_at and within retention_days.
 * - Filters blocked senders while returning last_scanned_id / next_before_id so cursors never stall.
 * - Enforces UTF-8 character length (mb_strlen), profanity filter (ContentModerationService),
 *   per-minute rate limit, and (sender_user_id, client_message_id) idempotency.
 */
class AllianceChatService
{
    public function __construct(
        private readonly ContentModerationService $moderation,
    ) {}

    /**
     * Earliest timestamp a member is allowed to see in their alliance chat.
     */
    public function visibleCutoff(AllianceMember $member): Carbon
    {
        $retentionDays = max(1, (int) (GameConfig::chatConfig()['retention_days'] ?? 14));
        $retentionCutoff = now()->subDays($retentionDays);
        $joinedAt = $member->joined_at ?? $member->created_at ?? now();

        return $joinedAt->greaterThan($retentionCutoff) ? $joinedAt->copy() : $retentionCutoff;
    }

    /**
     * @return array{
     *   messages: list<array<string, mixed>>,
     *   has_more: bool,
     *   last_scanned_id: int,
     *   next_before_id: int|null,
     *   poll_interval_seconds: int,
     *   max_length: int
     * }
     */
    public function listMessages(City $city, ?int $beforeId = null, ?int $afterId = null, ?int $limit = null): array
    {
        $member = $this->requireMember($city);
        $cfg = GameConfig::chatConfig();
        $defaultLimit = (int) ($cfg['page_size'] ?? 30);
        $maxLimit = (int) ($cfg['max_page_size'] ?? 50);
        $pageSize = max(1, min($maxLimit, $limit ?? $defaultLimit));
        $cutoff = $this->visibleCutoff($member);

        $blockedUserIds = $this->blockedUserIds($city);

        $base = AllianceMessage::query()
            ->where('alliance_id', $member->alliance_id)
            ->where('created_at', '>=', $cutoff);

        if ($afterId !== null) {
            $raw = (clone $base)
                ->where('id', '>', $afterId)
                ->orderBy('id', 'asc')
                ->limit($pageSize + 1)
                ->get();

            $hasMore = $raw->count() > $pageSize;
            $page = $raw->take($pageSize);
            $lastScannedId = $page->isNotEmpty() ? (int) $page->last()->id : $afterId;

            $visible = $page
                ->reject(fn (AllianceMessage $m) => in_array((int) $m->sender_user_id, $blockedUserIds, true))
                ->values();

            return [
                'messages' => $visible->map(fn (AllianceMessage $m) => $this->presentMessage($m, $city))->all(),
                'has_more' => $hasMore,
                'last_scanned_id' => $lastScannedId,
                'next_before_id' => null,
                'poll_interval_seconds' => (int) ($cfg['poll_interval_seconds'] ?? 5),
                'max_length' => (int) ($cfg['max_length'] ?? 300),
            ];
        }

        $query = clone $base;
        if ($beforeId !== null) {
            $query->where('id', '<', $beforeId);
        }

        $raw = $query
            ->orderBy('id', 'desc')
            ->limit($pageSize + 1)
            ->get();

        $hasMore = $raw->count() > $pageSize;
        $page = $raw->take($pageSize);
        $lastScannedId = $page->isNotEmpty() ? (int) $page->first()->id : 0;
        $nextBeforeId = $page->isNotEmpty() ? (int) $page->last()->id : $beforeId;

        $visible = $page
            ->reject(fn (AllianceMessage $m) => in_array((int) $m->sender_user_id, $blockedUserIds, true))
            ->reverse()
            ->values();

        return [
            'messages' => $visible->map(fn (AllianceMessage $m) => $this->presentMessage($m, $city))->all(),
            'has_more' => $hasMore,
            'last_scanned_id' => $lastScannedId,
            'next_before_id' => $nextBeforeId,
            'poll_interval_seconds' => (int) ($cfg['poll_interval_seconds'] ?? 5),
            'max_length' => (int) ($cfg['max_length'] ?? 300),
        ];
    }

    /**
     * The newest message the player may see, for the strip over the city and the map.
     *
     * @return array{message: array<string, mixed>|null, poll_interval_seconds: int}
     */
    public function latestMessage(City $city): array
    {
        $member = $this->requireMember($city);

        $message = AllianceMessage::query()
            ->where('alliance_id', $member->alliance_id)
            ->where('created_at', '>=', $this->visibleCutoff($member))
            ->whereNotIn('sender_user_id', $this->blockedUserIds($city))
            ->orderByDesc('id')
            ->first();

        return [
            'message' => $message === null ? null : $this->presentMessage($message, $city),
            'poll_interval_seconds' => (int) (GameConfig::chatConfig()['preview_poll_interval_seconds'] ?? 20),
        ];
    }

    /**
     * @return array{message: array<string, mixed>, duplicate: bool}
     */
    public function sendMessage(City $city, string $rawBody, string $clientMessageId): array
    {
        $member = $this->requireMember($city);
        $cfg = GameConfig::chatConfig();
        $maxLength = (int) ($cfg['max_length'] ?? 300);
        $rateLimit = (int) ($cfg['rate_limit_per_minute'] ?? 12);

        $clientId = trim($clientMessageId);
        if ($clientId === '' || mb_strlen($clientId, 'UTF-8') > 64) {
            throw new GameRuleViolation('invalid_client_message_id', 'Invalid client_message_id.');
        }

        // Idempotent retry: return original message without consuming rate limit.
        $existing = AllianceMessage::query()
            ->where('sender_user_id', $city->user_id)
            ->where('client_message_id', $clientId)
            ->first();

        if ($existing !== null) {
            if ((int) $existing->alliance_id === (int) $member->alliance_id) {
                return [
                    'message' => $this->presentMessage($existing, $city),
                    'duplicate' => true,
                ];
            }

            throw new GameRuleViolation('duplicate_client_message_id', 'Message ID already used in another alliance.');
        }

        $body = trim($rawBody);
        $charLength = mb_strlen($body, 'UTF-8');
        if ($charLength < 1) {
            throw new GameRuleViolation('empty_message', 'Message cannot be empty.');
        }
        if ($charLength > $maxLength) {
            throw new GameRuleViolation('message_too_long', "Message cannot exceed {$maxLength} characters.");
        }

        $this->moderation->assertCleanChat($body, 'message');

        // Serialize per-user idempotency check + atomic rate-limit reservation before DB insert.
        try {
            return Cache::lock("alliance_chat_send:{$city->user_id}", 5)->block(3, function () use ($city, $member, $clientId, $body, $rateLimit) {
                $existing = AllianceMessage::query()
                    ->where('sender_user_id', $city->user_id)
                    ->where('client_message_id', $clientId)
                    ->first();

                if ($existing !== null) {
                    if ((int) $existing->alliance_id === (int) $member->alliance_id) {
                        return [
                            'message' => $this->presentMessage($existing, $city),
                            'duplicate' => true,
                        ];
                    }

                    throw new GameRuleViolation('duplicate_client_message_id', 'Message ID already used in another alliance.');
                }

                $rateKey = "alliance_chat:{$city->user_id}";
                if (RateLimiter::tooManyAttempts($rateKey, $rateLimit)) {
                    throw new GameRuleViolation('chat_rate_limited', 'You are sending messages too quickly.');
                }

                // Reserve the rate-limit slot atomically BEFORE inserting the message.
                RateLimiter::hit($rateKey, 60);

                try {
                    $message = AllianceMessage::query()->create([
                        'alliance_id' => $member->alliance_id,
                        'sender_user_id' => $city->user_id,
                        'sender_city_id' => $city->id,
                        'client_message_id' => $clientId,
                        'sender_name' => $city->name,
                        'sender_rank' => (int) $member->rank,
                        'body' => $body,
                        'created_at' => now(),
                    ]);
                } catch (QueryException $e) {
                    $raced = AllianceMessage::query()
                        ->where('sender_user_id', $city->user_id)
                        ->where('client_message_id', $clientId)
                        ->where('alliance_id', $member->alliance_id)
                        ->first();

                    if ($raced !== null) {
                        return [
                            'message' => $this->presentMessage($raced, $city),
                            'duplicate' => true,
                        ];
                    }

                    throw $e;
                }

                $member->last_active_at = now();
                $member->save();

                return [
                    'message' => $this->presentMessage($message, $city),
                    'duplicate' => false,
                ];
            });
        } catch (LockTimeoutException) {
            throw new GameRuleViolation('chat_rate_limited', 'You are sending messages too quickly.');
        }
    }

    /** Delete messages older than retention_days. Returns count deleted. */
    public function pruneExpired(): int
    {
        $retentionDays = max(1, (int) (GameConfig::chatConfig()['retention_days'] ?? 14));

        return (int) AllianceMessage::query()
            ->where('created_at', '<', now()->subDays($retentionDays))
            ->delete();
    }

    /**
     * Post a structured rally-opened announcement to alliance chat without consuming the leader's rate limit.
     * Stores `type = 'rally_open'` + `meta` for localized client rendering, plus a clean human-readable fallback `body`.
     */
    public function postRallyNotice(
        City $leader,
        int $allianceId,
        int $senderRank,
        int $rallyId,
        string $targetType,
        ?string $targetCityName,
        ?int $targetLevel,
        int $targetX,
        int $targetY,
        int $durationMinutes,
    ): AllianceMessage {
        if ($targetType === 'big_raider_camp') {
            $lvl = max(1, (int) ($targetLevel ?? 1));
            $fallbackTarget = "معسكر غزاة كبير (مستوى {$lvl})";
        } else {
            $fallbackTarget = $targetCityName !== null && trim($targetCityName) !== ''
                ? trim($targetCityName)
                : 'مدينة';
        }

        $body = "حشد جديد ضد {$fallbackTarget} ({$targetX}, {$targetY}) — الانطلاق خلال {$durationMinutes} د";

        return AllianceMessage::query()->create([
            'alliance_id' => $allianceId,
            'sender_user_id' => $leader->user_id,
            'sender_city_id' => $leader->id,
            'client_message_id' => "rally_open_{$rallyId}",
            'sender_name' => $leader->name,
            'sender_rank' => $senderRank,
            'type' => 'rally_open',
            'body' => $body,
            'meta' => [
                'rally_id' => $rallyId,
                'target_type' => $targetType,
                'target_level' => $targetLevel,
                'target_city_name' => $targetCityName,
                'target_x' => $targetX,
                'target_y' => $targetY,
                'duration_minutes' => $durationMinutes,
            ],
            'created_at' => now(),
        ]);
    }

    /** @return array<string, mixed> */
    public function presentMessage(AllianceMessage $message, City $viewerCity): array
    {
        return [
            'id' => (int) $message->id,
            'alliance_id' => (int) $message->alliance_id,
            'client_message_id' => $message->client_message_id,
            'sender_city_id' => (int) $message->sender_city_id,
            'sender_name' => $message->sender_name,
            'sender_rank' => (int) $message->sender_rank,
            'type' => $message->type ?: 'text',
            'body' => $message->body,
            'meta' => $message->meta,
            'is_mine' => (int) $message->sender_user_id === (int) $viewerCity->user_id,
            'created_at' => $message->created_at?->toIso8601String(),
        ];
    }

    /** @return list<int> */
    private function blockedUserIds(City $city): array
    {
        return PlayerBlock::query()
            ->where('user_id', $city->user_id)
            ->pluck('blocked_user_id')
            ->map(fn ($id) => (int) $id)
            ->values()
            ->all();
    }

    private function requireMember(City $city): AllianceMember
    {
        $member = AllianceMember::query()->where('city_id', $city->id)->first();
        if ($member === null) {
            throw new GameRuleViolation('not_in_alliance', 'You are not in an alliance.');
        }

        return $member;
    }
}
