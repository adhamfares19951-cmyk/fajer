<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\Alliance;
use App\Models\AllianceEvent;
use App\Models\AllianceHelp;
use App\Models\AllianceJoinRequest;
use App\Models\AllianceMember;
use App\Models\AllianceTech;
use App\Models\City;
use App\Models\HeroRecruitState;
use App\Models\March;
use App\Models\PlayerBlock;
use App\Models\Rally;
use App\Models\TimedAction;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Alliance system: creation (dinar), R1-R5 ranks + 7-day auto leadership transfer,
 * timer help (1% or 60s, max 10), donations + alliance tech (via BonusResolver),
 * and honor-only Alliance Shop (CLAUDE.md §13).
 */
class AllianceService
{
    public function __construct(
        private readonly ResourceService $resources,
        private readonly EmirService $emir,
        private readonly GemService $gems,
    ) {}

    /**
     * Search / list alliances in the city's kingdom.
     *
     * @return list<array<string, mixed>>
     */
    public function listAlliances(City $city, ?string $search = null): array
    {
        $query = Alliance::query()
            ->where('kingdom_id', $city->kingdom_id)
            ->withCount('members')
            ->orderByDesc('power')
            ->limit(40);

        if ($search !== null && trim($search) !== '') {
            $term = trim($search);
            $query->where(function ($q) use ($term) {
                $q->where('name', 'like', "%{$term}%")
                    ->orWhere('tag', 'like', "%{$term}%");
            });
        }

        $pendingIds = AllianceJoinRequest::query()
            ->where('city_id', $city->id)
            ->where('status', AllianceJoinRequest::STATUS_PENDING)
            ->pluck('alliance_id')
            ->all();

        $maxMembers = (int) GameConfig::allianceConfig()['max_members'];

        return $query->get()->map(fn (Alliance $a) => [
            'id' => $a->id,
            'name' => $a->name,
            'tag' => $a->tag,
            'emblem' => $a->emblem,
            'join_mode' => $a->join_mode,
            'description' => $a->description,
            'min_palace_level' => $a->min_palace_level,
            'min_power' => $a->min_power,
            'lacks' => $this->joinShortfall($city, $a),
            'power' => (int) $a->power,
            'members_count' => (int) $a->members_count,
            'max_members' => $maxMembers,
            'requested' => in_array($a->id, $pendingIds, true),
        ])->values()->all();
    }


    /**
     * Night 3 / stage 7: the donation ranking, this week and all time.
     *
     * @return array{week_start: string, recorded_from: string|null, week: array<int, array<string, mixed>>, total: array<int, array<string, mixed>>, me: array<string, mixed>}
     */
    public function donationRanking(City $viewer): array
    {
        $member = $this->requireMember($viewer);
        $alliance = Alliance::query()->findOrFail($member->alliance_id);
        $tz = $viewer->kingdom->timezone;
        $weekStart = now($tz)->startOfWeek()->toDateString();

        $members = AllianceMember::query()
            ->where('alliance_id', $alliance->id)
            ->with('city')
            ->get();

        $weekRows = DB::table('alliance_donation_weeks')
            ->where('alliance_id', $alliance->id)
            ->where('week_start', $weekStart)
            ->pluck('amount', 'city_id');

        $week = $members
            ->map(fn (AllianceMember $m) => [
                'city_id' => (int) $m->city_id,
                'name' => (string) ($m->city?->name ?? ''),
                'amount' => (int) ($weekRows[$m->city_id] ?? 0),
            ])
            ->sortByDesc('amount')
            ->values()
            ->all();

        $total = $members
            ->map(fn (AllianceMember $m) => [
                'city_id' => (int) $m->city_id,
                'name' => (string) ($m->city?->name ?? ''),
                'amount' => (int) $m->total_donated,
            ])
            ->sortByDesc('amount')
            ->values()
            ->all();

        $recordedFrom = DB::table('alliance_donation_weeks')
            ->where('alliance_id', $alliance->id)
            ->min('week_start');

        $me = [
            'week' => (int) ($weekRows[$viewer->id] ?? 0),
            'total' => (int) $member->total_donated,
        ];

        return [
            'week_start' => $weekStart,
            'recorded_from' => $recordedFrom === null ? null : (string) $recordedFrom,
            'week' => $week,
            'total' => $total,
            'me' => $me,
        ];
    }

