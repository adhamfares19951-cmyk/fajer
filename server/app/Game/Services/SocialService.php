<?php

namespace App\Game\Services;

use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\Friendship;
use App\Models\PlayerBlock;
use App\Models\PrivateMessage;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Night 3 / stage 3: friends and private messages.
 *
 * Every number comes from config/game/social.php. Player-written text goes through
 * ContentModerationService, a blocked player gets the same answer as a stranger, and a player can
 * only ever read a conversation they are part of.
 */
class SocialService
{
    public function __construct(private readonly ContentModerationService $moderation) {}

    private function config(string $key, mixed $default = null): mixed
    {
        return config('game.social.'.$key, $default);
    }

    // ---------------------------------------------------------------- friends

    /** @return list<array<string, mixed>> */
    public function search(City $me, string $query): array
    {
        $q = trim($query);
        if (mb_strlen($q) < 2) {
            return [];
        }

        return City::query()
            ->where('kingdom_id', $me->kingdom_id)
            ->where('id', '!=', $me->id)
            ->where('name', 'like', '%'.$q.'%')
            ->orderByDesc('power')
            ->limit(20)
            ->get()
            ->map(fn (City $city) => $this->presentCity($city, $me))
            ->all();
    }

    /** @return array{accepted: list<array<string, mixed>>, incoming: list<array<string, mixed>>, outgoing: list<array<string, mixed>>} */
    public function friends(City $me): array
    {
        $rows = Friendship::query()
            ->where('city_id', $me->id)
            ->orWhere('friend_city_id', $me->id)
            ->get();

        $accepted = [];
        $incoming = [];
        $outgoing = [];

        foreach ($rows as $row) {
            $otherId = (int) $row->city_id === (int) $me->id ? (int) $row->friend_city_id : (int) $row->city_id;
            $other = City::query()->find($otherId);
            if ($other === null) {
                continue;
            }

            if ($row->status === Friendship::ACCEPTED) {
                $accepted[] = $this->presentCity($other, $me);
                continue;
            }

            if ((int) $row->requested_by_city_id === (int) $me->id) {
                $outgoing[] = $this->presentCity($other, $me);
            } else {
                $incoming[] = $this->presentCity($other, $me);
            }
        }

        return ['accepted' => $accepted, 'incoming' => $incoming, 'outgoing' => $outgoing];
    }

    public function request(City $me, int $cityId): void
    {
        $other = $this->otherCity($me, $cityId);
        $this->assertNotBlocked($me, $other);

        $existing = $this->pair($me, $other);
        if ($existing !== null) {
            throw new GameRuleViolation(
                $existing->status === Friendship::ACCEPTED ? 'already_friends' : 'request_pending',
                'This friendship already exists or is waiting.',
            );
        }

        $limit = (int) $this->config('max_pending_requests', 20);
        $pending = Friendship::query()
            ->where('status', Friendship::PENDING)
            ->where(fn ($q) => $q->where('city_id', $me->id)->orWhere('friend_city_id', $me->id))
            ->count();
        if ($pending >= $limit) {
            throw new GameRuleViolation('too_many_requests', 'Too many friendship requests are waiting.');
        }

        $friendLimit = (int) $this->config('max_friends', 50);
        if ($this->friendCount($me) >= $friendLimit) {
            throw new GameRuleViolation('friend_list_full', 'Your friend list is full.');
        }

        Friendship::query()->create([
            'city_id' => $me->id,
            'friend_city_id' => $other->id,
            'requested_by_city_id' => $me->id,
            'status' => Friendship::PENDING,
        ]);
    }

    public function accept(City $me, int $cityId): void
    {
        $row = $this->pair($me, $this->otherCity($me, $cityId));
        if ($row === null || $row->status === Friendship::ACCEPTED) {
            throw new GameRuleViolation('no_request', 'There is no request to accept.');
        }
        if ((int) $row->requested_by_city_id === (int) $me->id) {
            throw new GameRuleViolation('own_request', 'That request is yours.');
        }

        $friendLimit = (int) $this->config('max_friends', 50);
        if ($this->friendCount($me) >= $friendLimit) {
            throw new GameRuleViolation('friend_list_full', 'Your friend list is full.');
        }

        $row->status = Friendship::ACCEPTED;
        $row->accepted_at = now();
        $row->save();
    }

    public function decline(City $me, int $cityId): void
    {
        $row = $this->pair($me, $this->otherCity($me, $cityId));
        if ($row === null) {
            throw new GameRuleViolation('no_request', 'There is no request to decline.');
        }
        $row->delete();
    }

    public function removeFriend(City $me, int $cityId): void
    {
        $row = $this->pair($me, $this->otherCity($me, $cityId));
        if ($row === null) {
            throw new GameRuleViolation('not_friends', 'You are not friends.');
        }
        $row->delete();
    }

