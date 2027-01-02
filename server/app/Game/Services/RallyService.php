<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Domain\BattleSummary;
use App\Game\Domain\CityAssaultLosses;
use App\Game\Domain\DefenseLineSelector;
use App\Game\Domain\ReinforcementSplitter;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\AllianceMember;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\Mail;
use App\Models\MapTile;
use App\Models\March;
use App\Models\PlayerHero;
use App\Models\Rally;
use App\Models\RallyDailyReward;
use App\Models\RallyParticipant;
use App\Models\Troop;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Database\QueryException;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Alliance Rallies & Big Raider Camps (Batch 20b).
 *
 * Strict lock ordering across all mutations:
 *   Rally -> Marches (ordered by id ASC) -> Cities (ordered by id ASC).
 */
class RallyService
{
    private ?int $battleSeed = null;

    public function __construct(
        private readonly MarchService $marches,
        private readonly BonusResolver $bonuses,
        private readonly ResourceService $resources,
        private readonly TroopService $troops,
        private readonly EmirService $emir,
        private readonly ShieldService $shields,
        private readonly AllianceChatService $chat,
    ) {}

    /** Optional deterministic seed hook for tests (never alters BattleSimulator). */
    public function setBattleSeed(?int $seed): void
    {
        $this->battleSeed = $seed;
    }

    /**
     * Open a new alliance rally against a player city or a Big Raider Camp.
     *
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     */
    public function open(
        City $leader,
        string $targetType,
        int $toX,
        int $toY,
        int $durationMinutes,
        array $troops,
        string $formation = 'balanced',
        ?int $heroId = null,
    ): Rally {
        $rallyCfg = GameConfig::rallyConfig();
        if (! in_array($targetType, [Rally::TARGET_CITY, Rally::TARGET_BIG_RAIDER_CAMP], true)) {
            throw new GameRuleViolation('invalid_target_type', "Unknown rally target type [{$targetType}].");
        }
        if (! in_array($durationMinutes, $rallyCfg['durations_minutes'], true)) {
            throw new GameRuleViolation('invalid_rally_duration', 'Rally duration must be 5, 10, or 15 minutes.');
        }

        $battleCfg = GameConfig::battleConfig();
        if (! isset($battleCfg['formations'][$formation])) {
            throw new GameRuleViolation('unknown_formation', "Unknown formation [{$formation}].");
        }

        $this->marches->finishDue($leader);

        $normalized = $this->marches->normalizeTroops($troops);
        if ($normalized === []) {
            throw new GameRuleViolation('empty_army', 'Select at least one troop.');
        }

        $rally = DB::transaction(function () use ($leader, $targetType, $toX, $toY, $durationMinutes, $normalized, $formation, $heroId, $rallyCfg) {
            $leader = City::query()->lockForUpdate()->findOrFail($leader->id);

            $member = AllianceMember::query()->where('city_id', $leader->id)->first();
            if ($member === null) {
                throw new GameRuleViolation('not_in_alliance', 'You must be in an alliance to open a rally.');
            }

            $activeMarches = March::query()
                ->where('city_id', $leader->id)
                ->whereIn('status', March::ACTIVE_STATUSES)
                ->count();
            if ($activeMarches >= $this->marches->maxMarches($leader)) {
                throw new GameRuleViolation('march_slots_full', 'All march slots are currently busy.');
            }

            $leaderCap = $this->marches->marchCap($leader);
            $sendingCount = $this->marches->totalTroopCount($normalized);
            if ($sendingCount > $leaderCap) {
                throw new GameRuleViolation('march_cap_exceeded', "Cannot send more than {$leaderCap} troops in a single march.");
            }

            $tile = MapTile::query()
                ->where('kingdom_id', $leader->kingdom_id)
                ->where('x', $toX)
                ->where('y', $toY)
                ->first();
            if ($tile === null) {
                throw new GameRuleViolation('invalid_target', 'Nothing found at those coordinates.');
            }

            $targetCityId = null;
            $targetLabel = '';
            $targetLevel = null;
            $energySpent = 0;

            if ($targetType === Rally::TARGET_CITY) {
                if ($tile->type !== MapTile::TYPE_CITY || $tile->owner_city_id === null) {
                    throw new GameRuleViolation('invalid_target', 'Target is not a player city.');
                }
                if ((int) $tile->owner_city_id === (int) $leader->id) {
                    throw new GameRuleViolation('cannot_attack_self', 'Cannot rally your own city.');
                }
                $defenderCity = City::query()->findOrFail($tile->owner_city_id);
                if ($this->marches->sameAlliance($leader->id, $defenderCity->id)) {
                    throw new GameRuleViolation('cannot_attack_ally', 'Cannot rally a member of your own alliance.');
                }
                $this->marches->assertPalaceGapAllowed($leader, $defenderCity);
                if ($defenderCity->hasShield()) {
                    throw new GameRuleViolation('target_shielded', 'Target city is shielded.');
                }
                $targetCityId = $defenderCity->id;
                $targetLabel = $defenderCity->name;
            } else {
                if ($tile->type !== MapTile::TYPE_BIG_RAIDER_CAMP) {
                    throw new GameRuleViolation('invalid_target', 'Target is not a Big Raider Camp.');
                }
                $campCfg = $rallyCfg['big_raider_camp'];
                $lvl = (int) $tile->level;
                if ($lvl < (int) $campCfg['min_level'] || $lvl > (int) $campCfg['max_level']) {
                    throw new GameRuleViolation('invalid_target', 'Invalid Big Raider Camp level.');
                }
                $targetLevel = $lvl;
                $targetLabel = 'big_raider_camp';
                $energySpent = (int) $campCfg['energy_cost'];
            }

            // Validate leader's hero (leader-only).
            $validHeroId = null;
            $heroKey = null;
            if ($heroId !== null) {
                $hero = PlayerHero::query()
                    ->where('city_id', $leader->id)
                    ->where('id', $heroId)
                    ->where('recruited', true)
                    ->first();
                if ($hero === null) {
                    throw new GameRuleViolation('hero_not_recruited', 'Selected hero is not recruited.');
                }
                $heroBusy = March::query()
                    ->where('city_id', $leader->id)
                    ->where('hero_id', $hero->id)
                    ->whereIn('status', March::ACTIVE_STATUSES)
                    ->exists();
                if ($heroBusy) {
                    throw new GameRuleViolation('hero_busy', 'This hero is already leading another march.');
                }
                $validHeroId = $hero->id;
                $heroKey = $hero->hero_key;
            }

            // Deduct energy for Big Raider Camp BEFORE withdrawing troops.
            if ($energySpent > 0) {
                $this->emir->spendEnergy($leader, $energySpent);
            }

            // PvP rally breaks leader's shield (shield is NOT restored on cancel).
            if ($targetType === Rally::TARGET_CITY) {
                $this->shields->breakFor($leader, March::PURPOSE_RALLY);
            }

            // Deduct leader's troops.
            $this->deductTroopsFromCity($leader, $normalized);

            $now = now();
            $launchesAt = $now->copy()->addMinutes($durationMinutes);
            $maxTroops = $leaderCap * (int) ($rallyCfg['capacity_multiplier'] ?? 10);

            $rally = Rally::query()->create([
                'kingdom_id' => $leader->kingdom_id,
                'alliance_id' => $member->alliance_id,
                'leader_city_id' => $leader->id,
                'target_type' => $targetType,
                'target_tile_id' => $tile->id,
                'target_city_id' => $targetCityId,
                'target_x' => $toX,
                'target_y' => $toY,
                'target_label' => $targetLabel,
                'target_level' => $targetLevel,
                'formation' => $formation,
                'hero_id' => $validHeroId,
                'hero_key' => $heroKey,
                'leader_name' => $leader->name,
                'leader_x' => $leader->x,
                'leader_y' => $leader->y,
                'duration_minutes' => $durationMinutes,
                'max_troops' => $maxTroops,
                'status' => Rally::STATUS_GATHERING,
                'launches_at' => $launchesAt,
            ]);

            $march = March::query()->create([
                'city_id' => $leader->id,
                'hero_id' => $validHeroId,
                'target_tile_id' => $tile->id,
                'target_city_id' => $targetCityId,
                'rally_id' => $rally->id,
                'purpose' => March::PURPOSE_RALLY,
                'formation' => $formation,
                'from_x' => $leader->x,
                'from_y' => $leader->y,
                'to_x' => $leader->x,
                'to_y' => $leader->y,
                'troops' => $normalized,
                'loot' => null,
                'departs_at' => $now,
                'arrives_at' => $launchesAt,
                'returns_at' => null,
                'status' => March::STATUS_RALLY_WAITING,
            ]);

            RallyParticipant::query()->create([
                'rally_id' => $rally->id,
                'city_id' => $leader->id,
                'march_id' => $march->id,
                'is_leader' => true,
                'status' => RallyParticipant::STATUS_ARRIVED,
                'troops' => $normalized,
                'troops_count' => $sendingCount,
                'energy_spent' => $energySpent,
                'energy_refunded_at' => null,
                'joined_at' => $now,
                'arrives_at_leader' => $now,
            ]);

            // Leader pays wheat upkeep & keeps troop power while waiting.
            $this->emir->syncCityPower($leader);
            $this->resources->recalculate($leader);

            // Post structured rally announcement in alliance chat (Point 9).
            $this->chat->postRallyNotice(
                $leader,
                (int) $member->alliance_id,
                (int) $member->rank,
                $rally->id,
                $targetType,
                $targetType === Rally::TARGET_CITY ? $targetLabel : null,
                $targetLevel,
                $toX,
                $toY,
                $durationMinutes,
            );

            return $rally->load('participants');
        });

        return $rally;
    }

    /**
     * Pure read-only join preview so the app can show travel time and disable Join if too far.
     *
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     * @return array<string, mixed>
     */
    public function previewJoin(City $city, int $rallyId, array $troops): array
    {
        $rally = Rally::query()->with('participants')->findOrFail($rallyId);
        $member = AllianceMember::query()->where('city_id', $city->id)->first();
        if ($member === null || (int) $member->alliance_id !== (int) $rally->alliance_id) {
            throw new GameRuleViolation('not_same_alliance', 'You can only join rallies of your own alliance.');
        }

        $normalized = $this->marches->normalizeTroops($troops);
        $travelSeconds = $this->marches->travelSeconds($city->x, $city->y, $rally->leader_x, $rally->leader_y, $normalized);
        $now = now();
        $arrivesAt = $now->copy()->addSeconds($travelSeconds);
        $tooFar = $arrivesAt->gt($rally->launches_at);

        // Point 7: Check palace level gap for PvP rally preview.
        $palaceGapBlocked = false;
        if ($rally->target_type === Rally::TARGET_CITY && $rally->target_city_id !== null) {
            $targetCity = City::query()->find($rally->target_city_id);
            if ($targetCity !== null) {
                $maxGap = (int) (GameConfig::map()['march']['pvp_max_palace_gap'] ?? 5);
                $palaceGapBlocked = ((int) $city->palace_level - (int) $targetCity->palace_level) >= $maxGap;
            }
        }

        $blockReason = $palaceGapBlocked
            ? 'target_palace_too_low'
            : ($tooFar ? 'too_far_for_rally' : null);

        $activeParticipants = $rally->participants
            ->whereIn('status', RallyParticipant::ACTIVE_GATHERING_STATUSES);
        $currentTroops = (int) $activeParticipants->sum('troops_count');
        $rallyCfg = GameConfig::rallyConfig();

        return [
            'rally_id' => $rally->id,
            'travel_seconds' => $travelSeconds,
            'arrives_at' => $arrivesAt->toIso8601String(),
            'launches_at' => $rally->launches_at->toIso8601String(),
            'too_far' => $tooFar,
            'palace_gap_blocked' => $palaceGapBlocked,
            'block_reason' => $blockReason,
            'march_cap' => $this->marches->marchCap($city),
            'rally_max_troops' => (int) $rally->max_troops,
            'rally_current_troops' => $currentTroops,
            'rally_remaining_capacity' => max(0, (int) $rally->max_troops - $currentTroops),
            'participants_count' => $activeParticipants->count(),
            'max_participants' => (int) ($rallyCfg['max_participants'] ?? 10),
            'energy_cost' => $rally->target_type === Rally::TARGET_BIG_RAIDER_CAMP
                ? (int) ($rallyCfg['big_raider_camp']['energy_cost'] ?? 10)
                : 0,
        ];
    }

