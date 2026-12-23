<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\PlayerBlock;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/** The settings screen: notification switches and the block list. Both belong to the account. */
class PlayerSettingsService
{
    /** @return array{notifications: array<string, bool>, blocked: list<array{city_id: int, city_name: string}>} */
    public function present(User $user): array
    {
        $muted = $user->muted_notifications ?? [];
        $notifications = [];
        foreach (GameConfig::settingsConfig()['notification_types'] as $type) {
            $notifications[$type] = ! in_array($type, $muted, true);
        }

        $blocked = PlayerBlock::query()
            ->where('user_id', $user->id)
            ->with('blockedUser.cities')
            ->latest('id')
            ->get()
            ->map(fn (PlayerBlock $b) => $b->blockedUser?->cities->sortBy('id')->first())
            ->filter()
            ->map(fn (City $c) => ['city_id' => $c->id, 'city_name' => $c->name])
            ->values()
            ->all();

        return ['notifications' => $notifications, 'blocked' => $blocked];
    }

    /** @param array<string, bool> $switches */
    public function setNotifications(User $user, array $switches): void
    {
        $muted = $user->muted_notifications ?? [];
        foreach (GameConfig::settingsConfig()['notification_types'] as $type) {
            if (array_key_exists($type, $switches)) {
                $muted = array_diff($muted, [$type]);
                if (! $switches[$type]) {
                    $muted[] = $type;
                }
            }
        }

        $user->muted_notifications = array_values($muted);
        $user->save();
    }

    public function block(User $user, int $cityId): void
    {
        $target = City::query()->find($cityId);
        if ($target === null) {
            throw new GameRuleViolation('unknown_player', 'Player not found.');
        }
        if ((int) $target->user_id === (int) $user->id) {
            throw new GameRuleViolation('cannot_block_self', 'You cannot block yourself.');
        }

        DB::transaction(function () use ($user, $target) {
            User::query()->lockForUpdate()->findOrFail($user->id);
            $mine = PlayerBlock::query()->where('user_id', $user->id);
            if ((clone $mine)->where('blocked_user_id', $target->user_id)->exists()) {
                return;
            }
            if ($mine->count() >= (int) GameConfig::settingsConfig()['max_blocks']) {
                throw new GameRuleViolation('block_list_full', 'Your block list is full.');
            }

            PlayerBlock::create(['user_id' => $user->id, 'blocked_user_id' => $target->user_id]);
        });
    }

    public function unblock(User $user, int $cityId): void
    {
        $userId = City::query()->whereKey($cityId)->value('user_id');

        PlayerBlock::query()
            ->where('user_id', $user->id)
            ->where('blocked_user_id', $userId)
            ->delete();
    }
}
