<?php

namespace App\Http\Resources;

use App\Game\Config\GameConfig;
use App\Game\Services\AllianceService;
use App\Game\Services\BonusResolver;
use App\Game\Services\BuildingService;
use App\Game\Services\EmirService;
use App\Game\Services\EmirSkillService;
use App\Game\Services\EventService;
use App\Game\Services\ForgeService;
use App\Game\Services\HeroService;
use App\Game\Services\MailService;
use App\Game\Services\MarchService;
use App\Game\Services\PetHuntService;
use App\Game\Services\RallyService;
use App\Game\Services\ResearchService;
use App\Game\Services\ResourceService;
use App\Game\Services\ShieldService;
use App\Game\Services\TroopService;
use App\Game\Services\TutorialService;
use App\Models\City;
use App\Models\March;
use App\Models\Rally;
use App\Models\TimedAction;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * The city screen payload. Resource amounts are the live values at `server_time`;
 * the app keeps counting up locally from `rate_per_hour` until it refreshes.
 *
 * @mixin City
 */
class CityResource extends JsonResource
{
    /**
     * One payload build: the bonuses are read once here instead of once per building, per catalog
     * entry and per research node. Nothing inside a payload build writes, so the answer cannot go
     * stale within it, and the scope is closed before the response leaves.
     *
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        BonusResolver::beginScope();

        try {
            return $this->payload($request);
        } finally {
            BonusResolver::endScope();
        }
    }

    /** @return array<string, mixed> */
    private function payload(Request $request): array
    {
        $service = app(ResourceService::class);
        $builder = app(BuildingService::class);
        $troopService = app(TroopService::class);
        $researchService = app(ResearchService::class);
        $heroService = app(HeroService::class);
        $emirService = app(EmirService::class);
        $emirSkillService = app(EmirSkillService::class);
        $forgeService = app(ForgeService::class);
        $marchService = app(MarchService::class);
        // An army waiting at the leader's city keeps its own arrival time; the app counts down to the launch.
        $waitingRallyIds = $this->marches
            ->where('status', March::STATUS_RALLY_WAITING)
            ->pluck('rally_id')
            ->filter()
            ->unique();
        $rallyLaunches = $waitingRallyIds->isEmpty()
            ? collect()
            : Rally::query()->whereIn('id', $waitingRallyIds)->get(['id', 'launches_at'])->pluck('launches_at', 'id');
        $petHuntService = app(PetHuntService::class);
        $tutorialService = app(TutorialService::class);
        $gemsCfg = GameConfig::gemsConfig();
        $skillsCfg = GameConfig::emirSkillsConfig();
        $skillLevels = $emirSkillService->levelsOf($this->resource);
        $cooldowns = $this->emirSkillCooldowns->keyBy('skill_key');
        $bonusResolver = app(BonusResolver::class);
        $now = now();
        $researchLevels = $researchService->levelsOf($this->resource);
        $activeBonuses = $bonusResolver->all($this->resource);
        $ownedHeroes = $this->heroes->keyBy('hero_key');
        $recruitState = $this->heroRecruitState;
        $emir = $this->emir ?? $emirService->ensureEmir($this->resource);

        $resources = [];
        foreach ($service->current($this->resource, $now) as $type => $row) {
            $resources[] = [
                'type' => $type,
                'amount' => (int) floor($row['amount']),
                'rate_per_hour' => round($row['rate_per_hour'], 2),
                'capacity' => $row['capacity'],
            ];
        }

        return [
            'id' => $this->id,
            'name' => $this->name,
            'x' => $this->x,
            'y' => $this->y,
            'palace_level' => $this->palace_level,
            'power' => $this->power,
            'hungry' => $this->hungry,
            // Night 3 / stage 3: the unread private messages, so the badge needs no polling.
            'social_unread' => (int) \App\Models\PrivateMessage::query()
                ->where('recipient_city_id', $this->id)
                ->whereNull('read_at')
                ->count(),
            'shield_until' => $this->shield_until?->toIso8601String(),
            'shield' => app(ShieldService::class)->present($this->resource, $now),
            'equipped_title' => $this->equipped_title,
            'kingdom' => [
                'id' => $this->kingdom->id,
                'name' => $this->kingdom->name,
                'timezone' => $this->kingdom->timezone,
            ],
            'resources' => $resources,
            'warehouse' => $service->warehouseSummary($this->resource),
            'buildings' => $this->buildings
                ->sortBy([['plot', 'asc'], ['type', 'asc']])
                ->values()
                ->map(fn ($b) => [
                    'id' => $b->id,
                    'type' => $b->type,
                    'plot' => $b->plot === 0 ? null : $b->plot,
                    'level' => $b->level,
                    'max_level' => GameConfig::building($b->type)['max'],
                    'production_per_hour' => round($service->productionOf($b, $this->resource, $activeBonuses), 2),
                    'next' => $builder->nextLevel($b, $this->resource, $activeBonuses),
                    'demolish' => $builder->demolishInfo($b, $this->resource, $activeBonuses),
                ]),
            'actions' => $builder->pendingActions($this->resource)->map(fn (TimedAction $a) => [
                'id' => $a->id,
                'type' => $a->type,
                'building_id' => $a->payload['building_id'] ?? null,
                'building_type' => $a->payload['building_type'] ?? null,
                'to_level' => $a->payload['to_level'] ?? null,
                'started_at' => $a->started_at->toIso8601String(),
                'finishes_at' => $a->finishes_at->toIso8601String(),
            ])->values(),
            'plots' => collect(GameConfig::plots())->map(fn (int $opensAt, int $plot) => [
                'plot' => $plot,
                'opens_at_palace' => $opensAt,
                'only_type' => GameConfig::plotReservedFor($plot),
                'building_id' => $this->buildings->firstWhere('plot', $plot)?->id,
            ])->values(),
            'catalog' => collect(GameConfig::buildingTypes())->map(fn (string $type) => [
                'type' => $type,
                'max_level' => GameConfig::building($type)['max'],
                'unlock_palace' => GameConfig::building($type)['unlock'],
                'on_plot' => in_array($type, GameConfig::plotTypes(), true),
                'build_cost' => $builder->costFor($type, 1),
                'build_base_seconds' => $builder->secondsFor($type, 1),
                'build_seconds' => $builder->secondsFor($type, 1, $this->resource, $activeBonuses),
            ])->values(),
            'gold' => (int) ($this->user?->wallet?->gold ?? 0),
            'troops' => $this->troops
                ->sortBy([['type', 'asc'], ['tier', 'asc']])
                ->values()
                ->map(fn ($t) => [
                    'type' => $t->type,
                    'tier' => $t->tier,
                    'count' => $t->count,
                    'wounded' => $t->wounded,
                ]),
            'army' => (function () use ($troopService, $marchService, $bonusResolver) {
                $campLevels = $troopService->campLevels($this->resource);
                $batchCaps = [];
                $campSpeedBonuses = [];
                $trainingSpeedByType = [];
                foreach ($campLevels as $t => $lvl) {
                    $batchCaps[$t] = GameConfig::trainingBatchCap($lvl);
                    $campSpeedBonuses[$t] = round($lvl * GameConfig::campTrainingSpeedPerLevel(), 4);
                    $trainingSpeedByType[$t] = $bonusResolver->forStat($this->resource, 'training_speed', ['troop_type' => $t]);
                }
                $battleCfg = GameConfig::battleConfig();
                $baseLoad = (float) (GameConfig::map()['march']['base_load_per_troop'] ?? 2.5);

                return [
                    'upkeep_per_hour' => round($troopService->upkeepPerHour($this->resource), 2),
                    'batch_cap' => GameConfig::trainingBatchCap($troopService->barracksLevel($this->resource)),
                    'camp_levels' => $campLevels,
                    'batch_caps' => $batchCaps,
                    'camp_speed_bonuses' => $campSpeedBonuses,
                    'training_speed_by_type' => $trainingSpeedByType,
                    'hospital_cap' => $troopService->hospitalCapacity($this->resource),
                    'hospital_level' => $troopService->hospitalLevel($this->resource),
                    'barracks_level' => $troopService->barracksLevel($this->resource),
                    'drill_ground_level' => $marchService->drillGroundLevel($this->resource),
                    'march_cap' => $marchService->marchCap($this->resource),
                    'defense_line_cap' => $marchService->defenseLineCap($this->resource),
                    'train_actions' => $troopService->pendingActions($this->resource, TroopService::TRAIN_ACTION)->map(fn (TimedAction $a) => [
                        'id' => $a->id,
                        'type' => $a->type,
                        'troop_type' => $a->payload['troop_type'] ?? null,
                        'tier' => $a->payload['tier'] ?? null,
                        'count' => $a->payload['count'] ?? null,
                        'started_at' => $a->started_at->toIso8601String(),
                        'finishes_at' => $a->finishes_at->toIso8601String(),
                    ])->values(),
                    'upgrade_actions' => $troopService->pendingActions($this->resource, TroopService::UPGRADE_ACTION)->map(fn (TimedAction $a) => [
                        'id' => $a->id,
                        'type' => $a->type,
                        'troop_type' => $a->payload['troop_type'] ?? null,
                        'from_tier' => $a->payload['from_tier'] ?? null,
                        'to_tier' => $a->payload['to_tier'] ?? null,
                        'tier' => $a->payload['to_tier'] ?? ($a->payload['tier'] ?? null),
                        'count' => $a->payload['count'] ?? null,
                        'started_at' => $a->started_at->toIso8601String(),
                        'finishes_at' => $a->finishes_at->toIso8601String(),
                    ])->values(),
                    'heal_actions' => $troopService->pendingActions($this->resource, TroopService::HEAL_ACTION)->map(fn (TimedAction $a) => [
                        'id' => $a->id,
                        'type' => $a->type,
                        'troop_type' => $a->payload['troop_type'] ?? null,
                        'tier' => $a->payload['tier'] ?? null,
                        'count' => $a->payload['count'] ?? null,
                        'started_at' => $a->started_at->toIso8601String(),
                        'finishes_at' => $a->finishes_at->toIso8601String(),
                    ])->values(),
                    'types' => collect(GameConfig::troopTypes())->map(function (string $type) use ($battleCfg) {
                        $def = GameConfig::troop($type);

                        return [
                            'type' => $type,
                            'camp' => $def['camp'] ?? 'infantry_camp',
                            'beats' => $def['beats'],
                            'weak_to' => $def['weak_to'],
                            'is_machine' => (bool) ($def['is_machine'] ?? false),
                            'base_cost' => $def['base_cost'],
                            'repair_cost_base' => $def['repair_cost_base'] ?? $def['base_cost'],
                            'upkeep_mult' => (float) ($def['upkeep_mult'] ?? 1.0),
                            'load_mult' => (float) ($def['load_mult'] ?? 1.0),
                            'base_stats' => $battleCfg['unit_stats'][$type] ?? ['attack' => 0, 'defense' => 0, 'hp' => 0],
                            'requires_research' => (object) ($def['requires_research'] ?? []),
                            'tier_names' => (object) ($def['tier_names'] ?? []),
                        ];
                    })->values(),
                    'tiers' => collect(GameConfig::troopTiers())->map(fn (array $tier, int $level) => [
                        'tier' => $level,
                        'camp_level' => (int) ($tier['camp_level'] ?? $tier['barracks'] ?? 1),
                        'barracks' => (int) ($tier['camp_level'] ?? $tier['barracks'] ?? 1),
                        'cost_mult' => $tier['cost_mult'],
                        'seconds' => $tier['seconds'],
                        'power' => (float) (GameConfig::powerConfig()['troop_tier_power'][$level] ?? $tier['power']),
                        'upkeep' => $tier['upkeep'],
                        'stat_mult' => (float) ($battleCfg['tier_stat_mult'][$level] ?? 1.0),
                        'load' => $baseLoad,
                    ])->values(),
                    'heal_cost_factor' => GameConfig::healCostFactor(),
                    'heal_time_factor' => GameConfig::healTimeFactor(),
                    'upgrade_time_factor' => GameConfig::troopUpgradeTimeFactor(),
                ];
            })(),
            'research' => [
                'house_level' => $researchService->houseLevel($this->resource),
                'queues' => GameConfig::researchQueues(),
                'actions' => $researchService->pendingActions($this->resource)->map(fn (TimedAction $a) => [
                    'id' => $a->id,
                    'type' => $a->type,
                    'tech_key' => $a->payload['tech_key'] ?? null,
                    'to_level' => $a->payload['to_level'] ?? null,
                    'started_at' => $a->started_at->toIso8601String(),
                    'finishes_at' => $a->finishes_at->toIso8601String(),
                ])->values(),
                'techs' => collect(GameConfig::researchTechs())->map(fn (array $def, string $key) => [
                    'key' => $key,
                    'branch' => $def['branch'],
                    'level' => $researchLevels[$key] ?? 0,
                    'max_level' => (int) $def['max'],
                    'house_level' => (int) $def['house_level'],
                    'requires' => (object) ($def['requires'] ?? []),
                    'effects' => (object) ($def['effects'] ?? []),
                    'x' => (int) ($def['x'] ?? 0),
                    'y' => (int) ($def['y'] ?? 0),
                    'next' => $researchService->nextLevel($this->resource, $key, $researchLevels, $activeBonuses),
                ])->values(),
            ],
            'bonuses' => (object) $activeBonuses,
            'heroes' => [
                'hall_level' => $heroService->hallLevel($this->resource),
                'level_cap' => $heroService->levelCap($this->resource),
                'recruit' => [
                    'advanced_pity' => (int) ($recruitState?->advanced_pity ?? 0),
                    'pity_threshold' => (int) (GameConfig::heroBanner('advanced')['pity_threshold'] ?? 40),
                    'summon_seals' => $recruitState !== null
                        ? (int) $recruitState->summon_seals
                        : (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                    'universal_shards' => $recruitState !== null
                        ? (int) $recruitState->universal_shards
                        : (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                    'legendary_universal_weekly_cap' => (int) (GameConfig::heroesConfig()['legendary_universal_weekly_cap'] ?? 10),
                    'legendary_universal_weekly_used' => $recruitState !== null
                        ? $heroService->legendaryUniversalWeeklyUsed($this->resource, $recruitState)
                        : 0,
                    'hero_of_the_month' => $heroService->heroOfTheMonth(),
                    'free_basic_at' => $recruitState?->free_basic_at?->toIso8601String(),
                    'free_advanced_at' => $recruitState?->free_advanced_at?->toIso8601String(),
                    'banners' => collect(GameConfig::heroBanners())->map(fn (array $b, string $key) => [
                        'key' => $key,
                        'seal_cost' => (int) $b['seal_cost'],
                        'free_cooldown_hours' => (int) $b['free_cooldown_hours'],
                        'odds' => GameConfig::oddsToPercent($b['odds']),
                    ])->values(),
                ],
                'roster' => collect(GameConfig::heroRoster())->map(function (array $def, string $key) use ($ownedHeroes, $heroService) {
                    $row = $ownedHeroes->get($key);
                    $recruited = (bool) ($row?->recruited ?? false);
                    $level = $recruited ? (int) $row->level : 1;
                    $stars = $recruited ? (int) $row->stars : 1;
                    $shards = (int) ($row?->shards ?? 0);
                    $rarityCfg = GameConfig::heroRarity($def['rarity']);

                    return [
                        'id' => $row?->id,
                        'key' => $key,
                        'rarity' => $def['rarity'],
                        'troop_type' => $def['troop_type'] ?? ($def['scope'] === 'city' ? 'city' : 'infantry'),
                        'specialty' => $def['specialty'],
                        'scope' => $def['scope'],
                        'recruited' => $recruited,
                        'level' => $level,
                        'stars' => $stars,
                        'shards' => $shards,
                        'recruit_shards' => (int) $rarityCfg['recruit_shards'],
                        'next_star_shards' => $recruited ? $heroService->starUpCost($def['rarity'], $stars) : null,
                        'xp' => (int) ($row?->xp ?? 0),
                        'xp_needed' => $recruited ? $heroService->levelUpCost($level) : null,
                        'level_up_dinar' => $recruited ? $heroService->levelUpDinar($row) : null,
                        'stats' => $heroService->statsFor($key, $level, $stars),
                        'skills' => $heroService->skillsFor($key, $stars, $recruited),
                    ];
                })->values(),
            ],
            'emir' => [
                'level' => (int) $emir->level,
                'max_level' => (int) GameConfig::forgeConfig()['emir']['max_level'],
                'xp' => (int) $emir->xp,
                'xp_next' => $emirService->xpForNextLevel((int) $emir->level),
                'energy' => $emirService->liveEnergy($emir, $now),
                'max_energy' => (int) GameConfig::map()['energy']['max'],
                'stamina' => (int) $emir->stamina,
                'daily_chest_at' => $emir->daily_chest_at?->toIso8601String(),
                'starter_chest_claimed' => (bool) $emir->starter_chest_claimed,
                'chest_previews' => $emirService->chestPreviews(),
                'set_counts' => (object) $emirService->equippedSetCounts($this->resource),
                'items' => $this->emirItems->map(fn ($item) => [
                    'id' => $item->id,
                    'set_key' => $item->set_key,
                    'slot_type' => $item->slot_type,
                    'quality' => $item->quality,
                    'equipped_slot' => $item->equipped_slot,
                    'crafting_locked' => (bool) $item->crafting_locked,
                    'stats' => (object) $emirService->pieceStats($item->set_key, $item->slot_type, $item->quality),
                    'power' => (int) GameConfig::forgeQuality($item->quality)['power'],
                    'gems' => $item->gems->sortBy('socket')->values()->map(fn ($g) => [
                        'socket' => (int) $g->socket,
                        'gem_key' => $g->gem_key,
                        'grade' => (int) $g->grade,
                        'stat' => $gemsCfg['types'][$g->gem_key] ?? '',
                        'bonus' => (float) ($gemsCfg['grades'][$g->grade]['bonus'] ?? 0.0),
                    ]),
                ])->values(),
                'gems' => $this->gems
                    ->where('quantity', '>', 0)
                    ->values()
                    ->map(fn ($g) => [
                        'gem_key' => $g->gem_key,
                        'grade' => (int) $g->grade,
                        'quantity' => (int) $g->quantity,
                        'stat' => $gemsCfg['types'][$g->gem_key] ?? '',
                        'bonus' => (float) ($gemsCfg['grades'][$g->grade]['bonus'] ?? 0.0),
                    ]),
                'loadout_slots' => (int) $emir->loadout_slots,
                'loadout_max_slots' => (int) $gemsCfg['loadouts']['max_slots'],
                'loadout_unlock_gold' => (int) $gemsCfg['loadouts']['extra_slot_gold'],
                'loadouts' => $this->emirLoadouts->sortBy('slot_index')->values()->map(fn ($l) => [
                    'slot_index' => (int) $l->slot_index,
                    'name' => $l->name,
                    'slots' => (object) ($l->slots ?? []),
                ]),
                'skills' => [
                    'available_points' => $emirSkillService->availablePoints($this->resource),
                    'spent_points' => $emirSkillService->spentPoints($this->resource),
                    'reset_at' => $emir->skills_reset_at?->toIso8601String(),
                    'stage_requirements' => (object) $skillsCfg['stage_requirements'],
                    'nodes' => collect($skillsCfg['passive_nodes'])->map(fn (array $def, string $key) => [
                        'key' => $key,
                        'stage' => (int) $def['stage'],
                        'level' => $skillLevels[$key] ?? 0,
                        'max_level' => (int) $def['max'],
                        'stat' => $def['stat'],
                        'per_level' => (float) $def['per_level'],
                    ])->values(),
                    'active' => collect($skillsCfg['active_skills'])->map(function (array $def, string $key) use ($cooldowns) {
                        $cd = $cooldowns->get($key);

                        return [
                            'key' => $key,
                            'stage' => (int) $def['stage'],
                            'cooldown_hours' => (int) $def['cooldown_hours'],
                            'active_until' => $cd?->active_until?->toIso8601String(),
                            'ready_at' => $cd?->ready_at?->toIso8601String(),
                        ];
                    })->values(),
                ],
                'materials' => $this->materials
                    ->where('quantity', '>', 0)
                    ->values()
                    ->map(fn ($m) => [
                        'material_key' => $m->material_key,
                        'quality' => $m->quality,
                        'quantity' => (int) $m->quantity,
                    ]),
            ],
            'forge' => [
                'level' => $forgeService->forgeLevel($this->resource),
                'queues' => (int) GameConfig::forgeConfig()['queues'],
                'merge_ratio' => (int) GameConfig::forgeConfig()['merge_ratio'],
                'split_ratio' => (int) GameConfig::forgeConfig()['split_ratio'],
                'dismantle_return' => (float) GameConfig::forgeConfig()['dismantle_return'],
                'gem_merge_ratio' => (int) GameConfig::gemsConfig()['merge_ratio'],
                'actions' => $forgeService->pendingActions($this->resource)->map(fn (TimedAction $a) => [
                    'id' => $a->id,
                    'type' => $a->type,
                    'set_key' => $a->payload['set_key'] ?? null,
                    'slot_type' => $a->payload['slot_type'] ?? null,
                    'quality' => $a->payload['quality'] ?? null,
                    'started_at' => $a->started_at->toIso8601String(),
                    'finishes_at' => $a->finishes_at->toIso8601String(),
                ])->values(),
                'qualities' => collect(GameConfig::forgeQualities())->map(fn (array $q, string $key) => [
                    'key' => $key,
                    'rank' => (int) $q['rank'],
                    'emir_level' => (int) $q['emir_level'],
                    'enabled' => (bool) $q['enabled'],
                    'craft_seconds' => (int) $q['craft_seconds'],
                    'stone' => (int) $q['stone'],
                    'dinar' => (int) $q['dinar'],
                ])->values(),
                'sets' => collect(GameConfig::forgeSets())->map(fn (array $set, string $key) => [
                    'key' => $key,
                    'enemy' => $set['enemy'],
                    'recipe_materials' => (object) $set['recipe_materials'],
                    'set_bonuses' => collect($set['set_bonuses'])->mapWithKeys(
                        fn ($bonuses, $count) => [(string) $count => (object) $bonuses]
                    ),
                ])->values(),
            ],
            'marches' => $this->marches
                ->whereIn('status', March::ACTIVE_STATUSES)
                ->sortBy('arrives_at')
                ->values()
                ->map(fn (March $m) => [
                    'id' => $m->id,
                    'purpose' => $m->purpose,
                    'status' => $m->status,
                    'target_city_id' => $m->target_city_id,
                    'from_x' => $m->from_x,
                    'from_y' => $m->from_y,
                    'to_x' => $m->to_x,
                    'to_y' => $m->to_y,
                    'troops_count' => (int) array_sum(array_map(fn ($s) => (int) ($s['count'] ?? 0), $m->troops ?? [])),
                    'departs_at' => $m->departs_at->toIso8601String(),
                    'arrives_at' => $m->arrives_at->toIso8601String(),
                    'returns_at' => $m->returns_at?->toIso8601String(),
                    'battle_report_id' => $m->battle_report_id,
                    'rally_id' => $m->rally_id,
                    'rally_launches_at' => $m->status === March::STATUS_RALLY_WAITING
                        ? ($rallyLaunches[$m->rally_id] ?? null)?->toIso8601String()
                        : null,
                    'can_recall' => $m->purpose !== March::PURPOSE_RALLY && $m->status === March::STATUS_MARCHING && $now->lt($m->arrives_at),
                    'can_withdraw' => $m->purpose === March::PURPOSE_REINFORCE && $m->status === March::STATUS_GARRISONED,
                ]),
            'max_marches' => $marchService->maxMarches($this->resource),
            'incoming_attacks' => app(RallyService::class)->presentIncomingAttacksForCity($this->resource, $now),
            'alliance' => $this->allianceMember?->alliance === null ? null : [
                'id' => $this->allianceMember->alliance->id,
                'name' => $this->allianceMember->alliance->name,
                'tag' => $this->allianceMember->alliance->tag,
                'emblem' => $this->allianceMember->alliance->emblem,
                'rank' => (int) $this->allianceMember->rank,
                'honor_points' => (int) $this->allianceMember->honor_points,
            ],
            'pets' => $petHuntService->summaryForCity($this->resource, $now),
            'tutorial' => $tutorialService->present($this->resource, $now),
            'badges' => array_merge(
                app(EventService::class)->claimableCounts($this->resource, $now),
                app(AllianceService::class)->waitingCounts($this->resource),
                [
                    'mail_unread' => app(MailService::class)->unreadCount($this->resource, $now),
                    'starter_quests' => $tutorialService->starterClaimableCount($this->resource, $now),
                ],
            ),
            'rules' => [
                'builder_queues' => GameConfig::builderQueues((int) $this->palace_level),
                'second_builder_palace_level' => GameConfig::secondBuilderPalaceLevel(),
                'free_finish_seconds' => GameConfig::freeFinishSeconds(),
                'speedup_gold_per_minute' => GameConfig::speedupGoldPerMinute(),
                'shields' => GameConfig::map()['shields'],
                'pve_energy_cost' => (int) GameConfig::map()['energy']['pve_attack_cost'],
                'rally_durations_minutes' => array_values(GameConfig::rallyConfig()['durations_minutes']),
                'rally_max_participants' => (int) (GameConfig::rallyConfig()['max_participants'] ?? 10),
                'rally_min_participants' => (int) (GameConfig::rallyConfig()['min_participants'] ?? 2),
                'rally_camp_energy_cost' => (int) (GameConfig::rallyConfig()['big_raider_camp']['energy_cost'] ?? 10),
                'pvp_max_palace_gap' => (int) (GameConfig::map()['march']['pvp_max_palace_gap'] ?? 5),
            ],
            'server_time' => $now->toIso8601String(),
        ];
    }
}