    /**
     * Join an open alliance rally (hero is leader-only; siege engines ARE allowed).
     *
     * Checks `too_far_for_rally` strictly BEFORE breaking shield, deducting energy, or withdrawing troops.
     *
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     */
    public function join(City $city, int $rallyId, array $troops): RallyParticipant
    {
        $this->marches->finishDue($city);
        $this->settleRallyIfDue($rallyId);

        $normalized = $this->marches->normalizeTroops($troops);
        if ($normalized === []) {
            throw new GameRuleViolation('empty_army', 'Select at least one troop.');
        }

        $rallyCfg = GameConfig::rallyConfig();

        try {
            return DB::transaction(function () use ($city, $rallyId, $normalized, $rallyCfg) {
                // Strict lock order: Rally -> Marches -> Cities.
                $rally = Rally::query()->lockForUpdate()->find($rallyId);
                if ($rally === null) {
                    throw (new ModelNotFoundException)->setModel(Rally::class, [$rallyId]);
                }

                $city = City::query()->lockForUpdate()->findOrFail($city->id);

                $now = now();
                if ($rally->status !== Rally::STATUS_GATHERING || ! $now->lt($rally->launches_at)) {
                    throw new GameRuleViolation('rally_not_gathering', 'This rally is no longer accepting participants.');
                }

                $member = AllianceMember::query()->where('city_id', $city->id)->first();
                if ($member === null || (int) $member->alliance_id !== (int) $rally->alliance_id) {
                    throw new GameRuleViolation('not_same_alliance', 'You can only join rallies of your own alliance.');
                }

                // One row per city and rally: a double-tap is refused, a kicked player stays out,
                // and a player who withdrew may come back (the row is reused below).
                $existing = RallyParticipant::query()
                    ->where('rally_id', $rally->id)
                    ->where('city_id', $city->id)
                    ->lockForUpdate()
                    ->first();
                if ($existing?->status === RallyParticipant::STATUS_KICKED) {
                    throw new GameRuleViolation('kicked_from_rally', 'The leader removed you from this rally.');
                }
                if ($existing !== null && $existing->status !== RallyParticipant::STATUS_WITHDRAWN) {
                    throw new GameRuleViolation('already_joined', 'You have already joined this rally.');
                }

                $activeParticipants = RallyParticipant::query()
                    ->where('rally_id', $rally->id)
                    ->whereIn('status', RallyParticipant::ACTIVE_GATHERING_STATUSES)
                    ->get();

                $maxParticipants = (int) ($rallyCfg['max_participants'] ?? 10);
                if ($activeParticipants->count() >= $maxParticipants) {
                    throw new GameRuleViolation('rally_full', 'This rally has reached the maximum number of participants.');
                }

                $sendingCount = $this->marches->totalTroopCount($normalized);
                $marchCap = $this->marches->marchCap($city);
                if ($sendingCount > $marchCap) {
                    throw new GameRuleViolation('march_cap_exceeded', "Cannot send more than {$marchCap} troops in a single march.");
                }

                $currentTroops = (int) $activeParticipants->sum('troops_count');
                if ($currentTroops + $sendingCount > (int) $rally->max_troops) {
                    throw new GameRuleViolation('rally_capacity_exceeded', 'This rally cannot hold that many troops.');
                }

                $activeMarches = March::query()
                    ->where('city_id', $city->id)
                    ->whereIn('status', March::ACTIVE_STATUSES)
                    ->count();
                if ($activeMarches >= $this->marches->maxMarches($city)) {
                    throw new GameRuleViolation('march_slots_full', 'All march slots are currently busy.');
                }

                // Point 7: Enforce palace level gap on every PvP rally participant BEFORE shield/energy/troops!
                if ($rally->target_type === Rally::TARGET_CITY && $rally->target_city_id !== null) {
                    $targetCity = City::query()->find($rally->target_city_id);
                    if ($targetCity !== null) {
                        $this->marches->assertPalaceGapAllowed($city, $targetCity);
                    }
                }

                // Rule 1: Reject with too_far_for_rally BEFORE breaking shield, deducting energy, or withdrawing troops!
                // Arrival at exact launch second (<=) is accepted; strictly after (>) is rejected.
                $travelSeconds = $this->marches->travelSeconds($city->x, $city->y, $rally->leader_x, $rally->leader_y, $normalized);
                $arrivesAtLeader = $now->copy()->addSeconds($travelSeconds);
                if ($arrivesAtLeader->gt($rally->launches_at)) {
                    throw new GameRuleViolation('too_far_for_rally', 'Your troops cannot reach the rally leader before launch.');
                }

                $energySpent = 0;
                if ($rally->target_type === Rally::TARGET_BIG_RAIDER_CAMP) {
                    $energySpent = (int) ($rallyCfg['big_raider_camp']['energy_cost'] ?? 10);
                    $this->emir->spendEnergy($city, $energySpent);
                }

                if ($rally->target_type === Rally::TARGET_CITY) {
                    $this->shields->breakFor($city, March::PURPOSE_RALLY);
                }

                $this->deductTroopsFromCity($city, $normalized);

                $march = March::query()->create([
                    'city_id' => $city->id,
                    'hero_id' => null,
                    'target_tile_id' => $rally->target_tile_id,
                    'target_city_id' => $rally->target_city_id,
                    'rally_id' => $rally->id,
                    'purpose' => March::PURPOSE_RALLY,
                    'formation' => $rally->formation,
                    'from_x' => $city->x,
                    'from_y' => $city->y,
                    'to_x' => $rally->leader_x,
                    'to_y' => $rally->leader_y,
                    'troops' => $normalized,
                    'loot' => null,
                    'departs_at' => $now,
                    'arrives_at' => $arrivesAtLeader,
                    'returns_at' => null,
                    'status' => March::STATUS_MARCHING,
                ]);

                $participant = $existing ?? new RallyParticipant;
                $participant->fill([
                    'rally_id' => $rally->id,
                    'city_id' => $city->id,
                    'march_id' => $march->id,
                    'is_leader' => false,
                    'status' => RallyParticipant::STATUS_MARCHING_TO_LEADER,
                    'troops' => $normalized,
                    'troops_count' => $sendingCount,
                    'energy_spent' => $energySpent,
                    'energy_refunded_at' => null,
                    'joined_at' => $now,
                    'arrives_at_leader' => $arrivesAtLeader,
                ])->save();

                return $participant;
            });
        } catch (QueryException $e) {
            if (str_contains(strtolower($e->getMessage()), 'unique') || str_contains(strtolower($e->getMessage()), 'duplicate')) {
                throw new GameRuleViolation('already_joined', 'You have already joined this rally.');
            }
            throw $e;
        }
    }

    /** Participant withdraws from a rally BEFORE launch (refunds energy once, returns army). */
    public function withdraw(City $city, int $rallyId): void
    {
        $this->settleRallyIfDue($rallyId);

        DB::transaction(function () use ($city, $rallyId) {
            $rally = Rally::query()->lockForUpdate()->find($rallyId);
            if ($rally === null) {
                throw (new ModelNotFoundException)->setModel(Rally::class, [$rallyId]);
            }

            $now = now();
            if ($rally->status !== Rally::STATUS_GATHERING || ! $now->lt($rally->launches_at)) {
                throw new GameRuleViolation('rally_already_launched', 'Cannot withdraw after the rally has launched.');
            }

            $participant = RallyParticipant::query()
                ->where('rally_id', $rally->id)
                ->where('city_id', $city->id)
                ->first();
            if ($participant === null || ! in_array($participant->status, RallyParticipant::ACTIVE_GATHERING_STATUSES, true)) {
                throw new GameRuleViolation('not_rally_participant', 'You are not an active participant in this rally.');
            }
            if ($participant->is_leader) {
                throw new GameRuleViolation('leader_must_cancel', 'The rally leader must cancel the rally instead of withdrawing.');
            }

            $march = $participant->march_id !== null
                ? March::query()->lockForUpdate()->find($participant->march_id)
                : null;
            $lockedCity = City::query()->lockForUpdate()->findOrFail($city->id);

            $this->refundEnergyOnce($participant, $lockedCity, $now);
            $this->returnParticipantMarch($participant, $march, $lockedCity, $now, RallyParticipant::STATUS_WITHDRAWN);
        });
    }

    /** Leader kicks a participant BEFORE launch (refunds energy once, returns army). */
    public function kick(City $leader, int $rallyId, int $participantId): void
    {
        $this->settleRallyIfDue($rallyId);

        DB::transaction(function () use ($leader, $rallyId, $participantId) {
            $rally = Rally::query()->lockForUpdate()->find($rallyId);
            if ($rally === null) {
                throw (new ModelNotFoundException)->setModel(Rally::class, [$rallyId]);
            }
            if ((int) $rally->leader_city_id !== (int) $leader->id) {
                throw new GameRuleViolation('not_rally_leader', 'Only the rally leader can kick participants.');
            }

            $now = now();
            if ($rally->status !== Rally::STATUS_GATHERING || ! $now->lt($rally->launches_at)) {
                throw new GameRuleViolation('rally_already_launched', 'Cannot kick participants after the rally has launched.');
            }

            $participant = RallyParticipant::query()
                ->where('rally_id', $rally->id)
                ->where('id', $participantId)
                ->first();
            if ($participant === null || ! in_array($participant->status, RallyParticipant::ACTIVE_GATHERING_STATUSES, true)) {
                throw (new ModelNotFoundException)->setModel(RallyParticipant::class, [$participantId]);
            }
            if ($participant->is_leader) {
                throw new GameRuleViolation('cannot_kick_leader', 'Cannot kick the rally leader.');
            }

            $march = $participant->march_id !== null
                ? March::query()->lockForUpdate()->find($participant->march_id)
                : null;
            $targetCity = $participant->city_id !== null
                ? City::query()->lockForUpdate()->find($participant->city_id)
                : null;

            if ($targetCity !== null) {
                $this->refundEnergyOnce($participant, $targetCity, $now);
                $this->returnParticipantMarch($participant, $march, $targetCity, $now, RallyParticipant::STATUS_KICKED);
            } else {
                $participant->status = RallyParticipant::STATUS_KICKED;
                $participant->save();
            }
        });
    }

    /** Leader cancels a rally BEFORE launch (refunds energy once for everyone, returns all armies). */
    public function cancel(City $leader, int $rallyId): void
    {
        $this->settleRallyIfDue($rallyId);

        $rally = Rally::query()->find($rallyId);
        if ($rally === null) {
            throw (new ModelNotFoundException)->setModel(Rally::class, [$rallyId]);
        }
        if ((int) $rally->leader_city_id !== (int) $leader->id) {
            throw new GameRuleViolation('not_rally_leader', 'Only the rally leader can cancel this rally.');
        }
        if ($rally->status !== Rally::STATUS_GATHERING || ! now()->lt($rally->launches_at)) {
            throw new GameRuleViolation('rally_already_launched', 'Cannot cancel after the rally has launched.');
        }

        $this->cancelRallyInternal($rally->id, 'leader_cancelled');
    }