    public function isFriend(City $a, City $b): bool
    {
        $row = $this->pair($a, $b);

        return $row !== null && $row->status === Friendship::ACCEPTED;
    }

    // ---------------------------------------------------------------- messages

    public function policy(City $city): string
    {
        return (string) ($city->message_policy ?? $this->config('default_message_policy', 'friends_alliance'));
    }

    public function setPolicy(City $me, string $policy): void
    {
        if (! in_array($policy, ['everyone', 'friends_alliance', 'nobody'], true)) {
            throw new GameRuleViolation('invalid_policy', 'Unknown message policy.');
        }

        $me->message_policy = $policy;
        $me->save();
    }

    public function send(City $from, int $toCityId, string $body, string $clientId): PrivateMessage
    {
        $to = $this->otherCity($from, $toCityId);

        $max = (int) $this->config('message_max_length', 300);
        $text = trim($body);
        if ($text === '' || mb_strlen($text) > $max) {
            throw new GameRuleViolation('invalid_message', "A message must be 1 to {$max} characters.");
        }

        $this->moderation->assertCleanChat($text, 'message');

        if ($this->isBlocked($to, $from)) {
            // A blocked player is told the same thing a stranger is told.
            throw new GameRuleViolation('cannot_message', 'This player cannot receive your message.');
        }

        $this->assertMayMessage($from, $to);

        $perMinute = (int) $this->config('messages_per_minute', 10);
        $recent = PrivateMessage::query()
            ->where('sender_city_id', $from->id)
            ->where('created_at', '>=', Carbon::now()->subMinute())
            ->count();
        if ($recent >= $perMinute) {
            throw new GameRuleViolation('message_rate_limited', 'Too many messages. Slow down.');
        }

        $existing = PrivateMessage::query()
            ->where('sender_city_id', $from->id)
            ->where('client_message_id', $clientId)
            ->first();
        if ($existing !== null) {
            return $existing;
        }

        return PrivateMessage::query()->create([
            'kingdom_id' => $from->kingdom_id,
            'sender_city_id' => $from->id,
            'recipient_city_id' => $to->id,
            'client_message_id' => $clientId,
            'body' => $text,
        ]);
    }

    private function assertMayMessage(City $from, City $to): void
    {
        if ((int) $from->kingdom_id !== (int) $to->kingdom_id) {
            throw new GameRuleViolation('cannot_message', 'You can only message players of your kingdom.');
        }

        $policy = $this->policy($to);
        if ($policy === 'nobody') {
            throw new GameRuleViolation('cannot_message', 'This player cannot receive your message.');
        }

        if ($this->isFriend($from, $to)) {
            return;
        }

        $sameAlliance = $from->alliance_id !== null && (int) $from->alliance_id === (int) $to->alliance_id;
        if ($sameAlliance) {
            return;
        }

        if ($policy === 'friends_alliance') {
            throw new GameRuleViolation('cannot_message', 'This player cannot receive your message.');
        }

        // Only "everyone" is left: a stranger writes once their palace is high enough.
        $minPalace = (int) $this->config('min_palace_for_stranger_message', 5);
        if ((int) $from->palace_level < $minPalace) {
            throw new GameRuleViolation('palace_too_low', "Reach palace {$minPalace} to message strangers.");
        }
    }

    /** @return list<array<string, mixed>> */
    public function conversations(City $me): array
    {
        $rows = PrivateMessage::query()
            ->where('sender_city_id', $me->id)
            ->orWhere('recipient_city_id', $me->id)
            ->orderByDesc('id')
            ->limit(400)
            ->get();

        $seen = [];
        $out = [];
        foreach ($rows as $row) {
            $otherId = (int) $row->sender_city_id === (int) $me->id
                ? (int) $row->recipient_city_id
                : (int) $row->sender_city_id;
            if (isset($seen[$otherId])) {
                continue;
            }
            $seen[$otherId] = true;

            if ($this->isBlocked($me, City::query()->find($otherId))) {
                continue;
            }

            $unread = PrivateMessage::query()
                ->where('sender_city_id', $otherId)
                ->where('recipient_city_id', $me->id)
                ->whereNull('read_at')
                ->count();

            $other = City::query()->find($otherId);
            $out[] = [
                'city' => $other === null ? null : $this->presentCity($other, $me),
                'last_message' => mb_substr((string) $row->body, 0, 80),
                'last_at' => $row->created_at?->toIso8601String(),
                'unread' => $unread,
            ];
        }

        return $out;
    }