    /** Create a new alliance using dinar (never gold). */
    public function create(
        City $city,
        string $name,
        string $tag,
        string $emblem,
        string $joinMode = Alliance::JOIN_OPEN,
        ?string $description = null,
    ): Alliance {
        $cfg = GameConfig::allianceConfig();
        $name = trim($name);
        $tag = mb_strtoupper(trim($tag));

        $moderation = app(ContentModerationService::class);
        $moderation->assertClean($name, 'alliance_name');
        $moderation->assertClean($tag, 'alliance_tag');
        $moderation->assertClean($description, 'alliance_description');

        if (mb_strlen($tag) !== (int) $cfg['tag_length']) {
            throw new GameRuleViolation('invalid_tag', 'Alliance tag must be exactly 3 characters.');
        }

        if (! in_array($emblem, $cfg['emblems'], true)) {
            throw new GameRuleViolation('invalid_emblem', 'Unknown alliance emblem.');
        }

        if (! in_array($joinMode, $cfg['join_modes'], true)) {
            throw new GameRuleViolation('invalid_join_mode', 'Invalid join mode.');
        }

        $costDinar = (int) $cfg['create_cost_dinar'];

        return DB::transaction(function () use ($city, $name, $tag, $emblem, $joinMode, $description, $costDinar, $cfg) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            if (AllianceMember::query()->where('city_id', $city->id)->exists()) {
                throw new GameRuleViolation('already_in_alliance', 'You are already in an alliance.');
            }

            if ($city->alliance_cooldown_until !== null && $city->alliance_cooldown_until->isFuture()) {
                throw new GameRuleViolation('alliance_cooldown', 'You must wait 24 hours after leaving or being kicked before founding an alliance.');
            }

            if (Alliance::query()->where('kingdom_id', $city->kingdom_id)->where('tag', $tag)->exists()) {
                throw new GameRuleViolation('tag_taken', 'That 3-letter tag is already taken.');
            }

            if (Alliance::query()->where('kingdom_id', $city->kingdom_id)->where('name', $name)->exists()) {
                throw new GameRuleViolation('name_taken', 'That alliance name is already taken.');
            }

            $live = $this->resources->current($city);
            if (($live['dinar']['amount'] ?? 0.0) < $costDinar) {
                throw new GameRuleViolation('not_enough_resources', 'Not enough dinar to found an alliance.');
            }

            $this->resources->change($city, 'dinar', -$costDinar, 'alliance_create');

            $alliance = Alliance::create([
                'kingdom_id' => $city->kingdom_id,
                'name' => $name,
                'tag' => $tag,
                'emblem' => $emblem,
                'join_mode' => $joinMode,
                'leader_city_id' => $city->id,
                'description' => $description !== null ? trim($description) : null,
                'power' => $city->power,
            ]);

            AllianceMember::create([
                'alliance_id' => $alliance->id,
                'city_id' => $city->id,
                'rank' => AllianceMember::RANK_R5,
                'honor_points' => 0,
                'last_active_at' => now(),
                'joined_at' => now(),
            ]);

            foreach (array_keys($cfg['techs']) as $techKey) {
                AllianceTech::create([
                    'alliance_id' => $alliance->id,
                    'tech_key' => $techKey,
                    'level' => 0,
                    'xp' => 0,
                ]);
            }

            AllianceJoinRequest::query()->where('city_id', $city->id)->delete();

            $this->logEvent($alliance, 'created', $city->name, ['tag' => $tag]);

            return $alliance;
        });
    }

    /**
     * Join an open alliance immediately, or submit a join request for an approval alliance.
     *
     * @return array{status: string, alliance_id: int}
     */
    public function join(City $city, Alliance $alliance): array
    {
        if ((int) $alliance->kingdom_id !== (int) $city->kingdom_id) {
            throw new GameRuleViolation('different_kingdom', 'Alliance is in another kingdom.');
        }

        $maxMembers = (int) GameConfig::allianceConfig()['max_members'];

        return DB::transaction(function () use ($city, $alliance, $maxMembers) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $alliance = Alliance::query()->lockForUpdate()->findOrFail($alliance->id);

            if (AllianceMember::query()->where('city_id', $city->id)->exists()) {
                throw new GameRuleViolation('already_in_alliance', 'You are already in an alliance.');
            }

            if ($city->alliance_cooldown_until !== null && $city->alliance_cooldown_until->isFuture()) {
                throw new GameRuleViolation('alliance_cooldown', 'You must wait 24 hours after leaving or being kicked before joining another alliance.');
            }

            if ($alliance->members()->count() >= $maxMembers) {
                throw new GameRuleViolation('alliance_full', 'This alliance is full.');
            }

            // Night 3 / stage 7: the alliance's own floor, for a direct join and for a request.
            $this->assertJoinRequirements($city, $alliance);

            if ($alliance->join_mode === Alliance::JOIN_APPROVAL) {
                AllianceJoinRequest::query()->updateOrCreate(
                    ['alliance_id' => $alliance->id, 'city_id' => $city->id],
                    ['status' => AllianceJoinRequest::STATUS_PENDING],
                );

                return ['status' => 'requested', 'alliance_id' => $alliance->id];
            }

            AllianceMember::create([
                'alliance_id' => $alliance->id,
                'city_id' => $city->id,
                'rank' => AllianceMember::RANK_R1,
                'honor_points' => 0,
                'last_active_at' => now(),
                'joined_at' => now(),
            ]);

            AllianceJoinRequest::query()->where('city_id', $city->id)->delete();
            $this->syncAlliancePower($alliance);
            $this->resources->recalculate($city);
            $this->logEvent($alliance, 'joined', $city->name);

            return ['status' => 'joined', 'alliance_id' => $alliance->id];
        });
    }


    /**
     * Night 3 / stage 7: the alliance's floor on palace level and power.
     * The error carries what the player still needs, so the app can say it plainly.
     */
    public function assertJoinRequirements(City $city, Alliance $alliance): void
    {
        $minPalace = $alliance->min_palace_level;
        if ($minPalace !== null && (int) $city->palace_level < (int) $minPalace) {
            throw new GameRuleViolation(
                'alliance_palace_too_low',
                "This alliance asks for Palace {$minPalace} or higher.",
            );
        }

        $minPower = $alliance->min_power;
        if ($minPower !== null && (int) $city->power < (int) $minPower) {
            throw new GameRuleViolation(
                'alliance_power_too_low',
                "This alliance asks for {$minPower} power or more.",
            );
        }
    }

    /** What this player is still short of, for the card in the search list. */
    public function joinShortfall(City $city, Alliance $alliance): array
    {
        $out = [];

        if ($alliance->min_palace_level !== null && (int) $city->palace_level < (int) $alliance->min_palace_level) {
            $out['palace_level'] = (int) $alliance->min_palace_level - (int) $city->palace_level;
        }

        if ($alliance->min_power !== null && (int) $city->power < (int) $alliance->min_power) {
            $out['power'] = (int) $alliance->min_power - (int) $city->power;
        }

        return $out;
    }

    /**
     * Night 3 / stage 7: R4 or R5 edits the description, the join mode and the floor.
     *
     * @param  array{description?: string|null, join_mode?: string|null, min_palace_level?: int|null, min_power?: int|null}  $data
     */
    public function updateSettings(City $actor, Alliance $alliance, array $data): Alliance
    {
        return DB::transaction(function () use ($actor, $alliance, $data) {
            $member = $this->requireMember($actor, lock: true);
            if ((int) $member->alliance_id !== (int) $alliance->id) {
                throw new GameRuleViolation('not_in_alliance', 'You are not in this alliance.');
            }
            if ((int) $member->rank < AllianceMember::RANK_R4) {
                throw new GameRuleViolation('insufficient_rank', 'Requires R4 or R5 rank.');
            }

            $alliance = Alliance::query()->lockForUpdate()->findOrFail($alliance->id);

            if (array_key_exists('description', $data)) {
                $description = $data['description'];
                if ($description !== null && trim((string) $description) !== '') {
                    app(ContentModerationService::class)->assertClean((string) $description, 'description');
                    $alliance->description = mb_substr(trim((string) $description), 0, 200);
                } else {
                    $alliance->description = null;
                }
            }

            if (array_key_exists('join_mode', $data) && $data['join_mode'] !== null) {
                $modes = (array) GameConfig::allianceConfig()['join_modes'];
                if (! in_array((string) $data['join_mode'], $modes, true)) {
                    throw new GameRuleViolation('invalid_join_mode', 'Unknown join mode.');
                }
                $alliance->join_mode = (string) $data['join_mode'];
            }

            if (array_key_exists('min_palace_level', $data)) {
                $value = $data['min_palace_level'];
                if ($value === null || (int) $value <= 0) {
                    $alliance->min_palace_level = null;
                } else {
                    $maxPalace = (int) GameConfig::building('palace')['max'];
                    if ((int) $value > $maxPalace) {
                        throw new GameRuleViolation('invalid_min_palace', "The Palace cap is {$maxPalace}.");
                    }
                    $alliance->min_palace_level = (int) $value;
                }
            }

            if (array_key_exists('min_power', $data)) {
                $value = $data['min_power'];
                $alliance->min_power = $value === null || (int) $value <= 0 ? null : (int) $value;
            }

            $alliance->save();

            $this->logEvent($alliance, 'settings_changed', (string) $actor->name, [
                'join_mode' => $alliance->join_mode,
                'min_palace_level' => $alliance->min_palace_level,
                'min_power' => $alliance->min_power,
            ]);

            return $alliance;
        });
    }

    /** Approve or reject a pending join request (requires R4 or R5). */
    public function respondRequest(City $actor, AllianceJoinRequest $request, bool $approve): void
    {
        $maxMembers = (int) GameConfig::allianceConfig()['max_members'];

        DB::transaction(function () use ($actor, $request, $approve, $maxMembers) {
            $actorMember = $this->requireMember($actor, lock: true);
            if ($actorMember->rank < AllianceMember::RANK_R4) {
                throw new GameRuleViolation('insufficient_rank', 'Requires R4 or R5 rank.');
            }

            $req = AllianceJoinRequest::query()->lockForUpdate()->findOrFail($request->id);
            if ((int) $req->alliance_id !== (int) $actorMember->alliance_id || $req->status !== AllianceJoinRequest::STATUS_PENDING) {
                throw new GameRuleViolation('invalid_request', 'Join request is no longer pending.');
            }

            $alliance = Alliance::query()->lockForUpdate()->findOrFail($actorMember->alliance_id);
            $this->touchActive($actorMember);

            if (! $approve) {
                $req->status = AllianceJoinRequest::STATUS_REJECTED;
                $req->save();

                return;
            }

            if ($alliance->members()->count() >= $maxMembers) {
                throw new GameRuleViolation('alliance_full', 'This alliance is full.');
            }

            $applicant = City::query()->lockForUpdate()->findOrFail($req->city_id);
            if (AllianceMember::query()->where('city_id', $applicant->id)->exists()) {
                $req->delete();
                throw new GameRuleViolation('already_in_alliance', 'Player already joined another alliance.');
            }
            if ($applicant->alliance_cooldown_until !== null && $applicant->alliance_cooldown_until->isFuture()) {
                throw new GameRuleViolation('alliance_cooldown', 'Applicant is still on a 24-hour alliance rejoin cooldown.');
            }

            // Night 3 / stage 7: the floor is checked again at approval, not only when they asked.
            $this->assertJoinRequirements($applicant, $alliance);

            AllianceMember::create([
                'alliance_id' => $alliance->id,
                'city_id' => $applicant->id,
                'rank' => AllianceMember::RANK_R1,
                'honor_points' => 0,
                'last_active_at' => now(),
                'joined_at' => now(),
            ]);

            AllianceJoinRequest::query()->where('city_id', $applicant->id)->delete();
            $this->syncAlliancePower($alliance);
            $this->resources->recalculate($applicant);
            $this->logEvent($alliance, 'joined', $applicant->name);
        });
    }

    /** Change a member's rank (R1..R4). Requires R5. */
    public function setRank(City $actor, AllianceMember $target, int $newRank): void
    {
        if ($newRank < AllianceMember::RANK_R1 || $newRank > AllianceMember::RANK_R4) {
            throw new GameRuleViolation('invalid_rank', 'Rank must be between R1 and R4 (use transfer-leadership for R5).');
        }

        DB::transaction(function () use ($actor, $target, $newRank) {
            $actorMember = $this->requireMember($actor, lock: true);
            $alliance = Alliance::query()->lockForUpdate()->findOrFail($actorMember->alliance_id);
            $this->checkInactiveLeader($alliance);
            $actorMember->refresh();

            if ($actorMember->rank < AllianceMember::RANK_R5) {
                throw new GameRuleViolation('insufficient_rank', 'Only the R5 leader can change member ranks.');
            }

            $target = AllianceMember::query()->lockForUpdate()->findOrFail($target->id);
            if ((int) $target->alliance_id !== (int) $alliance->id || (int) $target->id === (int) $actorMember->id) {
                throw new GameRuleViolation('invalid_target', 'Invalid target member.');
            }

            $target->rank = $newRank;
            $target->save();
            $this->touchActive($actorMember);

            $targetCity = City::query()->find($target->city_id);
            $this->logEvent($alliance, 'promoted', $targetCity?->name ?? 'Member', ['rank' => $newRank]);
        });
    }

    /** Kick a lower-ranked member (requires R4 or R5, and actor rank > target rank). */
    public function kick(City $actor, AllianceMember $target): void
    {
        // Settle any due incoming PvP attacks on the kicked member or hosts they reinforce BEFORE membership changes.
        $affectedHostIds = March::query()
            ->where('city_id', $target->city_id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_GARRISONED])
            ->whereNotNull('target_city_id')
            ->pluck('target_city_id')
            ->all();
        $affectedHostIds[] = (int) $target->city_id;
        app(MarchService::class)->resolveDueAttacksOnCities($affectedHostIds);

        $kickedCityId = null;

        DB::transaction(function () use ($actor, $target, &$kickedCityId) {
            $actorMember = $this->requireMember($actor, lock: true);
            $alliance = Alliance::query()->lockForUpdate()->findOrFail($actorMember->alliance_id);
            $this->checkInactiveLeader($alliance);
            $actorMember->refresh();

            if ($actorMember->rank < AllianceMember::RANK_R4) {
                throw new GameRuleViolation('insufficient_rank', 'Requires R4 or R5 rank to kick members.');
            }

            $target = AllianceMember::query()->lockForUpdate()->findOrFail($target->id);
            if ((int) $target->alliance_id !== (int) $alliance->id || $actorMember->rank <= $target->rank) {
                throw new GameRuleViolation('insufficient_rank', 'Cannot kick a member of equal or higher rank.');
            }

            $targetCity = City::query()->lockForUpdate()->find($target->city_id);
            $kickedCityId = $targetCity?->id ?? (int) $target->city_id;
            $target->delete();
            $this->touchActive($actorMember);
            $this->syncAlliancePower($alliance);

            if ($targetCity !== null) {
                $cooldownHours = (int) (GameConfig::allianceConfig()['rejoin_cooldown_hours'] ?? 24);
                $targetCity->alliance_cooldown_until = now()->addHours($cooldownHours);
                $targetCity->save();
                $this->resources->recalculate($targetCity);
            }
            $this->logEvent($alliance, 'kicked', $targetCity?->name ?? 'Member');
        });

        // Items 15 & 17: Return reinforcements in both directions in a separate lock-ordered transaction.
        if ($kickedCityId !== null) {
            app(MarchService::class)->returnReinforcementsForCity($kickedCityId);
            app(RallyService::class)->handleMemberLeftAlliance($kickedCityId);
        }
    }

    /** Transfer R5 leadership to another member (current leader becomes R4). */
    public function transferLeadership(City $actor, AllianceMember $target): void
    {
        DB::transaction(function () use ($actor, $target) {
            $actorMember = $this->requireMember($actor, lock: true);
            $alliance = Alliance::query()->lockForUpdate()->findOrFail($actorMember->alliance_id);
            $this->checkInactiveLeader($alliance);
            $actorMember->refresh();

            if ($actorMember->rank < AllianceMember::RANK_R5) {
                throw new GameRuleViolation('insufficient_rank', 'Only the R5 leader can transfer leadership.');
            }

            $target = AllianceMember::query()->lockForUpdate()->findOrFail($target->id);
            if ((int) $target->alliance_id !== (int) $alliance->id || (int) $target->id === (int) $actorMember->id) {
                throw new GameRuleViolation('invalid_target', 'Select another member of your alliance.');
            }

            $actorMember->rank = AllianceMember::RANK_R4;
            $actorMember->last_active_at = now();
            $actorMember->save();

            $target->rank = AllianceMember::RANK_R5;
            $target->save();

            $alliance->leader_city_id = $target->city_id;
            $alliance->save();

            $targetCity = City::query()->find($target->city_id);
            $this->logEvent($alliance, 'leader_transferred', $targetCity?->name ?? 'Member', ['reason' => 'manual']);
        });
    }

    /** Leave current alliance (auto-transfers leadership if R5 leaves, or disbands if last member). */
    public function leave(City $city): void
    {
        // Settle any due incoming PvP attacks on this city or hosts it reinforces BEFORE membership changes.
        $affectedHostIds = March::query()
            ->where('city_id', $city->id)
            ->where('purpose', March::PURPOSE_REINFORCE)
            ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_GARRISONED])
            ->whereNotNull('target_city_id')
            ->pluck('target_city_id')
            ->all();
        $affectedHostIds[] = (int) $city->id;
        app(MarchService::class)->resolveDueAttacksOnCities($affectedHostIds);

        // Batch 20b Point 2: Cancel pre-launch rallies & withdraw from gathering rallies BEFORE
        // the alliance can be dissolved; post-launch rallies continue even if the alliance dissolves.
        app(RallyService::class)->handleMemberLeftAlliance($city->id);

        DB::transaction(function () use ($city) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $member = $this->requireMember($city, lock: true);
            $alliance = Alliance::query()->lockForUpdate()->findOrFail($member->alliance_id);
            $wasLeader = $member->rank === AllianceMember::RANK_R5;

            $member->delete();

            $cooldownHours = (int) (GameConfig::allianceConfig()['rejoin_cooldown_hours'] ?? 24);
            $city->alliance_cooldown_until = now()->addHours($cooldownHours);
            $city->save();

            // Pick successor strictly by highest rank (R4 -> R3 -> R2 -> R1), then most recently active (last_active_at).
            $remaining = AllianceMember::query()
                ->where('alliance_id', $alliance->id)
                ->orderByDesc('rank')
                ->orderByDesc('last_active_at')
                ->orderBy('id')
                ->first();

            if ($remaining === null) {
                $alliance->delete();
            } else {
                if ($wasLeader) {
                    $remaining->rank = AllianceMember::RANK_R5;
                    $remaining->save();
                    $alliance->leader_city_id = $remaining->city_id;
                    $alliance->save();
                }
                $this->syncAlliancePower($alliance);
                $this->logEvent($alliance, 'left', $city->name);
            }

            $this->resources->recalculate($city);
        });

        // Items 15 & 17: Return reinforcements in both directions in a separate lock-ordered transaction.
        app(MarchService::class)->returnReinforcementsForCity($city->id);
        app(RallyService::class)->handleMemberLeftAlliance($city->id);
    }

    /**
     * Auto-transfer leadership if the R5 leader has been inactive for >= 7 days.
     *
     * Successor rule (CLAUDE.md §13): highest rank first (R4 -> R3 -> R2 -> R1),
     * and within that rank the MOST ACTIVE member defined strictly by `last_active_at DESC`
     * (most recent login/action — NOT donation total), with `id ASC` as deterministic tie-breaker.
     */
    public function checkInactiveLeader(Alliance $alliance, ?Carbon $now = null): bool
    {
        $now ??= now();
        $days = (int) GameConfig::allianceConfig()['leader_inactive_days'];
        $cutoff = $now->copy()->subDays($days);

        $leader = AllianceMember::query()
            ->where('alliance_id', $alliance->id)
            ->where('rank', AllianceMember::RANK_R5)
            ->first();

        if ($leader === null || $leader->last_active_at === null || $leader->last_active_at->gt($cutoff)) {
            return false;
        }

        // Strict rank cascade (R4 -> R3 -> R2 -> R1), most recently active by last_active_at.
        $successor = AllianceMember::query()
            ->where('alliance_id', $alliance->id)
            ->where('id', '!=', $leader->id)
            ->orderByDesc('rank')
            ->orderByDesc('last_active_at')
            ->orderBy('id')
            ->first();

        if ($successor === null) {
            return false;
        }

        $leader->rank = AllianceMember::RANK_R4;
        $leader->save();

        $successor->rank = AllianceMember::RANK_R5;
        $successor->save();

        $alliance->leader_city_id = $successor->city_id;
        $alliance->save();

        $successorCity = City::query()->find($successor->city_id);
        $this->logEvent($alliance, 'leader_transferred', $successorCity?->name ?? 'Member', ['reason' => 'inactive_7d']);

        return true;
    }

    /** Safety-net check across all alliances (called by game:finish-actions). */
    public function checkAllInactiveLeaders(?Carbon $now = null): int
    {
        $now ??= now();
        $days = (int) GameConfig::allianceConfig()['leader_inactive_days'];
        $cutoff = $now->copy()->subDays($days);

        $allianceIds = AllianceMember::query()
            ->where('rank', AllianceMember::RANK_R5)
            ->where('last_active_at', '<=', $cutoff)
            ->pluck('alliance_id');

        $transferred = 0;
        foreach (Alliance::query()->whereIn('id', $allianceIds)->get() as $alliance) {
            DB::transaction(function () use ($alliance, $now, &$transferred) {
                $locked = Alliance::query()->lockForUpdate()->find($alliance->id);
                if ($locked !== null && $this->checkInactiveLeader($locked, $now)) {
                    $transferred++;
                }
            });
        }

        return $transferred;
    }

    /**
     * Help an alliance mate's timed action: reduces finishes_at by max(1% of original duration, 60s),
     * capped at 10 helps per timer, and awards honor points to the helper.
     *
     * @return array{seconds_reduced: int, honor_gained: int}
     */
    public function helpAction(City $helper, TimedAction $action): array
    {
        $cfg = GameConfig::allianceConfig()['help'];

        return DB::transaction(function () use ($helper, $action, $cfg) {
            $helperMember = $this->requireMember($helper, lock: true);
            $action = TimedAction::query()->lockForUpdate()->findOrFail($action->id);

            if ($action->status !== TimedAction::STATUS_PENDING || ! $action->finishes_at->isFuture()) {
                throw new GameRuleViolation('action_not_pending', 'This timer has already finished.');
            }

            if ((int) $action->city_id === (int) $helper->id) {
                throw new GameRuleViolation('cannot_help_self', 'You cannot help your own timer.');
            }

            if (! in_array($action->type, $cfg['eligible_types'], true)) {
                throw new GameRuleViolation('action_not_helpable', 'This action type cannot be helped.');
            }

            $ownerMember = AllianceMember::query()
                ->where('alliance_id', $helperMember->alliance_id)
                ->where('city_id', $action->city_id)
                ->first();

            if ($ownerMember === null) {
                throw new GameRuleViolation('not_same_alliance', 'Player is not in your alliance.');
            }

            $alreadyHelped = AllianceHelp::query()
                ->where('timed_action_id', $action->id)
                ->where('helper_city_id', $helper->id)
                ->exists();

            if ($alreadyHelped) {
                throw new GameRuleViolation('already_helped', 'You already helped this timer.');
            }

            $helpCount = AllianceHelp::query()
                ->where('timed_action_id', $action->id)
                ->count();

            if ($helpCount >= (int) $cfg['max_per_action']) {
                throw new GameRuleViolation('help_limit_reached', 'This timer has reached the maximum number of helps.');
            }

            $originalSeconds = max(1, (int) $action->started_at->diffInSeconds($action->finishes_at));
            $percentSeconds = (int) round($originalSeconds * (float) $cfg['percent']);
            $reduction = max((int) $cfg['min_seconds'], $percentSeconds);

            $now = now();
            $newFinish = $action->finishes_at->copy()->subSeconds($reduction);
            if ($newFinish->lt($now)) {
                $newFinish = $now->copy();
            }

            $action->finishes_at = $newFinish;
            $action->save();

            AllianceHelp::create([
                'alliance_id' => $helperMember->alliance_id,
                'timed_action_id' => $action->id,
                'helper_city_id' => $helper->id,
                'seconds_reduced' => $reduction,
            ]);

            $dailyCap = (int) ($cfg['daily_honor_cap'] ?? 500);
            $today = now($helper->kingdom->timezone)->format('Y-m-d');
            if ($helperMember->help_honor_day !== $today) {
                $helperMember->help_honor_day = $today;
                $helperMember->help_honor_today = 0;
            }
            $remainingCap = max(0, $dailyCap - (int) $helperMember->help_honor_today);
            $honorGain = min((int) $cfg['honor_reward'], $remainingCap);

            $helperMember->honor_points += $honorGain;
            $helperMember->help_honor_today += $honorGain;
            $helperMember->last_active_at = $now;
            $helperMember->save();

            $alliance = Alliance::query()->find($helperMember->alliance_id);
            if ($alliance !== null) {
                $ownerCity = City::query()->find($action->city_id);
                $this->logEvent($alliance, 'helped', $helper->name, [
                    'target' => $ownerCity?->name ?? '',
                    'seconds' => $reduction,
                ]);
            }

            app(EventService::class)->recordProgress($helper, 'alliance_action', 1, 50);

            return ['seconds_reduced' => $reduction, 'honor_gained' => $honorGain];
        });
    }

    /**
     * Help all eligible alliance mates' pending timers in one click.
     *
     * @return array{helped_count: int, honor_gained: int}
     */
    public function helpAll(City $helper): array
    {
        $member = $this->requireMember($helper);
        $cfg = GameConfig::allianceConfig()['help'];
        $maxHelps = (int) $cfg['max_per_action'];

        $mateCityIds = AllianceMember::query()
            ->where('alliance_id', $member->alliance_id)
            ->where('city_id', '!=', $helper->id)
            ->pluck('city_id');

        $alreadyHelpedIds = AllianceHelp::query()
            ->where('helper_city_id', $helper->id)
            ->pluck('timed_action_id')
            ->all();

        $actions = TimedAction::query()
            ->whereIn('city_id', $mateCityIds)
            ->whereIn('type', $cfg['eligible_types'])
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '>', now())
            ->whereNotIn('id', $alreadyHelpedIds)
            ->get();

        $helpedCount = 0;
        $honorGained = 0;

        foreach ($actions as $action) {
            if (AllianceHelp::query()->where('timed_action_id', $action->id)->count() >= $maxHelps) {
                continue;
            }
            try {
                $res = $this->helpAction($helper, $action);
                $helpedCount++;
                $honorGained += $res['honor_gained'];
            } catch (GameRuleViolation) {
                // Skip if race condition finished or maxed out this timer.
            }
        }

        return ['helped_count' => $helpedCount, 'honor_gained' => $honorGained];
    }

    /**
     * Donate a resource to an alliance tech; awards XP to the tech and honor points to the player.
     *
     * @return array{tech_key: string, level: int, xp: int, honor_gained: int, leveled_up: bool}
     */
    public function donate(City $city, string $techKey, string $resource): array
    {
        $cfg = GameConfig::allianceConfig();
        if (! isset($cfg['techs'][$techKey])) {
            throw new GameRuleViolation('unknown_alliance_tech', "Unknown alliance tech [{$techKey}].");
        }
        if (! isset($cfg['donations'][$resource])) {
            throw new GameRuleViolation('invalid_donation_resource', "Cannot donate [{$resource}].");
        }

        $donDef = $cfg['donations'][$resource];
        $techDef = $cfg['techs'][$techKey];
        $dailyCap = (int) $cfg['daily_donations_cap'];

        return DB::transaction(function () use ($city, $techKey, $resource, $donDef, $techDef, $dailyCap) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $member = $this->requireMember($city, lock: true);
            $alliance = Alliance::query()->lockForUpdate()->findOrFail($member->alliance_id);

            $today = now($city->kingdom->timezone)->format('Y-m-d');
            if ($member->donations_day !== $today) {
                $member->donations_day = $today;
                $member->donations_today = 0;
            }

            if ($member->donations_today >= $dailyCap) {
                throw new GameRuleViolation('daily_donation_limit', 'Daily donation limit reached.');
            }

            $tech = AllianceTech::query()->lockForUpdate()->firstOrCreate(
                ['alliance_id' => $alliance->id, 'tech_key' => $techKey],
                ['level' => 0, 'xp' => 0],
            );

            $maxLevel = (int) $techDef['max_level'];
            if ($tech->level >= $maxLevel) {
                throw new GameRuleViolation('tech_max_level', 'This alliance tech is already at max level.');
            }

            $amount = (int) $donDef['amount'];
            $live = $this->resources->current($city);
            if (($live[$resource]['amount'] ?? 0.0) < $amount) {
                throw new GameRuleViolation('not_enough_resources', "Not enough {$resource}.");
            }

            $this->resources->change($city, $resource, -$amount, "alliance_donate:{$techKey}");

            $tech->xp += (int) $donDef['xp'];
            $leveledUp = false;
            while ($tech->level < $maxLevel) {
                $needed = $this->techXpNeeded($tech->level);
                if ($tech->xp < $needed) {
                    break;
                }
                $tech->xp -= $needed;
                $tech->level += 1;
                $leveledUp = true;
            }
            if ($tech->level >= $maxLevel) {
                $tech->xp = 0;
            }
            $tech->save();

            $honorGain = (int) $donDef['honor'];
            $member->honor_points += $honorGain;
            $member->total_donated += $amount;
            $member->donations_today += 1;
            $member->last_active_at = now();
            $member->save();

            // Night 3 / stage 7: the same amount, kept by week, so the ranking can show "this week".
            $weekStart = now($city->kingdom->timezone)->startOfWeek()->toDateString();
            $week = DB::table('alliance_donation_weeks')
                ->where('alliance_id', $alliance->id)
                ->where('city_id', $city->id)
                ->where('week_start', $weekStart)
                ->lockForUpdate()
                ->first();

            if ($week === null) {
                DB::table('alliance_donation_weeks')->insert([
                    'alliance_id' => $alliance->id,
                    'city_id' => $city->id,
                    'week_start' => $weekStart,
                    'amount' => $amount,
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            } else {
                DB::table('alliance_donation_weeks')
                    ->where('id', $week->id)
                    ->update(['amount' => (int) $week->amount + $amount, 'updated_at' => now()]);
            }

            $this->logEvent($alliance, 'donated', $city->name, [
                'tech_key' => $techKey,
                'resource' => $resource,
                'amount' => $amount,
            ]);

            if ($leveledUp) {
                $this->logEvent($alliance, 'tech_leveled', $city->name, [
                    'tech_key' => $techKey,
                    'level' => $tech->level,
                ]);
                // Recalculate resource rates for alliance members (e.g. united_granaries).
                $memberCityIds = AllianceMember::query()
                    ->where('alliance_id', $alliance->id)
                    ->pluck('city_id');
                foreach (City::query()->whereIn('id', $memberCityIds)->get() as $mCity) {
                    $this->resources->recalculate($mCity);
                }
            }

            app(EventService::class)->recordProgress($city, 'alliance_action', 1, 50);

            return [
                'tech_key' => $techKey,
                'level' => (int) $tech->level,
                'xp' => (int) $tech->xp,
                'honor_gained' => $honorGain,
                'leveled_up' => $leveledUp,
            ];
        });
    }

    /** Buy an item from the Alliance Shop using honor points only (never gold). */
    public function buyShopItem(City $city, string $itemKey): array
    {
        $shop = GameConfig::allianceConfig()['shop'];
        if (! isset($shop[$itemKey])) {
            throw new GameRuleViolation('unknown_shop_item', "Unknown alliance shop item [{$itemKey}].");
        }

        $def = $shop[$itemKey];
        $costHonor = (int) $def['honor'];

        return DB::transaction(function () use ($city, $itemKey, $def, $costHonor) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $member = $this->requireMember($city, lock: true);

            if ($member->honor_points < $costHonor) {
                throw new GameRuleViolation('not_enough_honor', 'Not enough alliance honor points.');
            }

            if (isset($def['weekly_cap'])) {
                $week = now($city->kingdom->timezone)->format('o-W');
                $weeklyMap = is_array($member->weekly_shop_buys) ? $member->weekly_shop_buys : [];
                if (($weeklyMap['week'] ?? null) !== $week) {
                    $weeklyMap = ['week' => $week, 'counts' => []];
                }
                $counts = is_array($weeklyMap['counts'] ?? null) ? $weeklyMap['counts'] : [];
                $used = $this->weeklyShopBought($member, $itemKey, $week);

                if ($used >= (int) $def['weekly_cap']) {
                    throw new GameRuleViolation('weekly_shop_limit', 'Weekly purchase limit reached for this item.');
                }

                $counts[$itemKey] = $used + 1;
                $weeklyMap['counts'] = $counts;
                $member->weekly_shop_buys = $weeklyMap;

                if ($itemKey === 'universal_shard') {
                    $member->weekly_shard_week = $week;
                    $member->weekly_shard_buys = $counts[$itemKey];
                }
            }

            $member->honor_points -= $costHonor;
            $member->last_active_at = now();
            $member->save();

            $reward = [];
            switch ($def['reward_type']) {
                case 'shield':
                    app(ShieldService::class)->raise($city, (int) $def['hours']);
                    $reward = ['shield_hours' => (int) $def['hours']];
                    break;

                case 'materials':
                    $families = GameConfig::materialFamilies();
                    $granted = [];
                    for ($i = 0; $i < (int) $def['count']; $i++) {
                        $mat = $families[random_int(0, count($families) - 1)];
                        $qual = random_int(1, 100) <= 25 ? 'green' : 'grey';
                        $this->emir->grantMaterial($city, $mat, $qual, 1);
                        $granted[] = ['material_key' => $mat, 'quality' => $qual, 'quantity' => 1];
                    }
                    $reward = ['materials' => $granted];
                    break;

                case 'gem':
                    $gemTypes = array_keys(GameConfig::gemsConfig()['types']);
                    $gemKey = $gemTypes[random_int(0, count($gemTypes) - 1)];
                    $this->gems->grantGem($city, $gemKey, (int) $def['grade'], 1);
                    $reward = ['gem_key' => $gemKey, 'grade' => (int) $def['grade']];
                    break;

                case 'universal_shard':
                    $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                        ['city_id' => $city->id],
                        ['advanced_pity' => 0, 'universal_shards' => 0, 'summon_seals' => 0],
                    );
                    $state->universal_shards += (int) $def['count'];
                    $state->save();
                    $reward = ['universal_shards' => (int) $def['count']];
                    break;

                case 'summon_seal':
                    $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                        ['city_id' => $city->id],
                        ['advanced_pity' => 0, 'universal_shards' => 0, 'summon_seals' => 0],
                    );
                    $state->summon_seals += (int) $def['count'];
                    $state->save();
                    $reward = ['summon_seals' => (int) $def['count']];
                    break;

                case 'resource':
                    $this->resources->change($city, (string) $def['resource'], (int) $def['amount'], "alliance_shop:{$itemKey}");
                    $reward = [(string) $def['resource'] => (int) $def['amount']];
                    break;
            }

            return ['item_key' => $itemKey, 'honor_spent' => $costHonor, 'reward' => $reward];
        });
    }

    /**
     * Raw (uncapped) alliance tech bonuses for BonusResolver::allianceBonuses().
     *
     * @return array<string, float>
     */
    public function techBonusesFor(City $city): array
    {
        $member = $city->relationLoaded('allianceMember')
            ? $city->allianceMember
            : $city->allianceMember()->first();

        if ($member === null) {
            return [];
        }

        $techDefs = GameConfig::allianceConfig()['techs'];
        $rows = AllianceTech::query()
            ->where('alliance_id', $member->alliance_id)
            ->where('level', '>', 0)
            ->get();

        $totals = [];
        foreach ($rows as $row) {
            $effects = $techDefs[$row->tech_key]['effects'] ?? [];
            foreach ($effects as $stat => $perLevel) {
                $totals[$stat] = ($totals[$stat] ?? 0.0) + ($row->level * (float) $perLevel);
            }
        }

        return $totals;
    }

    public function techXpNeeded(int $currentLevel): int
    {
        $cfg = GameConfig::allianceConfig();

        return (int) round((int) $cfg['tech_xp_base'] * ((float) $cfg['tech_xp_growth'] ** max(0, $currentLevel)));
    }

    /**
     * Timers this player can still help with, join requests waiting for an answer (R4 and R5),
     * and active incoming attacks (solo or enemy rallies) targeting any member of this alliance.
     *
     * @return array{alliance_helps: int, alliance_requests: int, alliance_incoming_attacks: int}
     */
    public function waitingCounts(City $city): array
    {
        $member = $city->allianceMember;
        if ($member === null) {
            return [
                'alliance_helps' => 0,
                'alliance_requests' => 0,
                'alliance_incoming_attacks' => 0,
            ];
        }

        $now = now();
        $cfg = GameConfig::allianceConfig()['help'];
        $open = TimedAction::query()
            ->whereIn('city_id', AllianceMember::query()
                ->select('city_id')
                ->where('alliance_id', $member->alliance_id)
                ->where('city_id', '!=', $city->id))
            ->whereIn('type', $cfg['eligible_types'])
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '>', $now)
            ->whereNotIn('id', AllianceHelp::query()
                ->select('timed_action_id')
                ->where('helper_city_id', $city->id))
            ->pluck('id');
        $full = $open->isEmpty() ? 0 : AllianceHelp::query()
            ->whereIn('timed_action_id', $open)
            ->groupBy('timed_action_id')
            ->havingRaw('COUNT(*) >= ?', [(int) $cfg['max_per_action']])
            ->pluck('timed_action_id')
            ->count();

        return [
            'alliance_helps' => $open->count() - $full,
            'alliance_requests' => $member->rank >= AllianceMember::RANK_R4
                ? $this->openRequests($city, (int) $member->alliance_id)->count()
                : 0,
            'alliance_incoming_attacks' => $this->incomingAttackCount((int) $member->alliance_id, $now),
        ];
    }

    /**
     * Count active incoming solo marches and enemy rallies targeting any city in $allianceId.
     */
    public function incomingAttackCount(int $allianceId, ?Carbon $now = null): int
    {
        $now ??= now();
        $memberCityIds = AllianceMember::query()
            ->where('alliance_id', $allianceId)
            ->pluck('city_id')
            ->map(fn ($id) => (int) $id)
            ->all();

        if ($memberCityIds === []) {
            return 0;
        }

        $soloCount = March::query()
            ->whereIn('target_city_id', $memberCityIds)
            ->where('purpose', 'attack_city')
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '>', $now)
            ->count();

        $rallyCount = Rally::query()
            ->whereIn('target_city_id', $memberCityIds)
            ->where(fn ($q) => $q->whereNull('alliance_id')->orWhere('alliance_id', '!=', $allianceId))
            ->whereIn('status', Rally::ACTIVE_STATUSES)
            ->where(function ($q) use ($now) {
                $q->where(function ($g) use ($now) {
                    $g->where('status', Rally::STATUS_GATHERING)
                        ->where('launches_at', '>', $now);
                })->orWhere(function ($m) use ($now) {
                    $m->where('status', Rally::STATUS_MARCHING)
                        ->where(function ($a) use ($now) {
                            $a->whereNull('arrives_at')
                                ->orWhere('arrives_at', '>', $now);
                        });
                });
            })
            ->count();

        return $soloCount + $rallyCount;
    }

    /**
     * Pending join requests, without the players this one has blocked.
     *
     * @return Builder<AllianceJoinRequest>
     */
    private function openRequests(City $city, int $allianceId): Builder
    {
        return AllianceJoinRequest::query()
            ->where('alliance_id', $allianceId)
            ->where('status', AllianceJoinRequest::STATUS_PENDING)
            ->whereDoesntHave('city', fn (Builder $q) => $q->whereIn('user_id', PlayerBlock::query()
                ->select('blocked_user_id')
                ->where('user_id', $city->user_id)));
    }

    /**
     * Full payload for the Alliance screen (members, pending requests, helpable timers, techs, shop, events).
     *
     * @return array<string, mixed>|null
     */
    public function presentAlliance(City $city): ?array
    {
        $member = AllianceMember::query()->where('city_id', $city->id)->first();
        if ($member === null) {
            return null;
        }

        $alliance = Alliance::query()->find($member->alliance_id);
        if ($alliance === null) {
            return null;
        }

        $this->checkInactiveLeader($alliance);
        $this->touchActive($member);
        $member->refresh();
        $alliance->refresh();

        $cfg = GameConfig::allianceConfig();
        $helpCfg = $cfg['help'];
        $maxHelps = (int) $helpCfg['max_per_action'];

        $members = AllianceMember::query()
            ->where('alliance_id', $alliance->id)
            ->with('city')
            ->orderByDesc('rank')
            ->orderByDesc('honor_points')
            ->get();

        $requests = [];
        if ($member->rank >= AllianceMember::RANK_R4) {
            $requests = $this->openRequests($city, (int) $alliance->id)
                ->with('city')
                ->orderBy('created_at')
                ->get()
                ->map(fn (AllianceJoinRequest $r) => [
                    'id' => $r->id,
                    'city_id' => $r->city_id,
                    'city_name' => $r->city?->name ?? '',
                    'power' => (int) ($r->city?->power ?? 0),
                    'palace_level' => (int) ($r->city?->palace_level ?? 1),
                ])
                ->values()
                ->all();
        }

        // Eligible pending actions of alliance mates that this player hasn't helped yet.
        $mateCityIds = $members->where('city_id', '!=', $city->id)->pluck('city_id');
        $alreadyHelpedIds = AllianceHelp::query()
            ->where('helper_city_id', $city->id)
            ->pluck('timed_action_id')
            ->all();

        $helpActions = TimedAction::query()
            ->whereIn('city_id', $mateCityIds)
            ->whereIn('type', $helpCfg['eligible_types'])
            ->where('status', TimedAction::STATUS_PENDING)
            ->where('finishes_at', '>', now())
            ->with('city')
            ->orderBy('finishes_at')
            ->get()
            ->map(function (TimedAction $a) use ($alreadyHelpedIds, $maxHelps) {
                $count = AllianceHelp::query()->where('timed_action_id', $a->id)->count();

                return [
                    'id' => $a->id,
                    'city_name' => $a->city?->name ?? '',
                    'type' => $a->type,
                    'label_key' => $a->payload['building_type']
                        ?? $a->payload['tech_key']
                        ?? $a->payload['troop_type']
                        ?? $a->payload['set_key']
                        ?? $a->type,
                    'helps' => $count,
                    'max_helps' => $maxHelps,
                    'can_help' => $count < $maxHelps && ! in_array($a->id, $alreadyHelpedIds, true),
                    'finishes_at' => $a->finishes_at->toIso8601String(),
                ];
            })
            ->values()
            ->all();

        $techRows = AllianceTech::query()->where('alliance_id', $alliance->id)->get()->keyBy('tech_key');
        $techs = [];
        foreach ($cfg['techs'] as $key => $def) {
            $row = $techRows->get($key);
            $lvl = (int) ($row?->level ?? 0);
            $maxLvl = (int) $def['max_level'];
            $techs[] = [
                'key' => $key,
                'level' => $lvl,
                'max_level' => $maxLvl,
                'xp' => (int) ($row?->xp ?? 0),
                'xp_next' => $lvl >= $maxLvl ? 0 : $this->techXpNeeded($lvl),
                'effects' => (object) $def['effects'],
            ];
        }

        $today = now($city->kingdom->timezone)->format('Y-m-d');
        $donationsToday = $member->donations_day === $today ? (int) $member->donations_today : 0;

        $week = now($city->kingdom->timezone)->format('o-W');

        $shop = collect($cfg['shop'])->map(fn (array $item, string $key) => [
            'key' => $key,
            'honor' => (int) $item['honor'],
            'reward_type' => $item['reward_type'],
            'weekly_cap' => isset($item['weekly_cap']) ? (int) $item['weekly_cap'] : null,
            'weekly_bought' => isset($item['weekly_cap']) ? $this->weeklyShopBought($member, $key, $week) : null,
        ])->values()->all();

        $events = AllianceEvent::query()
            ->where('alliance_id', $alliance->id)
            ->orderByDesc('id')
            ->limit(25)
            ->get()
            ->map(fn (AllianceEvent $e) => [
                'id' => $e->id,
                'type' => $e->type,
                'actor_name' => $e->actor_name,
                'data' => (object) ($e->data ?? []),
                'created_at' => $e->created_at->toIso8601String(),
            ])
            ->values()
            ->all();

        return [
            'id' => $alliance->id,
            'name' => $alliance->name,
            'tag' => $alliance->tag,
            'emblem' => $alliance->emblem,
            'join_mode' => $alliance->join_mode,
            'description' => $alliance->description,
            // The settings sheet starts from these, so saving something else never clears them.
            'min_palace_level' => $alliance->min_palace_level === null ? null : (int) $alliance->min_palace_level,
            'min_power' => $alliance->min_power === null ? null : (int) $alliance->min_power,
            'power' => (int) $alliance->power,
            'max_members' => (int) $cfg['max_members'],
            'rejoin_cooldown_hours' => (int) ($cfg['rejoin_cooldown_hours'] ?? 24),
            'my_rank' => (int) $member->rank,
            'my_honor' => (int) $member->honor_points,
            'donations_today' => $donationsToday,
            'daily_donations_cap' => (int) $cfg['daily_donations_cap'],
            'donations' => $cfg['donations'],
            'members' => $members->map(fn (AllianceMember $m) => [
                'id' => $m->id,
                'city_id' => $m->city_id,
                'city_name' => $m->city?->name ?? '',
                'power' => (int) ($m->city?->power ?? 0),
                'palace_level' => (int) ($m->city?->palace_level ?? 1),
                'rank' => (int) $m->rank,
                'honor_points' => (int) $m->honor_points,
                'total_donated' => (int) $m->total_donated,
                'is_me' => (int) $m->city_id === (int) $city->id,
                'last_active_at' => $m->last_active_at?->toIso8601String(),
            ])->values()->all(),
            'requests' => $requests,
            'helps' => $helpActions,
            'techs' => $techs,
            'shop' => $shop,
            'events' => $events,
            'incoming_attacks_count' => $this->incomingAttackCount((int) $alliance->id),
        ];
    }

    /**
     * Read-only public profile card for any alliance in the viewer's kingdom (Batch 20a).
     *
     * @return array<string, mixed>
     */
    public function presentPublicAlliance(City $viewer, Alliance $alliance): array
    {
        if ((int) $alliance->kingdom_id !== (int) $viewer->kingdom_id) {
            throw new GameRuleViolation('different_kingdom', 'Alliance is in another kingdom.');
        }

        $cfg = GameConfig::allianceConfig();
        $maxMembers = (int) $cfg['max_members'];

        $members = AllianceMember::query()
            ->where('alliance_id', $alliance->id)
            ->with('city')
            ->orderByDesc('rank')
            ->orderBy('id')
            ->get()
            ->sortByDesc(fn (AllianceMember $m) => [$m->rank, (int) ($m->city?->power ?? 0)])
            ->values();

        $totalPower = (int) $members->sum(fn (AllianceMember $m) => (int) ($m->city?->power ?? 0));
        $leader = $members->firstWhere('rank', AllianceMember::RANK_R5) ?? $members->first();

        $viewerMember = AllianceMember::query()->where('city_id', $viewer->id)->first();
        $isMine = $viewerMember !== null && (int) $viewerMember->alliance_id === (int) $alliance->id;
        $requested = AllianceJoinRequest::query()
            ->where('alliance_id', $alliance->id)
            ->where('city_id', $viewer->id)
            ->where('status', AllianceJoinRequest::STATUS_PENDING)
            ->exists();

        return [
            'id' => $alliance->id,
            'name' => $alliance->name,
            'tag' => $alliance->tag,
            'emblem' => $alliance->emblem,
            'join_mode' => $alliance->join_mode,
            'description' => $alliance->description,
            'power' => $totalPower,
            'members_count' => $members->count(),
            'max_members' => $maxMembers,
            'leader_city_id' => $leader?->city_id,
            'leader_name' => $leader?->city?->name ?? '',
            'is_mine' => $isMine,
            'viewer_in_alliance' => $viewerMember !== null,
            'requested' => $requested,
            'can_join' => $viewerMember === null && ! $requested && $members->count() < $maxMembers,
            'members' => $members->map(fn (AllianceMember $m) => [
                'city_id' => (int) $m->city_id,
                'city_name' => $m->city?->name ?? '',
                'power' => (int) ($m->city?->power ?? 0),
                'palace_level' => (int) ($m->city?->palace_level ?? 1),
                'rank' => (int) $m->rank,
            ])->values()->all(),
        ];
    }

    private function requireMember(City $city, bool $lock = false): AllianceMember
    {
        $query = AllianceMember::query()->where('city_id', $city->id);
        if ($lock) {
            $query->lockForUpdate();
        }
        $member = $query->first();
        if ($member === null) {
            throw new GameRuleViolation('not_in_alliance', 'You are not in an alliance.');
        }

        return $member;
    }

    private function touchActive(AllianceMember $member): void
    {
        $member->last_active_at = now();
        $member->save();
    }

    /** Stored alliance power = the sum of its members' stored power. */
    public function syncAlliancePower(Alliance $alliance): void
    {
        $cityIds = AllianceMember::query()->where('alliance_id', $alliance->id)->pluck('city_id');
        $alliance->power = (int) City::query()->whereIn('id', $cityIds)->sum('power');
        $alliance->save();
    }

    /** @param array<string, mixed> $data */
    private function logEvent(Alliance $alliance, string $type, string $actorName, array $data = []): void
    {
        AllianceEvent::create([
            'alliance_id' => $alliance->id,
            'type' => $type,
            'actor_name' => $actorName,
            'data' => $data,
        ]);
    }

    /** How many of one capped shop item the member bought this kingdom week. */
    private function weeklyShopBought(AllianceMember $member, string $itemKey, string $week): int
    {
        $map = is_array($member->weekly_shop_buys) ? $member->weekly_shop_buys : [];
        $bought = ($map['week'] ?? null) === $week ? (int) ($map['counts'][$itemKey] ?? 0) : 0;

        // The older weekly_shard_buys column still counts universal shards.
        if ($itemKey === 'universal_shard' && $member->weekly_shard_week === $week) {
            $bought = max($bought, (int) $member->weekly_shard_buys);
        }

        return $bought;
    }
}