    /**
     * Point 10: Query ONLY active rallies (gathering & marching) involving $city,
     * never loading historical completed/cancelled participation rows.
     *
     * @return list<int>
     */
    private function activeRallyIdsForCity(City $city): array
    {
        $activeParticipantStatuses = array_merge(
            RallyParticipant::ACTIVE_GATHERING_STATUSES,
            [RallyParticipant::STATUS_MARCHING_TO_TARGET],
        );

        return Rally::query()
            ->whereIn('status', Rally::ACTIVE_STATUSES)
            ->where(function ($q) use ($city, $activeParticipantStatuses) {
                $q->where('leader_city_id', $city->id)
                    ->orWhere('target_city_id', $city->id)
                    ->orWhereHas('participants', function ($pq) use ($city, $activeParticipantStatuses) {
                        $pq->where('city_id', $city->id)
                            ->whereIn('status', $activeParticipantStatuses);
                    });
            })
            ->orderBy('launches_at')
            ->orderBy('id')
            ->pluck('id')
            ->map(fn ($id) => (int) $id)
            ->all();
    }

    /** Launch due gathering rallies (and settle participant arrivals at leader) for $city. */
    public function launchDueRalliesForCity(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $ids = $this->activeRallyIdsForCity($city);

        return $this->launchGatheringRalliesByIds($ids, $now, isolateErrors: false);
    }

    /** Launch all due gathering rallies globally (with optional error isolation for finishAllDue). */
    public function launchAllDueRallies(?Carbon $now = null, bool $isolateErrors = false): int
    {
        $now ??= now();
        $ids = Rally::query()
            ->where('status', Rally::STATUS_GATHERING)
            ->orderBy('launches_at')
            ->orderBy('id')
            ->pluck('id')
            ->map(fn ($id) => (int) $id)
            ->all();

        return $this->launchGatheringRalliesByIds($ids, $now, $isolateErrors);
    }

    /**
     * Launch any due gathering rallies targeting any of $targetCityIds.
     *
     * @param  list<int>  $targetCityIds
     */
    public function launchDueRalliesOnCities(array $targetCityIds, ?Carbon $now = null): int
    {
        $ids = array_values(array_unique(array_filter(array_map('intval', $targetCityIds))));
        if ($ids === []) {
            return 0;
        }
        $now ??= now();

        $rallyIds = Rally::query()
            ->whereIn('target_city_id', $ids)
            ->where('status', Rally::STATUS_GATHERING)
            ->orderBy('launches_at')
            ->orderBy('id')
            ->pluck('id')
            ->map(fn ($id) => (int) $id)
            ->all();

        return $this->launchGatheringRalliesByIds($rallyIds, $now, isolateErrors: false);
    }

    /**
     * Return due marching rallies involving $city (leader, active participant, or defender), ordered by arrives_at.
     *
     * @return Collection<int, Rally>
     */
    public function dueMarchingRalliesForCity(City $city, ?Carbon $now = null): Collection
    {
        $now ??= now();
        $activeIds = $this->activeRallyIdsForCity($city);
        if ($activeIds === []) {
            return collect();
        }

        return Rally::query()
            ->whereIn('id', $activeIds)
            ->where('status', Rally::STATUS_MARCHING)
            ->whereNotNull('arrives_at')
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->get();
    }

    /** Public hook for MarchService's unified chronological arrival resolver. */
    public function resolveRallyArrivalById(int $rallyId, Carbon $now): bool
    {
        return $this->resolveRallyArrival($rallyId, $now);
    }

    /**
     * Settle due rally transitions (arrivals at leader, launches, target arrivals) for any active rally
     * involving $city (as leader, active participant, or defender target) in strict chronological order.
     * For PvP city targets, delegates to MarchService::resolveDueAttacksOnCities first so earlier attacks
     * from any player on the same target city are always settled first.
     */
    public function finishDueForCity(City $city, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = $this->launchDueRalliesForCity($city, $now);

        $dueRallies = $this->dueMarchingRalliesForCity($city, $now);
        $targetCityIds = $dueRallies
            ->where('target_type', Rally::TARGET_CITY)
            ->pluck('target_city_id')
            ->filter()
            ->map(fn ($id) => (int) $id)
            ->unique()
            ->values()
            ->all();

        if ($targetCityIds !== []) {
            $done += $this->marches->resolveDueAttacksOnCities($targetCityIds, $now);
        }

        // Resolve any remaining due marching rallies (e.g. Big Raider Camps).
        foreach ($this->dueMarchingRalliesForCity($city, $now) as $rally) {
            $done += $this->resolveRallyArrival($rally->id, $now) ? 1 : 0;
        }

        return $done;
    }

    /** Safety-net global rally settlement in strict chronological order with per-rally error isolation. */
    public function finishAllDue(?Carbon $now = null): int
    {
        $now ??= now();
        $done = $this->launchAllDueRallies($now, isolateErrors: true);

        $marching = Rally::query()
            ->where('status', Rally::STATUS_MARCHING)
            ->whereNotNull('arrives_at')
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->pluck('id')
            ->all();

        foreach ($marching as $rallyId) {
            try {
                $done += $this->resolveRallyArrival((int) $rallyId, $now) ? 1 : 0;
            } catch (\Throwable $e) {
                report($e);
            }
        }

        return $done;
    }

    /**
     * Resolve all due marching rallies targeting any of $targetCityIds in chronological order.
     *
     * @param  list<int>  $targetCityIds
     */
    public function resolveDueRalliesOnCities(array $targetCityIds, ?Carbon $now = null): int
    {
        $ids = array_values(array_unique(array_filter(array_map('intval', $targetCityIds))));
        if ($ids === []) {
            return 0;
        }
        $now ??= now();

        $done = $this->launchDueRalliesOnCities($ids, $now);

        $marching = Rally::query()
            ->whereIn('target_city_id', $ids)
            ->where('status', Rally::STATUS_MARCHING)
            ->whereNotNull('arrives_at')
            ->where('arrives_at', '<=', $now)
            ->orderBy('arrives_at')
            ->orderBy('id')
            ->pluck('id')
            ->all();

        foreach ($marching as $rallyId) {
            $done += $this->resolveRallyArrival((int) $rallyId, $now) ? 1 : 0;
        }

        return $done;
    }

    /** @param list<int> $rallyIds */
    private function launchGatheringRalliesByIds(array $rallyIds, Carbon $now, bool $isolateErrors): int
    {
        if ($rallyIds === []) {
            return 0;
        }

        $gathering = Rally::query()
            ->whereIn('id', array_values(array_unique($rallyIds)))
            ->where('status', Rally::STATUS_GATHERING)
            ->orderBy('launches_at')
            ->orderBy('id')
            ->get();

        $done = 0;
        foreach ($gathering as $rally) {
            try {
                $done += $this->settleParticipantArrivalsAtLeader($rally->id, $now);
                $rally->refresh();
                if ($rally->status === Rally::STATUS_GATHERING && $rally->launches_at->lte($now)) {
                    $done += $this->launchRally($rally->id, $now) ? 1 : 0;
                }
            } catch (\Throwable $e) {
                if (! $isolateErrors) {
                    throw $e;
                }
                report($e);
            }
        }

        return $done;
    }

    /**
     * Rule 17: Handle member leaving or being kicked from an alliance.
     * - Pre-launch leader -> cancels rally & returns everyone's troops + refunds energy once.
     * - Pre-launch participant -> withdraws cleanly + refunds energy once.
     * - Post-launch -> rally continues to completion!
     */
    public function handleMemberLeftAlliance(int $cityId): void
    {
        $now = now();

        // First settle any due rallies involving this city.
        $city = City::query()->find($cityId);
        if ($city !== null) {
            $this->finishDueForCity($city, $now);
        }

        // Cancel any pre-launch rallies led by this city.
        $ledIds = Rally::query()
            ->where('leader_city_id', $cityId)
            ->where('status', Rally::STATUS_GATHERING)
            ->orderBy('id')
            ->pluck('id')
            ->all();
        foreach ($ledIds as $rid) {
            $this->cancelRallyInternal($rid, 'leader_left_alliance');
        }

        // Withdraw from any pre-launch rallies joined as non-leader.
        $joined = RallyParticipant::query()
            ->where('city_id', $cityId)
            ->where('is_leader', false)
            ->whereIn('status', RallyParticipant::ACTIVE_GATHERING_STATUSES)
            ->get();
        foreach ($joined as $p) {
            if ($city !== null) {
                try {
                    $this->withdraw($city, $p->rally_id);
                } catch (GameRuleViolation) {
                    // Already launched or resolved concurrently.
                }
            }
        }
    }

    /**
     * Rule 17: Handle city/account deletion.
     * - Pre-launch leader -> cancels rally & returns everyone's troops + refunds energy once.
     * - Pre-launch participant -> withdraws cleanly.
     * - Post-launch leader -> rally continues and other participants' armies are returned, NOT deleted!
     */
    public function handleCityDeleting(int $cityId): void
    {
        $this->handleMemberLeftAlliance($cityId);
    }

    /**
     * War page overview for $city's alliance: active rallies, incoming attacks (defense), and recent history.
     *
     * @return array<string, mixed>
     */
    public function presentWarOverview(City $city): array
    {
        $this->marches->finishDue($city);

        $member = AllianceMember::query()->where('city_id', $city->id)->first();
        if ($member === null) {
            throw new GameRuleViolation('not_in_alliance', 'You are not in an alliance.');
        }

        $allianceId = (int) $member->alliance_id;
        $memberCityIds = AllianceMember::query()
            ->where('alliance_id', $allianceId)
            ->pluck('city_id')
            ->map(fn ($id) => (int) $id)
            ->all();

        // Settle all active rallies for this alliance and incoming attacks/rallies targeting alliance members
        // in strict unified chronological order so expired incoming attacks never appear in incoming_attacks.
        $now = now();
        $this->marches->resolveDueAttacksOnCities($memberCityIds, $now);

        $activeIds = Rally::query()
            ->whereIn('status', Rally::ACTIVE_STATUSES)
            ->where(function ($q) use ($allianceId, $memberCityIds) {
                $q->where('alliance_id', $allianceId)
                    ->orWhereIn('target_city_id', $memberCityIds);
            })
            ->orderBy('launches_at')
            ->orderBy('id')
            ->pluck('id')
            ->all();
        $this->settleRalliesByIds($activeIds, $now);

        $activeRalliesModels = Rally::query()
            ->where('alliance_id', $allianceId)
            ->whereIn('status', Rally::ACTIVE_STATUSES)
            ->with(['participants.city', 'battleReport:id,winner'])
            ->orderBy('launches_at')
            ->get();

        $historyModels = Rally::query()
            ->where('alliance_id', $allianceId)
            ->whereIn('status', [Rally::STATUS_RESOLVED, Rally::STATUS_CANCELLED])
            ->with(['participants.city', 'battleReport:id,winner'])
            ->orderByDesc('resolved_at')
            ->orderByDesc('id')
            ->limit(25)
            ->get();

        $reportIds = $historyModels->pluck('battle_report_id')->filter()->unique()->values()->all();
        $mailReportIdMap = $reportIds === []
            ? []
            : array_flip(
                Mail::query()
                    ->where('city_id', $city->id)
                    ->whereIn('battle_report_id', $reportIds)
                    ->pluck('battle_report_id')
                    ->map(fn ($id) => (int) $id)
                    ->all(),
            );

        $activeRallies = $activeRalliesModels
            ->map(fn (Rally $r) => $this->presentRally($r, $city, $mailReportIdMap))
            ->values()
            ->all();

        $incomingAttacks = $this->presentIncomingAttacksForCities($memberCityIds, $city, $allianceId, $now);

        $history = $historyModels
            ->map(fn (Rally $r) => $this->presentRally($r, $city, $mailReportIdMap))
            ->values()
            ->all();

        return [
            'rallies' => $activeRallies,
            'incoming_attacks' => $incomingAttacks,
            'history' => $history,
        ];
    }