    /** @return array{messages: list<array<string, mixed>>, has_more: bool} */
    public function thread(City $me, int $otherCityId, ?int $beforeId = null): array
    {
        $other = $this->otherCity($me, $otherCityId);
        $limit = 50;

        $query = PrivateMessage::query()
            ->where(fn ($q) => $q
                ->where('sender_city_id', $me->id)->where('recipient_city_id', $other->id))
            ->orWhere(fn ($q) => $q
                ->where('sender_city_id', $other->id)->where('recipient_city_id', $me->id))
            ->orderByDesc('id')
            ->limit($limit + 1);

        if ($beforeId !== null) {
            $query->where('id', '<', $beforeId);
        }

        $rows = $query->get();
        $hasMore = $rows->count() > $limit;

        return [
            'messages' => $rows->take($limit)->reverse()->values()->map(fn (PrivateMessage $m) => [
                'id' => (int) $m->id,
                'mine' => (int) $m->sender_city_id === (int) $me->id,
                'body' => $m->body,
                'read_at' => $m->read_at?->toIso8601String(),
                'created_at' => $m->created_at?->toIso8601String(),
            ])->all(),
            'has_more' => $hasMore,
        ];
    }

    public function markThreadRead(City $me, int $otherCityId): int
    {
        $other = $this->otherCity($me, $otherCityId);

        return PrivateMessage::query()
            ->where('sender_city_id', $other->id)
            ->where('recipient_city_id', $me->id)
            ->whereNull('read_at')
            ->update(['read_at' => now()]);
    }

    /** Unread messages for the badge. A player I blocked is hidden from my list, so never counted. */
    public function unreadCount(City $me): int
    {
        return PrivateMessage::query()
            ->where('recipient_city_id', $me->id)
            ->whereNull('read_at')
            ->whereNotIn('sender_city_id', City::query()
                ->select('id')
                ->whereIn('user_id', PlayerBlock::query()
                    ->select('blocked_user_id')
                    ->where('user_id', $me->user_id)))
            ->count();
    }

    // ---------------------------------------------------------------- helpers

    private function presentCity(City $city, City $viewer): array
    {
        return [
            'id' => (int) $city->id,
            'name' => $city->name,
            'power' => (int) $city->power,
            'palace_level' => (int) $city->palace_level,
            'alliance_id' => $city->alliance_id === null ? null : (int) $city->alliance_id,
            'alliance_tag' => $city->alliance_id === null
                ? null
                : \App\Models\Alliance::query()->whereKey($city->alliance_id)->value('tag'),
            'last_seen' => $this->lastSeen($city),
            'is_friend' => $this->isFriend($viewer, $city),
        ];
    }

    /** Coarse on purpose: never an exact time. */
    private function lastSeen(City $city): string
    {
        $seen = $city->last_active_at ?? $city->updated_at;
        if ($seen === null) {
            return 'long_ago';
        }

        $minutes = Carbon::parse($seen)->diffInMinutes(now());
        if ($minutes < 60) {
            return 'today';
        }
        if ($minutes < 60 * 24) {
            return 'today';
        }
        if ($minutes < 60 * 24 * 3) {
            return 'days_1_3';
        }
        if ($minutes < 60 * 24 * 7) {
            return 'days_3_7';
        }

        return 'long_ago';
    }

    private function friendCount(City $me): int
    {
        return Friendship::query()
            ->where('status', Friendship::ACCEPTED)
            ->where(fn ($q) => $q->where('city_id', $me->id)->orWhere('friend_city_id', $me->id))
            ->count();
    }

    private function pair(City $a, City $b): ?Friendship
    {
        return Friendship::query()
            ->where(fn ($q) => $q
                ->where('city_id', $a->id)->where('friend_city_id', $b->id))
            ->orWhere(fn ($q) => $q
                ->where('city_id', $b->id)->where('friend_city_id', $a->id))
            ->first();
    }

    private function isBlocked(City $blocker, ?City $other): bool
    {
        if ($other === null) {
            return false;
        }

        return PlayerBlock::query()
            ->where('user_id', $blocker->user_id)
            ->where('blocked_user_id', $other->user_id)
            ->exists();
    }

    private function assertNotBlocked(City $me, City $other): void
    {
        if ($this->isBlocked($me, $other) || $this->isBlocked($other, $me)) {
            throw new GameRuleViolation('blocked', 'This player cannot be added.');
        }
    }

    private function otherCity(City $me, int $cityId): City
    {
        if ($cityId === (int) $me->id) {
            throw new GameRuleViolation('self_target', 'That is your own city.');
        }

        $city = City::query()->find($cityId);
        if ($city === null || (int) $city->kingdom_id !== (int) $me->kingdom_id) {
            throw new GameRuleViolation('city_not_found', 'No such city in your kingdom.');
        }

        return $city;
    }
}
