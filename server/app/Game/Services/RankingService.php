<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Models\Alliance;
use App\Models\AllianceMember;
use App\Models\City;
use Illuminate\Support\Facades\DB;

/**
 * Read-only kingdom leaderboards (أقوى المدن وأقوى الأحلاف) — Batch 19.
 *
 * Strictly scoped to the player's kingdom with zero side effects.
 */
class RankingService
{
    public function topLimit(): int
    {
        return max(1, (int) (GameConfig::rankingsConfig()['rankings_top'] ?? 100));
    }

    /**
     * Top cities by server-computed `cities.power` within $city's kingdom, plus the player's own rank.
     *
     * @return array{type: string, limit: int, entries: list<array<string, mixed>>, my_entry: array<string, mixed>}
     */
    public function cities(City $city): array
    {
        $limit = $this->topLimit();
        $kingdomId = (int) $city->kingdom_id;

        $topRows = City::query()
            ->where('kingdom_id', $kingdomId)
            ->orderByDesc('power')
            ->orderBy('id')
            ->limit($limit)
            ->get(['id', 'name', 'power', 'palace_level']);

        $entries = [];
        $myEntry = null;
        $rank = 1;
        foreach ($topRows as $row) {
            $isMe = (int) $row->id === (int) $city->id;
            $item = [
                'rank' => $rank++,
                'city_id' => (int) $row->id,
                'name' => $row->name,
                'power' => (int) $row->power,
                'palace_level' => (int) $row->palace_level,
                'is_me' => $isMe,
            ];
            $entries[] = $item;
            if ($isMe) {
                $myEntry = $item;
            }
        }

        if ($myEntry === null) {
            $ahead = City::query()
                ->where('kingdom_id', $kingdomId)
                ->where(function ($q) use ($city) {
                    $q->where('power', '>', (int) $city->power)
                        ->orWhere(function ($q2) use ($city) {
                            $q2->where('power', (int) $city->power)
                                ->where('id', '<', (int) $city->id);
                        });
                })
                ->count();

            $myEntry = [
                'rank' => $ahead + 1,
                'city_id' => (int) $city->id,
                'name' => $city->name,
                'power' => (int) $city->power,
                'palace_level' => (int) $city->palace_level,
                'is_me' => true,
            ];
        }

        return [
            'type' => 'cities',
            'limit' => $limit,
            'entries' => $entries,
            'my_entry' => $myEntry,
        ];
    }

    /**
     * Top alliances in $city's kingdom ranked by live sum of members' city power, plus the player's alliance rank.
     *
     * @return array{type: string, limit: int, entries: list<array<string, mixed>>, my_entry: array<string, mixed>|null}
     */
    public function alliances(City $city): array
    {
        $limit = $this->topLimit();
        $kingdomId = (int) $city->kingdom_id;
        $myAllianceId = AllianceMember::query()
            ->where('city_id', $city->id)
            ->value('alliance_id');

        $all = Alliance::query()
            ->where('alliances.kingdom_id', $kingdomId)
            ->leftJoin('alliance_members', 'alliance_members.alliance_id', '=', 'alliances.id')
            ->leftJoin('cities', 'cities.id', '=', 'alliance_members.city_id')
            ->groupBy('alliances.id', 'alliances.name', 'alliances.tag')
            ->select([
                'alliances.id',
                'alliances.name',
                'alliances.tag',
                DB::raw('COUNT(alliance_members.id) as members_count'),
                DB::raw('COALESCE(SUM(cities.power), 0) as total_power'),
            ])
            ->orderByDesc('total_power')
            ->orderBy('alliances.id')
            ->get();

        $entries = [];
        $myEntry = null;
        $rank = 1;

        foreach ($all as $row) {
            $isMine = $myAllianceId !== null && (int) $row->id === (int) $myAllianceId;
            $item = [
                'rank' => $rank,
                'alliance_id' => (int) $row->id,
                'name' => $row->name,
                'tag' => $row->tag,
                'members_count' => (int) $row->members_count,
                'power' => (int) $row->total_power,
                'is_mine' => $isMine,
            ];
            if ($rank <= $limit) {
                $entries[] = $item;
            }
            if ($isMine) {
                $myEntry = $item;
            }
            $rank++;
        }

        return [
            'type' => 'alliances',
            'limit' => $limit,
            'entries' => $entries,
            'my_entry' => $myEntry,
        ];
    }
}