    /**
     * Active incoming attacks (solo marches and enemy rallies) targeting $city itself.
     * Exposes the exact same fields as the War Hall Defense tab, revealing nothing extra about the attacker.
     *
     * @return list<array<string, mixed>>
     */
    public function presentIncomingAttacksForCity(City $city, ?Carbon $now = null): array
    {
        $allianceId = $city->allianceMember?->alliance_id;

        return $this->presentIncomingAttacksForCities(
            [(int) $city->id],
            $city,
            $allianceId !== null ? (int) $allianceId : null,
            $now,
        );
    }

    /**
     * Active incoming attacks (solo marches and enemy rallies) targeting any city in $targetCityIds.
     *
     * @param  list<int>  $targetCityIds
     * @return list<array<string, mixed>>
     */
    public function presentIncomingAttacksForCities(
        array $targetCityIds,
        City $viewer,
        ?int $excludeAllianceId = null,
        ?Carbon $now = null,
    ): array {
        $ids = array_values(array_unique(array_filter(array_map('intval', $targetCityIds))));
        if ($ids === []) {
            return [];
        }
        $now ??= now();

        $incomingSolo = March::query()
            ->whereIn('target_city_id', $ids)
            ->where('purpose', 'attack_city')
            ->where('status', March::STATUS_MARCHING)
            ->where('arrives_at', '>', $now)
            ->with(['city', 'targetCity'])
            ->orderBy('arrives_at')
            ->get()
            ->map(fn (March $m) => [
                'kind' => 'solo',
                'march_id' => $m->id,
                'attacker_city_id' => $m->city_id,
                'attacker_name' => $m->city?->name ?? '',
                'target_city_id' => $m->target_city_id,
                'target_city_name' => $m->targetCity?->name ?? '',
                'target_x' => $m->to_x,
                'target_y' => $m->to_y,
                'arrives_at' => $m->arrives_at->toIso8601String(),
                'can_reinforce' => (int) $m->target_city_id !== (int) $viewer->id,
            ])
            ->values()
            ->all();

        $rallyQuery = Rally::query()
            ->whereIn('target_city_id', $ids)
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
            ->with(['targetCity', 'alliance'])
            ->orderBy('launches_at');

        if ($excludeAllianceId !== null) {
            $rallyQuery->where(fn ($q) => $q->whereNull('alliance_id')->orWhere('alliance_id', '!=', $excludeAllianceId));
        }

        $incomingRallies = $rallyQuery
            ->get()
            ->map(fn (Rally $r) => [
                'kind' => 'rally',
                'rally_id' => $r->id,
                'status' => $r->status,
                'attacker_name' => $r->leader_name,
                'attacker_alliance_tag' => $r->alliance?->tag,
                'target_city_id' => $r->target_city_id,
                'target_city_name' => $r->targetCity?->name ?? $r->target_label,
                'target_x' => $r->target_x,
                'target_y' => $r->target_y,
                'launches_at' => $r->launches_at->toIso8601String(),
                'arrives_at' => $r->arrives_at?->toIso8601String(),
                'can_reinforce' => (int) $r->target_city_id !== (int) $viewer->id,
            ])
            ->values()
            ->all();

        return array_merge($incomingRallies, $incomingSolo);
    }

    /**
     * @param  array<int, int>|null  $mailReportIdMap  flipped map of battle_report_id => index for viewer's mailbox (prevents N+1)
     * @return array<string, mixed>
     */
    public function presentRally(Rally $rally, City $viewer, ?array $mailReportIdMap = null): array
    {
        $rallyCfg = GameConfig::rallyConfig();
        $activeStatuses = array_merge(
            RallyParticipant::ACTIVE_GATHERING_STATUSES,
            [RallyParticipant::STATUS_MARCHING_TO_TARGET, RallyParticipant::STATUS_RETURNING, RallyParticipant::STATUS_DONE],
        );

        $participants = $rally->participants
            ->filter(fn (RallyParticipant $p) => in_array($p->status, $activeStatuses, true))
            ->sortBy([['is_leader', 'desc'], ['id', 'asc']])
            ->values();

        $currentTroops = (int) $participants->sum('troops_count');
        $isLeader = (int) $rally->leader_city_id === (int) $viewer->id;
        $myParticipant = $participants->firstWhere('city_id', $viewer->id);
        $wasKicked = $rally->participants->contains(
            fn (RallyParticipant $p) => (int) $p->city_id === (int) $viewer->id && $p->status === RallyParticipant::STATUS_KICKED,
        );
        $winner = $rally->battle_report_id !== null ? ($rally->battleReport?->winner ?? null) : null;
        $hasReportMail = $rally->battle_report_id !== null
            ? ($mailReportIdMap !== null
                ? isset($mailReportIdMap[(int) $rally->battle_report_id])
                : Mail::query()
                    ->where('city_id', $viewer->id)
                    ->where('battle_report_id', $rally->battle_report_id)
                    ->exists())
            : false;

        return [
            'id' => $rally->id,
            'alliance_id' => $rally->alliance_id,
            'leader_city_id' => $rally->leader_city_id,
            'leader_name' => $rally->leader_name,
            'leader_x' => $rally->leader_x,
            'leader_y' => $rally->leader_y,
            'target_type' => $rally->target_type,
            'target_city_id' => $rally->target_city_id,
            'target_x' => $rally->target_x,
            'target_y' => $rally->target_y,
            'target_label' => $rally->target_label,
            'target_level' => $rally->target_level,
            'formation' => $rally->formation,
            'hero_key' => $rally->hero_key,
            'duration_minutes' => $rally->duration_minutes,
            'status' => $rally->status,
            'cancel_reason' => $rally->cancel_reason,
            'winner' => $winner,
            'has_report_mail' => $hasReportMail,
            'max_troops' => $rally->max_troops,
            'current_troops' => $currentTroops,
            'participants_count' => $participants->count(),
            'max_participants' => (int) ($rallyCfg['max_participants'] ?? 10),
            'min_participants' => (int) ($rallyCfg['min_participants'] ?? 2),
            'launches_at' => $rally->launches_at->toIso8601String(),
            'launched_at' => $rally->launched_at?->toIso8601String(),
            'arrives_at' => $rally->arrives_at?->toIso8601String(),
            'resolved_at' => $rally->resolved_at?->toIso8601String(),
            'battle_report_id' => $rally->battle_report_id,
            'is_leader' => $isLeader,
            'is_participant' => $myParticipant !== null,
            'can_join' => $rally->status === Rally::STATUS_GATHERING && $myParticipant === null && ! $wasKicked && now()->lt($rally->launches_at),
            'can_withdraw' => $rally->status === Rally::STATUS_GATHERING && $myParticipant !== null && ! $isLeader && now()->lt($rally->launches_at),
            'can_cancel' => $rally->status === Rally::STATUS_GATHERING && $isLeader && now()->lt($rally->launches_at),
            'participants' => $participants->map(fn (RallyParticipant $p) => [
                'id' => $p->id,
                'city_id' => $p->city_id,
                'city_name' => $p->city?->name ?? ($p->is_leader ? $rally->leader_name : ''),
                'is_leader' => (bool) $p->is_leader,
                'status' => $p->status,
                'troops_count' => (int) $p->troops_count,
                'troops' => $p->troops ?? [],
                'arrives_at_leader' => $p->arrives_at_leader->toIso8601String(),
                'can_kick' => $isLeader && ! $p->is_leader && $rally->status === Rally::STATUS_GATHERING && now()->lt($rally->launches_at),
            ])->all(),
        ];
    }

    /** @param list<int> $rallyIds */
    private function settleRalliesByIds(array $rallyIds, Carbon $now): int
    {
        $done = 0;
        foreach (array_values(array_unique($rallyIds)) as $rallyId) {
            $done += $this->settleRallyIfDue($rallyId, $now);
        }

        return $done;
    }

    private function settleRallyIfDue(int $rallyId, ?Carbon $now = null): int
    {
        $now ??= now();
        $done = 0;

        $rally = Rally::query()->find($rallyId);
        if ($rally === null || ! in_array($rally->status, Rally::ACTIVE_STATUSES, true)) {
            return 0;
        }

        if ($rally->status === Rally::STATUS_GATHERING) {
            $done += $this->settleParticipantArrivalsAtLeader($rallyId, $now);

            $rally->refresh();
            if ($rally->status === Rally::STATUS_GATHERING && $rally->launches_at->lte($now)) {
                $done += $this->launchRally($rallyId, $now) ? 1 : 0;
            }
        }

        $rally->refresh();
        if ($rally->status === Rally::STATUS_MARCHING && $rally->arrives_at !== null && $rally->arrives_at->lte($now)) {
            if ($rally->target_type === Rally::TARGET_CITY && $rally->target_city_id !== null) {
                $done += $this->marches->resolveDueAttacksOnCities([(int) $rally->target_city_id], $now);
            } else {
                $done += $this->resolveRallyArrival($rallyId, $now) ? 1 : 0;
            }
        }

        return $done;
    }

