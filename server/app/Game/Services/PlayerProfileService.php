<?php

namespace App\Game\Services;

use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\PlayerBlock;

/**
 * The public card of a player (Batch 15b). Read-only.
 * It only repeats what the map and alliance lists already show: troops, resources, shields,
 * gold, account name and last activity stay private, so it never replaces scouting.
 */
class PlayerProfileService
{
    /** @return array<string, mixed> */
    public function present(City $viewer, int $cityId): array
    {
        $city = City::query()
            ->with(['emir', 'allianceMember.alliance'])
            ->where('kingdom_id', $viewer->kingdom_id)
            ->find($cityId);

        if ($city === null) {
            throw new GameRuleViolation('unknown_player', 'Player not found.');
        }

        $member = $city->allianceMember;
        $alliance = $member?->alliance;

        return [
            'city_id' => (int) $city->id,
            'name' => $city->name,
            'x' => (int) $city->x,
            'y' => (int) $city->y,
            'palace_level' => (int) $city->palace_level,
            'power' => (int) $city->power,
            'emir_level' => (int) ($city->emir?->level ?? 1),
            'title_key' => $city->equipped_title,
            'alliance' => $alliance === null ? null : [
                'name' => $alliance->name,
                'tag' => $alliance->tag,
                'rank' => (int) $member->rank,
            ],
            'is_mine' => (int) $city->user_id === (int) $viewer->user_id,
            'is_blocked' => PlayerBlock::query()
                ->where('user_id', $viewer->user_id)
                ->where('blocked_user_id', $city->user_id)
                ->exists(),
        ];
    }
}