    private function settleParticipantArrivalsAtLeader(int $rallyId, Carbon $now): int
    {
        return DB::transaction(function () use ($rallyId, $now) {
            $rally = Rally::query()->lockForUpdate()->find($rallyId);
            if ($rally === null || $rally->status !== Rally::STATUS_GATHERING) {
                return 0;
            }

            $arriving = RallyParticipant::query()
                ->where('rally_id', $rally->id)
                ->where('status', RallyParticipant::STATUS_MARCHING_TO_LEADER)
                ->where('arrives_at_leader', '<=', $now)
                ->where('arrives_at_leader', '<=', $rally->launches_at)
                ->orderBy('id')
                ->get();

            if ($arriving->isEmpty()) {
                return 0;
            }

            $marchIds = $arriving->pluck('march_id')->filter()->sort()->values()->all();
            $lockedMarches = $marchIds !== []
                ? March::query()->whereIn('id', $marchIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            $cityIds = $arriving->pluck('city_id')->filter()->unique()->sort()->values()->all();
            $lockedCities = $cityIds !== []
                ? City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            $count = 0;
            foreach ($arriving as $p) {
                $p->status = RallyParticipant::STATUS_ARRIVED;
                $p->save();

                if ($p->march_id !== null && ($m = $lockedMarches->get($p->march_id)) !== null) {
                    $m->status = March::STATUS_RALLY_WAITING;
                    $m->save();
                }

                if ($p->city_id !== null && ($c = $lockedCities->get($p->city_id)) !== null) {
                    $this->emir->syncCityPower($c);
                    $this->resources->recalculate($c);
                }

                $count++;
            }

            return $count;
        });
    }

    private function launchRally(int $rallyId, Carbon $now): bool
    {
        return DB::transaction(function () use ($rallyId, $now) {
            $rally = Rally::query()->lockForUpdate()->find($rallyId);
            if ($rally === null || $rally->status !== Rally::STATUS_GATHERING || $rally->launches_at->gt($now)) {
                return false;
            }

            $participants = RallyParticipant::query()
                ->where('rally_id', $rally->id)
                ->whereIn('status', RallyParticipant::ACTIVE_GATHERING_STATUSES)
                ->orderBy('id')
                ->get();

            $marchIds = $participants->pluck('march_id')->filter()->sort()->values()->all();
            $lockedMarches = $marchIds !== []
                ? March::query()->whereIn('id', $marchIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            $cityIds = $participants->pluck('city_id')->filter()->unique()->sort()->values()->all();
            $lockedCities = $cityIds !== []
                ? City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            /** @var list<RallyParticipant> $arrived */
            $arrived = [];
            foreach ($participants as $p) {
                if ($p->status === RallyParticipant::STATUS_MARCHING_TO_LEADER) {
                    if ($p->arrives_at_leader->lte($rally->launches_at)) {
                        $p->status = RallyParticipant::STATUS_ARRIVED;
                        $p->save();
                        $arrived[] = $p;
                    } else {
                        // Late participant returns home & gets energy refunded once.
                        $pCity = $p->city_id !== null ? $lockedCities->get($p->city_id) : null;
                        $pMarch = $p->march_id !== null ? $lockedMarches->get($p->march_id) : null;
                        if ($pCity !== null) {
                            $this->refundEnergyOnce($p, $pCity, $rally->launches_at);
                            $this->returnParticipantMarch($p, $pMarch, $pCity, $rally->launches_at, RallyParticipant::STATUS_LATE_RETURNED);
                        } else {
                            $p->status = RallyParticipant::STATUS_LATE_RETURNED;
                            $p->save();
                        }
                    }
                } else {
                    $arrived[] = $p;
                }
            }

            $minParticipants = (int) (GameConfig::rallyConfig()['min_participants'] ?? 2);
            if (count($arrived) < $minParticipants) {
                foreach ($arrived as $p) {
                    $pCity = $p->city_id !== null ? $lockedCities->get($p->city_id) : null;
                    $pMarch = $p->march_id !== null ? $lockedMarches->get($p->march_id) : null;
                    if ($pCity !== null) {
                        $this->refundEnergyOnce($p, $pCity, $rally->launches_at);
                        $this->returnParticipantMarch($p, $pMarch, $pCity, $rally->launches_at, RallyParticipant::STATUS_DONE, immediateIfLeader: true);
                    }
                }
                $rally->status = Rally::STATUS_CANCELLED;
                $rally->cancel_reason = 'not_enough_participants';
                $rally->resolved_at = $rally->launches_at;
                $rally->save();

                return true;
            }

            // Combine all arrived troops to calculate combined march speed.
            $combinedTroops = [];
            foreach ($arrived as $p) {
                foreach ($p->troops ?? [] as $stack) {
                    $combinedTroops[] = $stack;
                }
            }
            $combinedTroops = $this->marches->normalizeTroops($combinedTroops);

            $travelSeconds = $this->marches->travelSeconds(
                $rally->leader_x,
                $rally->leader_y,
                $rally->target_x,
                $rally->target_y,
                $combinedTroops,
            );
            $launchedAt = $rally->launches_at->copy();
            $arrivesAt = $launchedAt->copy()->addSeconds($travelSeconds);

            // Snapshot leader bonuses & hungry state at launch (resilient to post-launch leader account deletion).
            $leaderCity = $rally->leader_city_id !== null ? $lockedCities->get($rally->leader_city_id) : null;
            if ($leaderCity !== null) {
                $this->resources->syncHungry($leaderCity);
                $heroCtx = $rally->hero_id !== null ? ['hero_id' => (int) $rally->hero_id] : [];
                $rally->leader_bonuses_snapshot = $this->bonuses->all($leaderCity, $heroCtx);
                $rally->leader_hungry_snapshot = (bool) $leaderCity->hungry;
            }

            $rally->status = Rally::STATUS_MARCHING;
            $rally->launched_at = $launchedAt;
            $rally->arrives_at = $arrivesAt;
            $rally->save();

            foreach ($arrived as $p) {
                $p->status = RallyParticipant::STATUS_MARCHING_TO_TARGET;
                $p->save();

                if ($p->march_id !== null && ($m = $lockedMarches->get($p->march_id)) !== null) {
                    $m->from_x = $rally->leader_x;
                    $m->from_y = $rally->leader_y;
                    $m->to_x = $rally->target_x;
                    $m->to_y = $rally->target_y;
                    $m->departs_at = $launchedAt;
                    $m->arrives_at = $arrivesAt;
                    $m->status = March::STATUS_MARCHING;
                    $m->save();
                }

                // Point 5: Recalculate city power & wheat upkeep after leaving STATUS_RALLY_WAITING,
                // settling resources cleanly up to launch time.
                if ($p->city_id !== null && ($pCity = $lockedCities->get($p->city_id)) !== null) {
                    $this->emir->syncCityPower($pCity);
                    $this->resources->recalculate($pCity, $launchedAt);
                }
            }

            return true;
        });
    }

    private function resolveRallyArrival(int $rallyId, Carbon $now): bool
    {
        $preRally = Rally::query()->find($rallyId);
        if ($preRally === null || $preRally->status !== Rally::STATUS_MARCHING || $preRally->arrives_at === null || $preRally->arrives_at->gt($now)) {
            return false;
        }

        // Before locking for battle, settle any incoming reinforcements targeting the defender city arriving <= rally arrives_at.
        if ($preRally->target_type === Rally::TARGET_CITY && $preRally->target_city_id !== null) {
            $this->marches->resolveDueReinforcementsBefore((int) $preRally->target_city_id, $preRally->arrives_at);
        }

        return DB::transaction(function () use ($rallyId) {
            // Strict lock order: Rally -> Marches (by id ASC) -> Cities (by id ASC).
            $rally = Rally::query()->lockForUpdate()->find($rallyId);
            if ($rally === null || $rally->status !== Rally::STATUS_MARCHING) {
                return false;
            }

            $participants = RallyParticipant::query()
                ->where('rally_id', $rally->id)
                ->where('status', RallyParticipant::STATUS_MARCHING_TO_TARGET)
                ->orderBy('id')
                ->get();

            $garrisonIds = [];
            if ($rally->target_type === Rally::TARGET_CITY && $rally->target_city_id !== null) {
                $garrisonIds = March::query()
                    ->where('target_city_id', $rally->target_city_id)
                    ->where('purpose', March::PURPOSE_REINFORCE)
                    ->where('status', March::STATUS_GARRISONED)
                    ->pluck('id')
                    ->all();
            }

            $marchIds = array_values(array_unique(array_merge(
                $participants->pluck('march_id')->filter()->all(),
                $garrisonIds,
            )));
            sort($marchIds);

            $lockedMarches = $marchIds !== []
                ? March::query()->whereIn('id', $marchIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            $garrisoned = $lockedMarches
                ->filter(fn (March $m) => $m->purpose === March::PURPOSE_REINFORCE
                    && $m->status === March::STATUS_GARRISONED
                    && $rally->target_city_id !== null
                    && (int) $m->target_city_id === (int) $rally->target_city_id)
                ->sortBy('id')
                ->values();

            $cityIds = array_values(array_unique(array_filter(array_merge(
                $participants->pluck('city_id')->all(),
                [$rally->leader_city_id, $rally->target_city_id],
                $garrisoned->pluck('city_id')->all(),
            ))));
            sort($cityIds);

            $lockedCities = $cityIds !== []
                ? City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            if ($rally->target_type === Rally::TARGET_CITY) {
                $this->resolvePvpRally($rally, $participants, $garrisoned, $lockedMarches, $lockedCities);
            } else {
                $this->resolveBigRaiderCampRally($rally, $participants, $lockedMarches, $lockedCities);
            }

            return true;
        });
    }

    /**
     * @param  Collection<int, RallyParticipant>  $participants
     * @param  Collection<int, March>  $garrisoned
     * @param  Collection<int, March>  $lockedMarches
     * @param  Collection<int, City>  $lockedCities
     */
    private function resolvePvpRally(
        Rally $rally,
        Collection $participants,
        Collection $garrisoned,
        Collection $lockedMarches,
        Collection $lockedCities,
    ): void {
        $defenderCity = $rally->target_city_id !== null ? $lockedCities->get($rally->target_city_id) : null;
        $arrivesAt = $rally->arrives_at->copy();

        // Point 3: If no participant has an existing city anymore, finish cleanly with no battle and no report.
        $hasLivingParticipant = $participants->contains(
            fn (RallyParticipant $p) => $p->city_id !== null && $lockedCities->has($p->city_id),
        );
        if (! $hasLivingParticipant) {
            foreach ($participants as $p) {
                $p->status = RallyParticipant::STATUS_DONE;
                $p->save();
            }
            $rally->status = Rally::STATUS_RESOLVED;
            $rally->cancel_reason = 'no_participants_remaining';
            $rally->resolved_at = $arrivesAt;
            $rally->save();

            return;
        }

        // Rule 14: If defender is gone, shielded, or joined the same alliance before arrival -> return all armies with no battle.
        $sameAllianceAsRally = false;
        if ($defenderCity !== null && $rally->alliance_id !== null) {
            $defAllianceId = AllianceMember::query()->where('city_id', $defenderCity->id)->value('alliance_id');
            $sameAllianceAsRally = $defAllianceId !== null && (int) $defAllianceId === (int) $rally->alliance_id;
        }

        if ($defenderCity === null || $defenderCity->hasShield() || $sameAllianceAsRally) {
            $this->returnAllParticipantsWithoutBattle($rally, $participants, $lockedMarches, $lockedCities, $arrivesAt, refundEnergy: false);
            $rally->status = Rally::STATUS_RESOLVED;
            $rally->resolved_at = $arrivesAt;
            $rally->save();

            return;
        }

        // Settle resources & hungry state for defender and existing leader.
        $this->resources->settle($defenderCity);
        $this->resources->syncHungry($defenderCity);

        $leaderCity = $rally->leader_city_id !== null ? $lockedCities->get($rally->leader_city_id) : null;
        if ($leaderCity !== null) {
            $this->resources->settle($leaderCity);
            $this->resources->syncHungry($leaderCity);
        }

        // Build combined attacker army + owner contributions + free hospital beds.
        $combinedAtkTroops = [];
        $atkOwnerContributions = [];
        $atkFreeBedsByCityId = [];
        $attackerCityIds = [];

        foreach ($participants as $p) {
            $ownerKey = "participant:{$p->id}";
            $pCityId = (int) ($p->city_id ?? 0);
            $pTroops = $this->marches->normalizeTroops($p->troops ?? []);
            foreach ($pTroops as $st) {
                $combinedAtkTroops[] = $st;
            }
            $atkOwnerContributions[$ownerKey] = [
                'city_id' => $pCityId,
                'stacks' => $this->marches->stackCountMap($pTroops),
            ];
            if ($pCityId > 0) {
                $attackerCityIds[] = $pCityId;
                if (! isset($atkFreeBedsByCityId[$pCityId])) {
                    $pCity = $lockedCities->get($pCityId);
                    $atkFreeBedsByCityId[$pCityId] = $pCity !== null ? $this->troops->freeHospitalBeds($pCity) : 0;
                }
            }
        }
        $combinedAtkTroops = $this->marches->normalizeTroops($combinedAtkTroops);

        // Build defender defense line (Rules 4 & 5) + participating reinforcements ON TOP of the line.
        $defTroops = $defenderCity->troops()->where('count', '>', 0)->get()
            ->map(fn ($t) => ['type' => $t->type, 'tier' => $t->tier, 'count' => $t->count])
            ->values()
            ->all();

        $battleCfg = GameConfig::battleConfig();
        $excludeDefSiege = (bool) ($battleCfg['siege']['defender_excludes_siege'] ?? true);
        $defenseLine = DefenseLineSelector::select($defTroops, $this->marches->defenseLineCap($defenderCity), $excludeDefSiege);
        $fightingCityTroops = $defenseLine['reserve_total'] > 0 ? $defenseLine['fighting'] : $defTroops;

        /** @var list<March> $participatingReinf */
        $participatingReinf = [];
        foreach ($garrisoned as $reinf) {
            if ($reinf->arrives_at->gt($arrivesAt)) {
                continue;
            }
            if (in_array((int) $reinf->city_id, $attackerCityIds, true)) {
                continue;
            }
            if (! $this->marches->sameAlliance($defenderCity->id, (int) $reinf->city_id)) {
                continue;
            }
            if ($this->marches->totalTroopCount($reinf->troops ?? []) <= 0) {
                continue;
            }
            if (! $lockedCities->has($reinf->city_id)) {
                continue;
            }
            $participatingReinf[] = $reinf;
        }

        $wallLevel = (int) ($defenderCity->buildings()->where('type', 'wall')->value('level') ?? 0);
        $defCityFreeBeds = $this->troops->freeHospitalBeds($defenderCity);

        $atkBonuses = $leaderCity !== null
            ? $this->bonuses->all($leaderCity, $rally->hero_id !== null ? ['hero_id' => (int) $rally->hero_id] : [])
            : ($rally->leader_bonuses_snapshot ?? []);
        $atkHungry = $leaderCity !== null ? (bool) $leaderCity->hungry : (bool) $rally->leader_hungry_snapshot;

        $defOwnerContributions = [
            'city' => [
                'city_id' => $defenderCity->id,
                'stacks' => $this->marches->stackCountMap($fightingCityTroops),
            ],
        ];
        $defFreeBedsByCityId = [$defenderCity->id => $defCityFreeBeds];
        $combinedDefTroops = $fightingCityTroops;

        foreach ($participatingReinf as $reinf) {
            $allyCityId = (int) $reinf->city_id;
            if (! isset($defFreeBedsByCityId[$allyCityId])) {
                $allyCity = $lockedCities->get($allyCityId);
                $defFreeBedsByCityId[$allyCityId] = $allyCity !== null ? $this->troops->freeHospitalBeds($allyCity) : 0;
            }
            $reinfHealthy = [];
            foreach ($reinf->troops ?? [] as $stack) {
                $cnt = (int) ($stack['count'] ?? 0);
                if ($cnt > 0) {
                    $reinfHealthy[] = ['type' => (string) $stack['type'], 'tier' => (int) $stack['tier'], 'count' => $cnt];
                    $combinedDefTroops[] = ['type' => (string) $stack['type'], 'tier' => (int) $stack['tier'], 'count' => $cnt];
                }
            }
            $defOwnerContributions["march:{$reinf->id}"] = [
                'city_id' => $allyCityId,
                'stacks' => $this->marches->stackCountMap($reinfHealthy),
            ];
        }

        // Rule 12 & 13: Unified BattleSimulator run. Attacker uses hospital_free = PHP_INT_MAX so
        // ReinforcementSplitter enforces each participant's own free hospital beds (100% excess -> dead).
        $res = BattleSimulator::run(
            [
                'troops' => $combinedAtkTroops,
                'formation' => $rally->formation,
                'bonuses' => $atkBonuses,
                'hungry' => $atkHungry,
                'hospital_free' => PHP_INT_MAX,
            ],
            [
                'troops' => $combinedDefTroops,
                'formation' => 'shield_wall',
                'bonuses' => $this->bonuses->all($defenderCity),
                'hungry' => (bool) $defenderCity->hungry,
                'hospital_free' => $participatingReinf === [] ? $defCityFreeBeds : PHP_INT_MAX,
                'wall_bonus' => $wallLevel * 0.02,
            ],
            $battleCfg,
            mode: 'pvp',
            seed: $this->battleSeed,
        );

        // What the city costs the attackers; each participant's own beds are applied in the split below.
        $res = CityAssaultLosses::apply($res, $atkBonuses, $this->bonuses->all($defenderCity), $wallLevel * 0.02, $battleCfg);

        // Split attacker losses across participants; excess over each owner's free beds dies (ratio = 1.0).
        $atkAllocated = ReinforcementSplitter::split(
            $res['attacker']['stacks'],
            $atkOwnerContributions,
            $atkFreeBedsByCityId,
            1.0,
        );
        $this->rebuildSideSummaryFromSplit($res['attacker'], $atkAllocated, excludeSiege: false);

        // Apply defender losses (solo city or city + reinforcements).
        $allySummaries = [];
        if ($participatingReinf === []) {
            foreach ($res['defender']['stacks'] as $stack) {
                $lost = (int) $stack['wounded'] + (int) $stack['dead'];
                if ($lost <= 0) {
                    continue;
                }
                $row = Troop::query()
                    ->where('city_id', $defenderCity->id)
                    ->where('type', $stack['type'])
                    ->where('tier', $stack['tier'])
                    ->lockForUpdate()
                    ->first();
                if ($row !== null) {
                    $row->count = max(0, $row->count - $lost);
                    $row->wounded += (int) $stack['wounded'];
                    $row->save();
                }
            }
        } else {
            $excessDeadRatio = (float) ($battleCfg['loss_rules']['pvp']['defender_excess_dead'] ?? 0.50);
            $defAllocated = ReinforcementSplitter::split(
                $res['defender']['stacks'],
                $defOwnerContributions,
                $defFreeBedsByCityId,
                $excessDeadRatio,
            );
            $this->rebuildSideSummaryFromSplit($res['defender'], $defAllocated, excludeSiege: $excludeDefSiege);

            foreach ($defAllocated['city'] ?? [] as $stack) {
                $lost = (int) $stack['wounded'] + (int) $stack['dead'];
                if ($lost <= 0) {
                    continue;
                }
                $row = Troop::query()
                    ->where('city_id', $defenderCity->id)
                    ->where('type', $stack['type'])
                    ->where('tier', $stack['tier'])
                    ->lockForUpdate()
                    ->first();
                if ($row !== null) {
                    $row->count = max(0, $row->count - $lost);
                    $row->wounded += (int) $stack['wounded'];
                    $row->save();
                }
            }

            $allyCitiesToSync = [];
            foreach ($participatingReinf as $reinf) {
                $ownerKey = "march:{$reinf->id}";
                $reinfStacks = $defAllocated[$ownerKey] ?? [];
                $allyCityId = (int) $reinf->city_id;
                $allyCity = $lockedCities->get($allyCityId);
                if ($allyCity !== null) {
                    $allyCitiesToSync[$allyCityId] = $allyCity;
                }

                $priorWounded = [];
                foreach ($reinf->troops ?? [] as $st) {
                    $k = "{$st['type']}:{$st['tier']}";
                    $priorWounded[$k] = ($priorWounded[$k] ?? 0) + max(0, (int) ($st['wounded'] ?? 0));
                }
                $allocByKey = [];
                foreach ($reinfStacks as $st) {
                    $allocByKey["{$st['type']}:{$st['tier']}"] = $st;
                }

                $updatedTroops = [];
                $healthyLeft = 0;
                $woundedLeft = 0;
                foreach (array_values(array_unique(array_merge(array_keys($priorWounded), array_keys($allocByKey)))) as $k) {
                    [$tType, $tTierStr] = explode(':', $k);
                    $newCount = isset($allocByKey[$k]) ? (int) $allocByKey[$k]['remaining'] : 0;
                    $newWounded = ($priorWounded[$k] ?? 0) + (isset($allocByKey[$k]) ? (int) $allocByKey[$k]['wounded'] : 0);
                    if ($newCount > 0 || $newWounded > 0) {
                        $updatedTroops[] = ['type' => $tType, 'tier' => (int) $tTierStr, 'count' => $newCount, 'wounded' => $newWounded];
                        $healthyLeft += $newCount;
                        $woundedLeft += $newWounded;
                    }
                }
                $reinf->troops = $updatedTroops;
                if ($healthyLeft <= 0) {
                    if ($woundedLeft > 0) {
                        $reinfTravel = max(1, (int) $reinf->departs_at->diffInSeconds($reinf->arrives_at));
                        $reinf->status = March::STATUS_RETURNING;
                        $reinf->returns_at = $arrivesAt->copy()->addSeconds($reinfTravel);
                    } else {
                        $reinf->status = March::STATUS_DONE;
                        $reinf->returns_at = $arrivesAt->copy();
                    }
                }
                $reinf->save();

                if ($allyCity !== null) {
                    if (! isset($allySummaries[$allyCityId])) {
                        $allySummaries[$allyCityId] = [
                            'city' => $allyCity,
                            'initial_total' => 0,
                            'remaining_total' => 0,
                            'wounded_total' => 0,
                            'dead_total' => 0,
                            'stacks' => [],
                        ];
                    }
                    foreach ($reinfStacks as $st) {
                        $allySummaries[$allyCityId]['initial_total'] += (int) $st['initial'];
                        $allySummaries[$allyCityId]['remaining_total'] += (int) $st['remaining'];
                        $allySummaries[$allyCityId]['wounded_total'] += (int) $st['wounded'];
                        $allySummaries[$allyCityId]['dead_total'] += (int) $st['dead'];
                        $allySummaries[$allyCityId]['stacks'][] = $st;
                    }
                }
            }

            foreach ($allyCitiesToSync as $allyCity) {
                $this->emir->syncCityPower($allyCity);
                $this->resources->recalculate($allyCity);
            }
        }

        // Point 8: Auto 8h shield includes city reserve power (excluding defender siege) in initial & remaining power.
        $reservePower = 0.0;
        foreach ($defenseLine['reserve'] as $st) {
            $reservePower += (int) $st['count'] * (float) (2 ** ((int) $st['tier'] - 1));
        }
        $reservePowerInt = (int) round($reservePower);
        $defInitPwr = (int) $res['defender']['initial_power'] + $reservePowerInt;
        if ($defInitPwr > 0) {
            $defRemPwr = (int) $res['defender']['remaining_power'] + $reservePowerInt;
            $defLostRatio = 1.0 - ($defRemPwr / $defInitPwr);
            if ($defLostRatio > (float) GameConfig::map()['auto_shield_loss_ratio']) {
                $defenderCity->shield_until = now()->addHours((int) GameConfig::map()['auto_shield_hours']);
                $defenderCity->newbie_shield = false;
                $defenderCity->save();
            }
        }

        // Rule 15: PvP rally loot capped at 50,000 total, split proportionally by surviving carry load with exact sum.
        $totalLootRes = [];
        $lootShareByParticipant = [];
        foreach ($participants as $p) {
            $lootShareByParticipant["participant:{$p->id}"] = [];
        }

        if ($res['winner'] === 'attacker') {
            $survivingLoadByParticipant = [];
            $totalSurvivingLoad = 0;
            foreach ($participants as $p) {
                $key = "participant:{$p->id}";
                if ($p->city_id === null || ! $lockedCities->has($p->city_id)) {
                    $survivingLoadByParticipant[$key] = 0;

                    continue;
                }
                $survivingStacks = array_map(fn ($s) => [
                    'type' => $s['type'],
                    'tier' => (int) $s['tier'],
                    'count' => (int) $s['remaining'],
                ], $atkAllocated[$key] ?? []);
                $load = $this->marches->armyLoad($survivingStacks);
                $survivingLoadByParticipant[$key] = $load;
                $totalSurvivingLoad += $load;
            }

            $rallyLootCap = (int) (GameConfig::rallyConfig()['pvp_max_loot'] ?? 50000);
            $loadLeft = min($totalSurvivingLoad, $rallyLootCap);
            $ratio = (float) GameConfig::map()['march']['pvp_loot_ratio'];
            $protected = $this->resources->protectedPerResource($defenderCity);
            $defLive = $this->resources->current($defenderCity);

            foreach ($defLive as $rKey => $rRow) {
                if ($loadLeft <= 0) {
                    break;
                }
                $lootable = max(0.0, (float) $rRow['amount'] - $protected);
                $steal = min($loadLeft, (int) floor($lootable * $ratio));
                if ($steal > 0) {
                    $this->resources->change($defenderCity, $rKey, -$steal, 'rally_pvp_looted');
                    $totalLootRes[$rKey] = $steal;
                    $loadLeft -= $steal;

                    $shares = ReinforcementSplitter::distributeLargestRemainder($steal, $survivingLoadByParticipant);
                    foreach ($shares as $pKey => $amt) {
                        if ($amt > 0) {
                            $lootShareByParticipant[$pKey][$rKey] = $amt;
                        }
                    }
                }
            }
        }

        $this->emir->syncCityPower($defenderCity);
        $this->resources->recalculate($defenderCity);

        $reasons = BattleSummary::reasons(
            $res['attacker'],
            $res['defender'],
            [
                'winner' => $res['winner'],
                'attacker_hero_key' => $rally->hero_key,
                'wall_bonus' => $wallLevel * 0.02,
                'attacker_hungry' => $atkHungry,
                'defender_hungry' => (bool) $defenderCity->hungry,
            ],
            $battleCfg,
            GameConfig::mailConfig()['reason_thresholds'] ?? [],
        );
        $reasons = CityAssaultLosses::explain($reasons, $res['attacker'], (int) (GameConfig::mailConfig()['reason_thresholds']['max_reasons'] ?? 3));

        $reportAttackerCityId = $rally->leader_city_id
            ?? $participants->first(fn (RallyParticipant $p) => $p->city_id !== null)?->city_id
            ?? $defenderCity->id;

        $report = BattleReport::query()->create([
            'attacker_city_id' => $reportAttackerCityId,
            'defender_city_id' => $defenderCity->id,
            'mode' => 'pvp',
            'target_label' => $defenderCity->name,
            'seed' => $res['seed'],
            'winner' => $res['winner'],
            'input' => ['formation' => $rally->formation, 'hero_id' => $rally->hero_id, 'rally_id' => $rally->id, 'troops' => $combinedAtkTroops],
            'result' => [
                'attacker' => $res['attacker'],
                'defender' => $res['defender'],
                'loot' => $totalLootRes,
                'attacker_hero_key' => $rally->hero_key,
                'reasons' => $reasons,
            ],
            'round_log' => $res['round_log'],
        ]);
        app(BattleRecordService::class)->recordRally($report, $participants->pluck('city_id'));

        $mailMeta = [
            'rally_id' => $rally->id,
            'attacker_name' => $rally->leader_name,
            'defender_name' => $defenderCity->name,
            'attacker_coords' => ['x' => $rally->leader_x, 'y' => $rally->leader_y],
            'defender_coords' => ['x' => $defenderCity->x, 'y' => $defenderCity->y],
            'attacker_hero_key' => $rally->hero_key,
        ];
        $mailService = app(MailService::class);

        // Rule 5: Defender report shows fighting_total and reserve_total; attacker reports NEVER include reserve_total.
        $mailService->sendBattleMail($defenderCity, $report, 'defender', array_merge($mailMeta, [
            'opponent' => $rally->leader_name,
            'defense_line' => [
                'cap' => $defenseLine['cap'],
                'fighting_total' => $defenseLine['fighting_total'],
                'reserve_total' => $defenseLine['reserve_total'],
            ],
        ]));

        foreach ($allySummaries as $allyData) {
            /** @var City $allyCity */
            $allyCity = $allyData['city'];
            $mailService->sendBattleMail($allyCity, $report, 'defender', array_merge($mailMeta, [
                'opponent' => $rally->leader_name,
                'ally_reinforcement' => [
                    'reinforced_city_id' => $defenderCity->id,
                    'reinforced_city_name' => $defenderCity->name,
                    'initial_total' => $allyData['initial_total'],
                    'remaining_total' => $allyData['remaining_total'],
                    'wounded_total' => $allyData['wounded_total'],
                    'dead_total' => $allyData['dead_total'],
                    'stacks' => $allyData['stacks'],
                ],
            ]));
        }

        // Update each participant's returning march & send individual battle report (Rule 16).
        foreach ($participants as $p) {
            $pKey = "participant:{$p->id}";
            $pStacks = $atkAllocated[$pKey] ?? [];
            $pLoot = $lootShareByParticipant[$pKey] ?? [];
            $pCity = $p->city_id !== null ? $lockedCities->get($p->city_id) : null;
            $pMarch = $p->march_id !== null ? $lockedMarches->get($p->march_id) : null;

            if ($pCity === null) {
                $p->status = RallyParticipant::STATUS_DONE;
                $p->save();

                continue;
            }

            $mailService->sendBattleMail($pCity, $report, 'attacker', array_merge($mailMeta, [
                'opponent' => $defenderCity->name,
                'rally_participant' => [
                    'rally_id' => $rally->id,
                    'initial_total' => array_sum(array_column($pStacks, 'initial')),
                    'remaining_total' => array_sum(array_column($pStacks, 'remaining')),
                    'wounded_total' => array_sum(array_column($pStacks, 'wounded')),
                    'dead_total' => array_sum(array_column($pStacks, 'dead')),
                    'stacks' => $pStacks,
                    'loot' => $pLoot,
                ],
            ]));

            $returningTroops = array_map(fn ($s) => [
                'type' => $s['type'],
                'tier' => (int) $s['tier'],
                'count' => (int) $s['remaining'],
                'wounded' => (int) $s['wounded'],
            ], $pStacks);

            $returnTravel = $this->marches->travelSeconds($rally->target_x, $rally->target_y, $pCity->x, $pCity->y, $returningTroops);
            if ($pMarch !== null) {
                $pMarch->troops = $returningTroops;
                $pMarch->loot = ['resources' => $pLoot];
                $pMarch->battle_report_id = $report->id;
                $pMarch->from_x = $rally->target_x;
                $pMarch->from_y = $rally->target_y;
                $pMarch->to_x = $pCity->x;
                $pMarch->to_y = $pCity->y;
                $pMarch->status = March::STATUS_RETURNING;
                $pMarch->returns_at = $arrivesAt->copy()->addSeconds($returnTravel);
                $pMarch->save();
            }

            $p->status = RallyParticipant::STATUS_RETURNING;
            $p->save();
        }

        $rally->status = Rally::STATUS_RESOLVED;
        $rally->resolved_at = $arrivesAt;
        $rally->battle_report_id = $report->id;
        $rally->save();
    }

    /**
     * @param  Collection<int, RallyParticipant>  $participants
     * @param  Collection<int, March>  $lockedMarches
     * @param  Collection<int, City>  $lockedCities
     */
    private function resolveBigRaiderCampRally(
        Rally $rally,
        Collection $participants,
        Collection $lockedMarches,
        Collection $lockedCities,
    ): void {
        $arrivesAt = $rally->arrives_at->copy();

        // Point 3: If all participants deleted their accounts after launch, finish cleanly with no battle and no report.
        $hasLivingParticipant = $participants->contains(
            fn (RallyParticipant $p) => $p->city_id !== null && $lockedCities->has($p->city_id),
        );
        if (! $hasLivingParticipant) {
            foreach ($participants as $p) {
                $p->status = RallyParticipant::STATUS_DONE;
                $p->save();
            }
            $rally->status = Rally::STATUS_RESOLVED;
            $rally->cancel_reason = 'no_participants_remaining';
            $rally->resolved_at = $arrivesAt;
            $rally->save();

            return;
        }

        $tile = $rally->target_tile_id !== null
            ? MapTile::query()->lockForUpdate()->find($rally->target_tile_id)
            : null;

        // Rule 20: If Big Raider Camp disappeared before arrival -> refund energy ONCE & return armies.
        if ($tile === null || $tile->type !== MapTile::TYPE_BIG_RAIDER_CAMP) {
            $this->returnAllParticipantsWithoutBattle($rally, $participants, $lockedMarches, $lockedCities, $arrivesAt, refundEnergy: true);
            $rally->status = Rally::STATUS_RESOLVED;
            $rally->cancel_reason = 'target_disappeared';
            $rally->resolved_at = $arrivesAt;
            $rally->save();

            return;
        }

        $campCfg = GameConfig::rallyConfig()['big_raider_camp'];
        $lvl = max((int) $campCfg['min_level'], min((int) $campCfg['max_level'], (int) $tile->level));
        $campTotal = (int) $campCfg['troops_per_level'] * $lvl;
        $campTier = min(5, max(1, $lvl));

        $inf = (int) round($campTotal * 0.40);
        $arc = (int) round($campTotal * 0.30);
        $cav = max(1, $campTotal - $inf - $arc);
        $campTroops = [
            ['type' => 'infantry', 'tier' => $campTier, 'count' => $inf],
            ['type' => 'archer', 'tier' => $campTier, 'count' => $arc],
            ['type' => 'cavalry', 'tier' => $campTier, 'count' => $cav],
        ];

        $leaderCity = $rally->leader_city_id !== null ? $lockedCities->get($rally->leader_city_id) : null;
        if ($leaderCity !== null) {
            $this->resources->syncHungry($leaderCity);
        }

        $combinedAtkTroops = [];
        $atkOwnerContributions = [];
        $unlimitedBeds = [];

        foreach ($participants as $p) {
            $ownerKey = "participant:{$p->id}";
            $pCityId = (int) ($p->city_id ?? 0);
            $pTroops = $this->marches->normalizeTroops($p->troops ?? []);
            foreach ($pTroops as $st) {
                $combinedAtkTroops[] = $st;
            }
            $atkOwnerContributions[$ownerKey] = [
                'city_id' => $pCityId,
                'stacks' => $this->marches->stackCountMap($pTroops),
            ];
            $unlimitedBeds[$pCityId] = PHP_INT_MAX;
        }
        $combinedAtkTroops = $this->marches->normalizeTroops($combinedAtkTroops);

        $atkBonuses = $leaderCity !== null
            ? $this->bonuses->all($leaderCity, $rally->hero_id !== null ? ['hero_id' => (int) $rally->hero_id] : [])
            : ($rally->leader_bonuses_snapshot ?? []);
        $atkHungry = $leaderCity !== null ? (bool) $leaderCity->hungry : (bool) $rally->leader_hungry_snapshot;
        $battleCfg = GameConfig::battleConfig();

        // Rule 13: Against Big Raider Camp, ALL losses are wounded (0 dead).
        $res = BattleSimulator::run(
            [
                'troops' => $combinedAtkTroops,
                'formation' => $rally->formation,
                'bonuses' => $atkBonuses,
                'hungry' => $atkHungry,
                'hospital_free' => PHP_INT_MAX,
            ],
            [
                'troops' => $campTroops,
                'formation' => 'balanced',
            ],
            $battleCfg,
            mode: 'pve',
            seed: $this->battleSeed,
        );

        $atkAllocated = ReinforcementSplitter::split(
            $res['attacker']['stacks'],
            $atkOwnerContributions,
            $unlimitedBeds,
            0.0,
        );

        $victory = $res['winner'] === 'attacker';
        if ($victory) {
            // Rule 19: Big Raider Camp disappears when defeated.
            $tile->delete();
        }

        $rewardDef = $campCfg['rewards_by_level'][$lvl] ?? ['resources' => [], 'xp' => 0, 'materials' => [], 'gems' => []];
        $dailyCap = (int) ($campCfg['daily_reward_cap'] ?? 5);

        $reasons = BattleSummary::reasons(
            $res['attacker'],
            $res['defender'],
            [
                'winner' => $res['winner'],
                'attacker_hero_key' => $rally->hero_key,
                'attacker_hungry' => $atkHungry,
            ],
            $battleCfg,
            GameConfig::mailConfig()['reason_thresholds'] ?? [],
        );

        $reportAttackerCityId = $rally->leader_city_id
            ?? $participants->first(fn (RallyParticipant $p) => $p->city_id !== null)?->city_id;

        $report = BattleReport::query()->create([
            'attacker_city_id' => $reportAttackerCityId,
            'defender_city_id' => null,
            'mode' => 'pve',
            'target_label' => 'big_raider_camp',
            'seed' => $res['seed'],
            'winner' => $res['winner'],
            'input' => ['formation' => $rally->formation, 'hero_id' => $rally->hero_id, 'rally_id' => $rally->id, 'troops' => $combinedAtkTroops],
            'result' => [
                'attacker' => $res['attacker'],
                'defender' => $res['defender'],
                'loot' => [],
                'attacker_hero_key' => $rally->hero_key,
                'reasons' => $reasons,
            ],
            'round_log' => $res['round_log'],
        ]);
        app(BattleRecordService::class)->recordRally($report, $participants->pluck('city_id'));

        $mailMeta = [
            'rally_id' => $rally->id,
            'opponent' => 'big_raider_camp',
            'attacker_name' => $rally->leader_name,
            'defender_name' => 'big_raider_camp',
            'attacker_coords' => ['x' => $rally->leader_x, 'y' => $rally->leader_y],
            'defender_coords' => ['x' => $rally->target_x, 'y' => $rally->target_y],
            'attacker_hero_key' => $rally->hero_key,
        ];
        $mailService = app(MailService::class);

        foreach ($participants as $p) {
            $pKey = "participant:{$p->id}";
            $pStacks = $atkAllocated[$pKey] ?? [];
            $pCity = $p->city_id !== null ? $lockedCities->get($p->city_id) : null;
            $pMarch = $p->march_id !== null ? $lockedMarches->get($p->march_id) : null;

            if ($pCity === null) {
                $p->status = RallyParticipant::STATUS_DONE;
                $p->save();

                continue;
            }

            $pLoot = ['resources' => [], 'materials' => [], 'gems' => [], 'items' => [], 'xp' => 0];
            $rewardCapped = false;

            if ($victory) {
                $tz = $pCity->kingdom?->timezone ?? GameConfig::map()['timezone'];
                $day = $arrivesAt->copy()->timezone($tz)->format('Y-m-d');
                $dailyRow = RallyDailyReward::query()->lockForUpdate()->firstOrCreate(
                    ['city_id' => $pCity->id, 'day' => $day],
                    ['count' => 0],
                );
                if ((int) $dailyRow->count < $dailyCap) {
                    $dailyRow->count += 1;
                    $dailyRow->save();
                    $pLoot = [
                        'resources' => $rewardDef['resources'] ?? [],
                        'materials' => $rewardDef['materials'] ?? [],
                        'gems' => $rewardDef['gems'] ?? [],
                        'items' => $rewardDef['items'] ?? [],
                        'xp' => (int) ($rewardDef['xp'] ?? 0),
                    ];
                } else {
                    $rewardCapped = true;
                }
            }

            $mailService->sendBattleMail($pCity, $report, 'attacker', array_merge($mailMeta, [
                'rally_participant' => [
                    'rally_id' => $rally->id,
                    'initial_total' => array_sum(array_column($pStacks, 'initial')),
                    'remaining_total' => array_sum(array_column($pStacks, 'remaining')),
                    'wounded_total' => array_sum(array_column($pStacks, 'wounded')),
                    'dead_total' => array_sum(array_column($pStacks, 'dead')),
                    'stacks' => $pStacks,
                    'loot' => $pLoot['resources'],
                    'materials' => $pLoot['materials'],
                    'gems' => $pLoot['gems'],
                    'items' => $pLoot['items'],
                    'xp' => (int) $pLoot['xp'],
                    'reward_capped' => $rewardCapped,
                ],
            ]));

            $returningTroops = array_map(fn ($s) => [
                'type' => $s['type'],
                'tier' => (int) $s['tier'],
                'count' => (int) $s['remaining'],
                'wounded' => (int) $s['wounded'],
            ], $pStacks);

            $returnTravel = $this->marches->travelSeconds($rally->target_x, $rally->target_y, $pCity->x, $pCity->y, $returningTroops);
            if ($pMarch !== null) {
                $pMarch->troops = $returningTroops;
                $pMarch->loot = $pLoot;
                $pMarch->battle_report_id = $report->id;
                $pMarch->from_x = $rally->target_x;
                $pMarch->from_y = $rally->target_y;
                $pMarch->to_x = $pCity->x;
                $pMarch->to_y = $pCity->y;
                $pMarch->status = March::STATUS_RETURNING;
                $pMarch->returns_at = $arrivesAt->copy()->addSeconds($returnTravel);
                $pMarch->save();
            }

            $p->status = RallyParticipant::STATUS_RETURNING;
            $p->save();
        }

        $rally->status = Rally::STATUS_RESOLVED;
        $rally->resolved_at = $arrivesAt;
        $rally->battle_report_id = $report->id;
        $rally->save();
    }

    private function cancelRallyInternal(int $rallyId, string $reason): bool
    {
        return DB::transaction(function () use ($rallyId, $reason) {
            // Strict lock order: Rally -> Marches (by id ASC) -> Cities (by id ASC).
            $rally = Rally::query()->lockForUpdate()->find($rallyId);
            if ($rally === null || $rally->status !== Rally::STATUS_GATHERING) {
                return false;
            }

            $participants = RallyParticipant::query()
                ->where('rally_id', $rally->id)
                ->whereIn('status', RallyParticipant::ACTIVE_GATHERING_STATUSES)
                ->orderBy('id')
                ->get();

            $marchIds = $participants->pluck('march_id')->filter()->sort()->values()->all();
            $lockedMarches = $marchIds !== []
                ? March::query()->whereIn('id', $marchIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            $cityIds = $participants->pluck('city_id')->filter()->unique()->sort()->values()->all();
            $lockedCities = $cityIds !== []
                ? City::query()->whereIn('id', $cityIds)->orderBy('id')->lockForUpdate()->get()->keyBy('id')
                : collect();

            $now = now();
            foreach ($participants as $p) {
                $pCity = $p->city_id !== null ? $lockedCities->get($p->city_id) : null;
                $pMarch = $p->march_id !== null ? $lockedMarches->get($p->march_id) : null;
                if ($pCity !== null) {
                    $this->refundEnergyOnce($p, $pCity, $now);
                    $this->returnParticipantMarch($p, $pMarch, $pCity, $now, RallyParticipant::STATUS_DONE, immediateIfLeader: true);
                } else {
                    $p->status = RallyParticipant::STATUS_DONE;
                    $p->save();
                }
            }

            $rally->status = Rally::STATUS_CANCELLED;
            $rally->cancel_reason = $reason;
            $rally->resolved_at = $now;
            $rally->save();

            return true;
        });
    }

    /**
     * @param  Collection<int, RallyParticipant>  $participants
     * @param  Collection<int, March>  $lockedMarches
     * @param  Collection<int, City>  $lockedCities
     */
    private function returnAllParticipantsWithoutBattle(
        Rally $rally,
        Collection $participants,
        Collection $lockedMarches,
        Collection $lockedCities,
        Carbon $arrivesAt,
        bool $refundEnergy,
    ): void {
        foreach ($participants as $p) {
            $pCity = $p->city_id !== null ? $lockedCities->get($p->city_id) : null;
            $pMarch = $p->march_id !== null ? $lockedMarches->get($p->march_id) : null;

            if ($pCity === null) {
                $p->status = RallyParticipant::STATUS_DONE;
                $p->save();

                continue;
            }

            if ($refundEnergy) {
                $this->refundEnergyOnce($p, $pCity, $arrivesAt);
            }

            $returnTravel = $this->marches->travelSeconds($rally->target_x, $rally->target_y, $pCity->x, $pCity->y, $p->troops ?? []);
            if ($pMarch !== null) {
                $pMarch->from_x = $rally->target_x;
                $pMarch->from_y = $rally->target_y;
                $pMarch->to_x = $pCity->x;
                $pMarch->to_y = $pCity->y;
                $pMarch->status = March::STATUS_RETURNING;
                $pMarch->returns_at = $arrivesAt->copy()->addSeconds($returnTravel);
                $pMarch->save();
            }

            $p->status = RallyParticipant::STATUS_RETURNING;
            $p->save();
        }
    }

    /**
     * Rule 2: Refund energy ONCE and ONLY ONCE per participant (guarded by energy_refunded_at under Rally lock).
     */
    private function refundEnergyOnce(RallyParticipant $participant, City $city, Carbon $now): bool
    {
        if ((int) $participant->energy_spent <= 0 || $participant->energy_refunded_at !== null) {
            return false;
        }

        $participant->energy_refunded_at = $now;
        $participant->save();

        $this->emir->refundEnergy($city, (int) $participant->energy_spent, $now);

        return true;
    }

    private function returnParticipantMarch(
        RallyParticipant $participant,
        ?March $march,
        City $city,
        Carbon $now,
        string $newParticipantStatus,
        bool $immediateIfLeader = false,
    ): void {
        $wasArrived = $participant->status === RallyParticipant::STATUS_ARRIVED;
        $participant->status = $newParticipantStatus;
        $participant->save();

        if ($immediateIfLeader && $participant->is_leader) {
            foreach ($participant->troops ?? [] as $stack) {
                $count = (int) ($stack['count'] ?? 0);
                if ($count <= 0) {
                    continue;
                }
                $row = Troop::query()->firstOrCreate(
                    ['city_id' => $city->id, 'type' => $stack['type'], 'tier' => (int) $stack['tier']],
                    ['count' => 0, 'wounded' => 0],
                );
                $row->count += $count;
                $row->save();
            }
            if ($march !== null) {
                $march->status = March::STATUS_DONE;
                $march->returns_at = $now;
                $march->save();
            }
            $this->emir->syncCityPower($city);
            $this->resources->recalculate($city);

            return;
        }

        if ($march !== null && in_array($march->status, [March::STATUS_MARCHING, March::STATUS_RALLY_WAITING], true)) {
            $returnSeconds = $wasArrived
                ? max(1, (int) $march->departs_at->diffInSeconds($march->arrives_at))
                : max(1, (int) $march->departs_at->diffInSeconds($now, false));

            $march->status = March::STATUS_RETURNING;
            $march->returns_at = $now->copy()->addSeconds($returnSeconds);
            $march->save();
        }

        $this->emir->syncCityPower($city);
        $this->resources->recalculate($city);
    }

    /** @param list<array{type: string, tier: int, count: int}> $normalized */
    private function deductTroopsFromCity(City $city, array $normalized): void
    {
        foreach ($normalized as $stack) {
            $row = Troop::query()
                ->where('city_id', $city->id)
                ->where('type', $stack['type'])
                ->where('tier', $stack['tier'])
                ->lockForUpdate()
                ->first();
            if ($row === null || $row->count < $stack['count']) {
                throw new GameRuleViolation('not_enough_troops', "Not enough {$stack['type']} T{$stack['tier']}.");
            }
            $row->count -= $stack['count'];
            $row->save();
        }
    }

    /**
     * Rebuild side stacks and totals from post-split owner allocations.
     *
     * @param  array<string, mixed>  $side
     * @param  array<string, list<array{type: string, tier: int, initial: int, remaining: int, wounded: int, dead: int}>>  $allocated
     */
    private function rebuildSideSummaryFromSplit(array &$side, array $allocated, bool $excludeSiege): void
    {
        $aggByKey = [];
        foreach ($side['stacks'] ?? [] as $simStack) {
            $k = "{$simStack['type']}:{$simStack['tier']}";
            $aggByKey[$k] = [
                'type' => (string) $simStack['type'],
                'tier' => (int) $simStack['tier'],
                'initial' => 0,
                'remaining' => 0,
                'wounded' => 0,
                'dead' => 0,
            ];
        }
        foreach ($allocated as $ownerStacks) {
            foreach ($ownerStacks as $st) {
                $k = "{$st['type']}:{$st['tier']}";
                if (! isset($aggByKey[$k])) {
                    $aggByKey[$k] = [
                        'type' => (string) $st['type'],
                        'tier' => (int) $st['tier'],
                        'initial' => 0,
                        'remaining' => 0,
                        'wounded' => 0,
                        'dead' => 0,
                    ];
                }
                $aggByKey[$k]['initial'] += (int) $st['initial'];
                $aggByKey[$k]['remaining'] += (int) $st['remaining'];
                $aggByKey[$k]['wounded'] += (int) $st['wounded'];
                $aggByKey[$k]['dead'] += (int) $st['dead'];
            }
        }

        $postStacks = array_values($aggByKey);
        $wounded = 0;
        $dead = 0;
        $remaining = 0;
        $remainingPower = 0.0;

        foreach ($postStacks as $st) {
            $wounded += $st['wounded'];
            $dead += $st['dead'];
            if (! ($excludeSiege && $st['type'] === 'siege')) {
                $remaining += $st['remaining'];
                $remainingPower += $st['remaining'] * (float) (2 ** ($st['tier'] - 1));
            }
        }

        $side['stacks'] = $postStacks;
        $side['wounded_total'] = $wounded;
        $side['dead_total'] = $dead;
        $side['remaining_total'] = $remaining;
        $side['remaining_power'] = (int) round($remainingPower);
    }
}
