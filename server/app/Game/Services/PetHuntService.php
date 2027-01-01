<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\AntiCheatAuditLog;
use App\Models\City;
use App\Models\CityPetState;
use App\Models\HeroRecruitState;
use App\Models\HuntRun;
use App\Models\PlayerPet;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Milestone 11 — Pets & Daily Hunt (الحيوانات والصيد اليومي — CLAUDE.md §12 & §19c).
 *
 * Rules:
 * - Requires building `mews` (دار الصقور, unlocks at Palace Lv8).
 * - First pet (`saker_falcon`) unlocks for free once `mews` is built; others unlock via shards.
 * - Levels 1..60 via pet food; skills unlock at levels 10 / 30 / 60; only ONE pet active at a time.
 * - All pet bonuses flow through BonusResolver::petBonuses() under the `pets` cap (10%).
 * - Daily Hunt uses its own daily arrows counter resetting at 00:00 in kingdom TZ — NEVER Energy or Stamina.
 * - Hunt results are computed strictly on the server from `seed` + input timings (`tap_ms`).
 */
class PetHuntService
{
    public function __construct(
        private readonly GemService $gems,
    ) {}

    public function mewsLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'mews')->value('level') ?? 0);
    }

    public function requireMews(City $city): void
    {
        $min = (int) (GameConfig::petsConfig()['mews_required_level'] ?? 1);
        if ($this->mewsLevel($city) < $min) {
            throw new GameRuleViolation('mews_required', 'Build the Mews (دار الصقور) first to access Pets & Daily Hunt.');
        }
    }

    /** Current YYYY-MM-DD in the city's kingdom timezone. */
    public function kingdomDay(City $city, ?Carbon $now = null): string
    {
        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';

        return ($now ?? now())->copy()->setTimezone($tz)->format('Y-m-d');
    }

    /** Current ISO week YYYY-Www in the city's kingdom timezone. */
    public function kingdomWeek(City $city, ?Carbon $now = null): string
    {
        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';
        $local = ($now ?? now())->copy()->setTimezone($tz);

        return sprintf('%04d-W%02d', $local->isoWeekYear, $local->isoWeek);
    }

    public function dailyArrowsCap(): int
    {
        return (int) (GameConfig::petsConfig()['hunt']['daily_arrows'] ?? 20);
    }

    public function arrowsUsedToday(City $city, ?Carbon $now = null): int
    {
        $day = $this->kingdomDay($city, $now);

        return (int) HuntRun::query()
            ->where('city_id', $city->id)
            ->where('day', $day)
            ->where('status', HuntRun::STATUS_COMPLETED)
            ->sum('arrows_used');
    }

    public function arrowsRemaining(City $city, ?Carbon $now = null): int
    {
        return max(0, $this->dailyArrowsCap() - $this->arrowsUsedToday($city, $now));
    }

    /** Ensure wallet row exists and starter pet is unlocked once Mews is built. */
    public function ensureInitialized(City $city): CityPetState
    {
        $state = CityPetState::query()->firstOrCreate(
            ['city_id' => $city->id],
            ['pet_food' => 0, 'hunt_tokens' => 0, 'total_hunt_points' => 0, 'weekly_hunt_points' => 0],
        );

        $min = (int) (GameConfig::petsConfig()['mews_required_level'] ?? 1);
        if ($this->mewsLevel($city) >= $min) {
            $starterKey = (string) (GameConfig::petsConfig()['starting_free_pet'] ?? 'saker_falcon');
            $hasAnyActive = PlayerPet::query()
                ->where('city_id', $city->id)
                ->where('active', true)
                ->exists();

            $starterIsNew = false;
            $starter = PlayerPet::query()->firstOrCreate(
                ['city_id' => $city->id, 'pet_key' => $starterKey],
                ['unlocked' => true, 'level' => 1, 'shards' => 0, 'active' => ! $hasAnyActive],
            );

            if (! $starter->unlocked) {
                $starter->unlocked = true;
                if (! $hasAnyActive) {
                    $starter->active = true;
                }
                $starter->save();
                $starterIsNew = true;
            }

            if ($starterIsNew || $starter->wasRecentlyCreated) {
                app(CityPowerService::class)->sync($city);
            }
        }

        return $state;
    }

    public function foodCostForLevel(int $currentLevel): int
    {
        $cfg = GameConfig::petsConfig();
        $base = (int) ($cfg['food_cost_base'] ?? 10);
        $step = (int) ($cfg['food_cost_step'] ?? 5);

        return $base + max(0, $currentLevel - 1) * $step;
    }

    /**
     * Raw (uncapped) stat bonuses for the city's single active pet.
     * Wired into BonusResolver::petBonuses(), which strictly enforces the `pets` cap (10%).
     *
     * @return array<string, float>
     */
    public function petBonusesFor(City $city): array
    {
        $active = PlayerPet::query()
            ->where('city_id', $city->id)
            ->where('unlocked', true)
            ->where('active', true)
            ->first();

        if ($active === null) {
            return [];
        }

        return $this->bonusesOfPet($active->pet_key, (int) $active->level);
    }

    /** Whether the city's active pet reveals enemy formation when scouting. */
    public function revealsEnemyFormation(City $city): bool
    {
        $active = PlayerPet::query()
            ->where('city_id', $city->id)
            ->where('unlocked', true)
            ->where('active', true)
            ->first();

        if ($active === null) {
            return false;
        }

        $def = GameConfig::petsConfig()['pets'][$active->pet_key] ?? null;
        if ($def === null || ! isset($def['reveals_formation_level'])) {
            return false;
        }

        return (int) $active->level >= (int) $def['reveals_formation_level'];
    }

    /** @return array<string, float> */
    public function bonusesOfPet(string $petKey, int $level): array
    {
        $def = GameConfig::petsConfig()['pets'][$petKey] ?? null;
        if ($def === null || $level <= 0) {
            return [];
        }

        $bonuses = [];
        $stat = (string) $def['stat'];
        $bonuses[$stat] = round($level * (float) $def['per_level'], 4);

        foreach ($def['skills'] ?? [] as $unlockLevel => $skill) {
            if ($level >= (int) $unlockLevel) {
                $sStat = (string) $skill['stat'];
                $bonuses[$sStat] = round(($bonuses[$sStat] ?? 0.0) + (float) $skill['bonus'], 4);
            }
        }

        return $bonuses;
    }

    /** Displayed power of every unlocked pet. Levels are kept when a pet rests, so its power is too. */
    public function petPower(City $city): int
    {
        $weight = (float) GameConfig::powerConfig()['pet_weight'];

        return (int) round(PlayerPet::query()
            ->where('city_id', $city->id)
            ->where('unlocked', true)
            ->get()
            ->sum(fn (PlayerPet $pet) => $weight * $pet->level ** 3));
    }

    /** Unlock a locked pet using shards. */
    public function unlockPet(City $city, string $petKey): PlayerPet
    {
        $this->requireMews($city);
        $cfg = GameConfig::petsConfig();
        if (! isset($cfg['pets'][$petKey])) {
            throw new GameRuleViolation('unknown_pet', "Unknown pet [{$petKey}].");
        }

        $needed = (int) ($cfg['recruit_shards'] ?? 10);

        return DB::transaction(function () use ($city, $petKey, $needed) {
            $this->ensureInitialized($city);

            $pet = PlayerPet::query()
                ->where('city_id', $city->id)
                ->where('pet_key', $petKey)
                ->lockForUpdate()
                ->first();

            if ($pet !== null && $pet->unlocked) {
                throw new GameRuleViolation('already_unlocked', 'Pet is already unlocked.');
            }

            if ($pet === null || $pet->shards < $needed) {
                throw new GameRuleViolation('not_enough_shards', "Needs {$needed} shards to unlock this pet.");
            }

            $pet->shards -= $needed;
            $pet->unlocked = true;
            $pet->level = 1;
            $pet->save();
            app(CityPowerService::class)->sync($city);

            return $pet;
        });
    }

    /** Set one unlocked pet as the city's sole active pet. */
    public function activatePet(City $city, string $petKey): PlayerPet
    {
        $this->requireMews($city);
        $cfg = GameConfig::petsConfig();
        if (! isset($cfg['pets'][$petKey])) {
            throw new GameRuleViolation('unknown_pet', "Unknown pet [{$petKey}].");
        }

        return DB::transaction(function () use ($city, $petKey) {
            $this->ensureInitialized($city);

            $pet = PlayerPet::query()
                ->where('city_id', $city->id)
                ->where('pet_key', $petKey)
                ->lockForUpdate()
                ->first();

            if ($pet === null || ! $pet->unlocked) {
                throw new GameRuleViolation('pet_locked', 'Unlock this pet before activating it.');
            }

            PlayerPet::query()
                ->where('city_id', $city->id)
                ->where('id', '!=', $pet->id)
                ->update(['active' => false]);

            $pet->active = true;
            $pet->save();

            return $pet;
        });
    }

    /** Feed pet food to raise an unlocked pet by 1 level (up to max_level = 60). */
    public function feedPet(City $city, string $petKey): PlayerPet
    {
        $this->requireMews($city);
        $cfg = GameConfig::petsConfig();
        if (! isset($cfg['pets'][$petKey])) {
            throw new GameRuleViolation('unknown_pet', "Unknown pet [{$petKey}].");
        }

        $maxLevel = (int) ($cfg['max_level'] ?? 60);

        return DB::transaction(function () use ($city, $petKey, $maxLevel) {
            $this->ensureInitialized($city);

            $pet = PlayerPet::query()
                ->where('city_id', $city->id)
                ->where('pet_key', $petKey)
                ->lockForUpdate()
                ->first();

            if ($pet === null || ! $pet->unlocked) {
                throw new GameRuleViolation('pet_locked', 'Unlock this pet before feeding it.');
            }

            if ($pet->level >= $maxLevel) {
                throw new GameRuleViolation('pet_max_level', 'Pet is already at maximum level.');
            }

            $cost = $this->foodCostForLevel((int) $pet->level);
            $wallet = CityPetState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();

            if ($wallet->pet_food < $cost) {
                throw new GameRuleViolation('not_enough_pet_food', "Needs {$cost} pet food.");
            }

            $wallet->pet_food -= $cost;
            $wallet->save();

            $pet->level += 1;
            $pet->save();
            app(CityPowerService::class)->sync($city);

            return $pet;
        });
    }

    /**
     * Deterministic target schedule generated strictly from `$seed`.
     * Shared by startHunt() (to send timings to the client) and finishHunt() (to verify hits on server).
     *
     * @return list<array{index: int, animal: string, appear_ms: int, duration_ms: int, lane: int, points: int, rare: bool}>
     */
    public function generateTargets(int $seed, int $count): array
    {
        $huntCfg = GameConfig::petsConfig()['hunt'];
        $animals = $huntCfg['animals'];
        $weights = [];
        foreach ($animals as $key => $def) {
            $weights[(string) $key] = (int) $def['weight'];
        }
        GameConfig::assertProbabilityTable($weights, 'pets.hunt.animals');
        $totalWeight = array_sum($weights);

        $state = $seed & 0x7FFFFFFF;
        $nextInt = static function () use (&$state): int {
            // Pure Lehmer / LCG PRNG (deterministic across platforms, never touches global RNG).
            $state = (int) ((($state * 1103515245) + 12345) & 0x7FFFFFFF);

            return $state;
        };

        $targets = [];
        $cursorMs = 800;

        for ($i = 0; $i < $count; $i++) {
            $roll = $nextInt() % max(1, $totalWeight);
            $pickedKey = array_key_first($animals);
            $acc = 0;
            foreach ($animals as $key => $def) {
                $acc += (int) $def['weight'];
                if ($roll < $acc) {
                    $pickedKey = $key;
                    break;
                }
            }

            $def = $animals[$pickedKey];
            $duration = (int) $def['duration_ms'];
            $lane = $nextInt() % 3; // 3 horizontal lanes (0=top, 1=mid, 2=bottom)
            $gapMs = 500 + ($nextInt() % 700); // 500..1199 ms between spawns

            $targets[] = [
                'index' => $i,
                'animal' => (string) $pickedKey,
                'appear_ms' => $cursorMs,
                'duration_ms' => $duration,
                'lane' => $lane,
                'points' => (int) $def['points'],
                'rare' => (bool) ($def['rare'] ?? false),
            ];

            $cursorMs += $duration + $gapMs;
        }

        return $targets;
    }

    /**
     * Start a new Daily Hunt run. Returns the server-generated seed and target wave.
     * Consumes NO Energy and NO Stamina.
     *
     * @return array<string, mixed>
     */
    public function startHunt(City $city, ?Carbon $now = null): array
    {
        $this->requireMews($city);
        $this->ensureInitialized($city);

        $remaining = $this->arrowsRemaining($city, $now);
        if ($remaining <= 0) {
            throw new GameRuleViolation('no_arrows_left', 'No daily hunt arrows remaining today.');
        }

        $maxPerRun = (int) (GameConfig::petsConfig()['hunt']['max_targets_per_run'] ?? 10);
        $targetCount = min($remaining, $maxPerRun);
        $day = $this->kingdomDay($city, $now);
        $seed = random_int(100000, 2000000000);

        $run = HuntRun::query()->create([
            'city_id' => $city->id,
            'day' => $day,
            'seed' => $seed,
            'target_count' => $targetCount,
            'status' => HuntRun::STATUS_OPEN,
        ]);

        return [
            'run_id' => $run->id,
            'day' => $day,
            'seed' => $seed,
            'arrows_available' => $targetCount,
            'arrows_remaining_today' => $remaining,
            'targets' => $this->generateTargets($seed, $targetCount),
        ];
    }

    /**
     * Complete a Daily Hunt run by verifying every shot's `tap_ms` against the seeded targets on the server.
     * Client never submits points or rewards — only `shots: [{target_index, tap_ms}]`.
     *
     * @param  list<array{target_index: int, tap_ms: int}>  $shots
     * @return array<string, mixed>
     */
    public function finishHunt(City $city, int $runId, array $shots, ?Carbon $now = null): array
    {
        $this->requireMews($city);
        $huntCfg = GameConfig::petsConfig()['hunt'];
        $now ??= now();
        $day = $this->kingdomDay($city, $now);
        $week = $this->kingdomWeek($city, $now);

        return DB::transaction(function () use ($city, $runId, $shots, $huntCfg, $now, $day, $week) {
            $wallet = CityPetState::query()->where('city_id', $city->id)->lockForUpdate()->first();
            if ($wallet === null) {
                $wallet = $this->ensureInitialized($city);
                $wallet = CityPetState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();
            }

            $run = HuntRun::query()
                ->where('id', $runId)
                ->where('city_id', $city->id)
                ->lockForUpdate()
                ->first();

            if ($run === null || $run->status !== HuntRun::STATUS_OPEN) {
                throw new GameRuleViolation('invalid_hunt_run', 'Hunt run is invalid or already completed.');
            }

            if ($run->day !== $day) {
                throw new GameRuleViolation('hunt_run_expired', 'This hunt run expired with the daily reset.');
            }

            $remaining = $this->arrowsRemaining($city, $now);
            $arrowsUsed = count($shots);
            if ($arrowsUsed < 1) {
                throw new GameRuleViolation('no_shots_submitted', 'Submit at least one arrow shot.');
            }
            if ($arrowsUsed > $remaining || $arrowsUsed > $run->target_count) {
                throw new GameRuleViolation('no_arrows_left', 'Submitted more shots than available arrows.');
            }

            $targets = $this->generateTargets((int) $run->seed, (int) $run->target_count);
            $bullseyeRatio = (float) ($huntCfg['bullseye_ratio'] ?? 0.30);
            $bullseyeMult = (float) ($huntCfg['bullseye_multiplier'] ?? 1.5);

            $seenTargets = [];
            $hits = 0;
            $bullseyes = 0;
            $points = 0;
            $rareHits = 0;
            $shotResults = [];

            foreach ($shots as $shot) {
                $idx = (int) ($shot['target_index'] ?? -1);
                $tapMs = (int) ($shot['tap_ms'] ?? -1);

                if (isset($seenTargets[$idx]) || ! isset($targets[$idx])) {
                    $shotResults[] = ['target_index' => $idx, 'outcome' => 'miss', 'points' => 0];
                    continue;
                }
                $seenTargets[$idx] = true;

                $t = $targets[$idx];
                $start = $t['appear_ms'];
                $end = $start + $t['duration_ms'];

                if ($tapMs < $start || $tapMs > $end) {
                    $shotResults[] = ['target_index' => $idx, 'animal' => $t['animal'], 'outcome' => 'miss', 'points' => 0];
                    continue;
                }

                $hits++;
                if ($t['rare']) {
                    $rareHits++;
                }

                $center = $start + ($t['duration_ms'] / 2.0);
                $halfWindow = max(1.0, $t['duration_ms'] / 2.0);
                $distRatio = abs($tapMs - $center) / $halfWindow;

                if ($distRatio <= $bullseyeRatio) {
                    $bullseyes++;
                    $earned = (int) round($t['points'] * $bullseyeMult);
                    $points += $earned;
                    $shotResults[] = ['target_index' => $idx, 'animal' => $t['animal'], 'outcome' => 'bullseye', 'points' => $earned];
                } else {
                    $earned = (int) $t['points'];
                    $points += $earned;
                    $shotResults[] = ['target_index' => $idx, 'animal' => $t['animal'], 'outcome' => 'hit', 'points' => $earned];
                }
            }

            $suspicion = $this->suspicionOf($shots, $targets);
            if ($suspicion !== []) {
                $points = (int) $huntCfg['plausibility']['suspicious_reward']['points'];
                $rareHits = 0;
                AntiCheatAuditLog::query()->create([
                    'user_id' => $city->user_id,
                    'device_id' => $city->user?->device_id,
                    'event_type' => 'hunt_implausible_taps',
                    'severity' => AntiCheatAuditLog::SEVERITY_FLAG,
                    'details' => $suspicion + [
                        'run_id' => $run->id,
                        'hits' => $hits,
                        'bullseyes' => $bullseyes,
                        'manual_review_only' => true,
                    ],
                ]);
            }

            $pointsPerFood = max(1, (int) ($huntCfg['points_per_food'] ?? 5));
            $pointsPerToken = max(1, (int) ($huntCfg['points_per_token'] ?? 4));
            $petFood = $points > 0 ? max(1, (int) floor($points / $pointsPerFood)) : 0;
            $huntTokens = $points > 0 ? max(1, (int) floor($points / $pointsPerToken)) : 0;

            if ($suspicion !== []) {
                $petFood = (int) $huntCfg['plausibility']['suspicious_reward']['pet_food'];
                $huntTokens = (int) $huntCfg['plausibility']['suspicious_reward']['hunt_tokens'];
            }

            $rewards = [
                'pet_food' => $petFood,
                'hunt_tokens' => $huntTokens,
            ];

            // Seeded bonus shard drop on rare white_oryx hit.
            if ($rareHits > 0) {
                $dropChance = (float) ($huntCfg['rare_shard_drop_chance'] ?? 0.35);
                $roll = (($run->seed * 31 + $points) % 100) / 100.0;
                if ($roll < $dropChance) {
                    $nonStarterPets = array_values(array_filter(
                        array_keys(GameConfig::petsConfig()['pets']),
                        fn (string $k) => $k !== (GameConfig::petsConfig()['starting_free_pet'] ?? 'saker_falcon'),
                    ));
                    if (! empty($nonStarterPets)) {
                        $pickedPet = $nonStarterPets[$run->seed % count($nonStarterPets)];
                        $this->grantPetShards($city, $pickedPet, 1);
                        $rewards['pet_shard'] = ['key' => $pickedPet, 'qty' => 1];
                    }
                }
            }

            // Bonus grade-1 gem when landing >= threshold bullseyes in one run.
            $gemThreshold = (int) ($huntCfg['bullseye_gem_threshold'] ?? 3);
            if ($suspicion === [] && $bullseyes >= $gemThreshold) {
                $gemTypes = array_keys(GameConfig::gemsConfig()['types']);
                $gemKey = $gemTypes[$run->seed % count($gemTypes)];
                $this->gems->grantGem($city, $gemKey, 1, 1);
                $rewards['gem'] = ['gem_key' => $gemKey, 'grade' => 1, 'qty' => 1];
            }

            $wallet->pet_food += $petFood;
            $wallet->hunt_tokens += $huntTokens;
            $wallet->total_hunt_points += $points;
            if ($wallet->weekly_hunt_week !== $week) {
                $wallet->weekly_hunt_week = $week;
                $wallet->weekly_hunt_points = $points;
            } else {
                $wallet->weekly_hunt_points += $points;
            }
            $wallet->save();

            $run->arrows_used = $arrowsUsed;
            $run->hits = $hits;
            $run->bullseyes = $bullseyes;
            $run->points = $points;
            $run->rewards = $rewards;
            $run->status = HuntRun::STATUS_COMPLETED;
            $run->completed_at = $now;
            $run->save();

            return [
                'run_id' => $run->id,
                'arrows_used' => $arrowsUsed,
                'hits' => $hits,
                'bullseyes' => $bullseyes,
                'points' => $points,
                'rewards' => $rewards,
                'shots' => $shotResults,
            ];
        });
    }

    /**
     * Why the taps of a run do not look human, or an empty array when they do.
     *
     * @param  list<array{target_index: int, tap_ms: int}>  $shots
     * @param  list<array{index: int, appear_ms: int, duration_ms: int}>  $targets
     * @return array<string, int>
     */
    public function suspicionOf(array $shots, array $targets): array
    {
        $cfg = GameConfig::petsConfig()['hunt']['plausibility'];
        $early = $hits = $perfect = 0;
        $seen = [];

        foreach ($shots as $shot) {
            $index = (int) ($shot['target_index'] ?? -1);
            $target = $targets[$index] ?? null;
            if ($target === null || isset($seen[$index])) {
                continue;
            }
            $seen[$index] = true;

            $sinceAppear = (int) ($shot['tap_ms'] ?? -1) - $target['appear_ms'];
            if ($sinceAppear < 0 || $sinceAppear > $target['duration_ms']) {
                continue; // a miss proves nothing
            }

            $hits++;
            $half = max(1.0, $target['duration_ms'] / 2);
            if ($sinceAppear < (int) $cfg['min_reaction_ms']) {
                $early++;
            }
            if (abs($sinceAppear - $half) / $half <= (float) $cfg['perfect_ratio']) {
                $perfect++;
            }
        }

        $reasons = [];
        if ($early > (int) $cfg['max_early_taps']) {
            $reasons['taps_faster_than_reaction'] = $early;
        }
        if ($hits >= (int) $cfg['min_hits_to_judge'] && $perfect / $hits > (float) $cfg['max_perfect_share']) {
            $reasons['perfect_taps'] = $perfect;
        }

        return $reasons;
    }

    /** Buy an item from the Hunt Shop using Hunt Tokens (never gold). */
    public function buyShopItem(City $city, string $itemKey): array
    {
        $this->requireMews($city);
        $shop = GameConfig::petsConfig()['shop'] ?? [];
        if (! isset($shop[$itemKey])) {
            throw new GameRuleViolation('unknown_shop_item', "Unknown hunt shop item [{$itemKey}].");
        }

        $item = $shop[$itemKey];
        $cost = (int) $item['cost_tokens'];
        $reward = $item['reward'] ?? [];

        return DB::transaction(function () use ($city, $itemKey, $cost, $reward) {
            $this->ensureInitialized($city);
            $wallet = CityPetState::query()->where('city_id', $city->id)->lockForUpdate()->firstOrFail();

            if ($wallet->hunt_tokens < $cost) {
                throw new GameRuleViolation('not_enough_hunt_tokens', "Needs {$cost} hunt tokens.");
            }

            $wallet->hunt_tokens -= $cost;
            $granted = [];

            if (isset($reward['pet_food'])) {
                $qty = (int) $reward['pet_food'];
                $wallet->pet_food += $qty;
                $granted['pet_food'] = $qty;
            }

            $wallet->save();

            if (isset($reward['pet_shard'])) {
                $pKey = (string) $reward['pet_shard']['key'];
                $qty = (int) $reward['pet_shard']['qty'];
                $this->grantPetShards($city, $pKey, $qty);
                $granted['pet_shard'] = ['key' => $pKey, 'qty' => $qty];
            }

            if (isset($reward['gem_grade1'])) {
                $qty = (int) $reward['gem_grade1'];
                $gemTypes = array_keys(GameConfig::gemsConfig()['types']);
                $gemKey = $gemTypes[array_rand($gemTypes)];
                $this->gems->grantGem($city, $gemKey, 1, $qty);
                $granted['gem'] = ['gem_key' => $gemKey, 'grade' => 1, 'qty' => $qty];
            }

            if (isset($reward['summon_seals'])) {
                $qty = (int) $reward['summon_seals'];
                $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                    ['city_id' => $city->id],
                    [
                        'advanced_pity' => 0,
                        'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                        'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                    ],
                );
                $state->summon_seals += $qty;
                $state->save();
                $granted['summon_seals'] = $qty;
            }

            return [
                'item_key' => $itemKey,
                'cost_tokens' => $cost,
                'granted' => $granted,
            ];
        });
    }

    public function grantPetShards(City $city, string $petKey, int $qty): void
    {
        if ($qty <= 0 || ! isset(GameConfig::petsConfig()['pets'][$petKey])) {
            return;
        }

        $pet = PlayerPet::query()->firstOrCreate(
            ['city_id' => $city->id, 'pet_key' => $petKey],
            ['unlocked' => false, 'level' => 1, 'shards' => 0, 'active' => false],
        );
        $pet->shards += $qty;
        $pet->save();
    }

    /** Compact summary embedded in CityResource so the city HUD / Mews sheet can display live state. */
    public function summaryForCity(City $city, ?Carbon $now = null): array
    {
        $mewsLevel = $this->mewsLevel($city);
        $active = PlayerPet::query()
            ->where('city_id', $city->id)
            ->where('unlocked', true)
            ->where('active', true)
            ->first();

        return [
            'mews_level' => $mewsLevel,
            'unlocked' => $mewsLevel >= (int) (GameConfig::petsConfig()['mews_required_level'] ?? 1),
            'active_pet' => $active === null ? null : [
                'key' => $active->pet_key,
                'level' => (int) $active->level,
            ],
            'daily_arrows' => $this->dailyArrowsCap(),
            'arrows_remaining' => $this->arrowsRemaining($city, $now),
        ];
    }

    /** Full payload for the Pets & Daily Hunt screen. */
    public function present(City $city, ?Carbon $now = null): array
    {
        $cfg = GameConfig::petsConfig();
        $mewsLevel = $this->mewsLevel($city);
        $minMews = (int) ($cfg['mews_required_level'] ?? 1);
        $unlocked = $mewsLevel >= $minMews;
        $wallet = $this->ensureInitialized($city);

        $day = $this->kingdomDay($city, $now);
        $week = $this->kingdomWeek($city, $now);
        $dailyArrows = $this->dailyArrowsCap();
        $arrowsUsed = $this->arrowsUsedToday($city, $now);
        $arrowsRemaining = max(0, $dailyArrows - $arrowsUsed);
        $weeklyPoints = $wallet->weekly_hunt_week === $week ? (int) $wallet->weekly_hunt_points : 0;

        $owned = PlayerPet::query()->where('city_id', $city->id)->get()->keyBy('pet_key');
        $maxLevel = (int) ($cfg['max_level'] ?? 60);
        $recruitShards = (int) ($cfg['recruit_shards'] ?? 10);

        $pets = [];
        foreach ($cfg['pets'] as $key => $def) {
            $row = $owned->get($key);
            $isUnlocked = (bool) ($row?->unlocked ?? false);
            $level = $isUnlocked ? (int) $row->level : 1;

            $skills = [];
            foreach ($def['skills'] ?? [] as $reqLv => $skill) {
                $skills[] = [
                    'key' => $skill['key'],
                    'unlock_level' => (int) $reqLv,
                    'unlocked' => $isUnlocked && $level >= (int) $reqLv,
                    'stat' => $skill['stat'],
                    'bonus' => (float) $skill['bonus'],
                ];
            }

            $pets[] = [
                'key' => $key,
                'unlocked' => $isUnlocked,
                'active' => (bool) ($row?->active ?? false),
                'level' => $level,
                'max_level' => $maxLevel,
                'shards' => (int) ($row?->shards ?? 0),
                'recruit_shards' => $recruitShards,
                'next_food_cost' => $isUnlocked && $level < $maxLevel ? $this->foodCostForLevel($level) : null,
                'stat' => $def['stat'],
                'per_level' => (float) $def['per_level'],
                'bonuses' => (object) ($isUnlocked ? $this->bonusesOfPet($key, $level) : []),
                'skills' => $skills,
            ];
        }

        $shop = [];
        foreach ($cfg['shop'] ?? [] as $itemKey => $def) {
            $shop[] = [
                'key' => $itemKey,
                'cost_tokens' => (int) $def['cost_tokens'],
                'reward' => $def['reward'],
            ];
        }

        $leaderboard = CityPetState::query()
            ->where('weekly_hunt_week', $week)
            ->where('weekly_hunt_points', '>', 0)
            ->with('city:id,name')
            ->orderByDesc('weekly_hunt_points')
            ->limit(10)
            ->get()
            ->map(fn (CityPetState $s) => [
                'city_id' => $s->city_id,
                'city_name' => $s->city?->name ?? '',
                'points' => (int) $s->weekly_hunt_points,
            ])
            ->values();

        return [
            'day' => $day,
            'week' => $week,
            'mews_level' => $mewsLevel,
            'mews_required_level' => $minMews,
            'unlocked' => $unlocked,
            'wallet' => [
                'pet_food' => (int) $wallet->pet_food,
                'hunt_tokens' => (int) $wallet->hunt_tokens,
                'total_hunt_points' => (int) $wallet->total_hunt_points,
                'weekly_hunt_points' => $weeklyPoints,
            ],
            'hunt' => [
                'daily_arrows' => $dailyArrows,
                'arrows_used' => $arrowsUsed,
                'arrows_remaining' => $arrowsRemaining,
                'max_targets_per_run' => (int) ($cfg['hunt']['max_targets_per_run'] ?? 10),
                'animals' => collect($cfg['hunt']['animals'])->map(fn (array $a, string $k) => [
                    'key' => $k,
                    'points' => (int) $a['points'],
                    'rare' => (bool) ($a['rare'] ?? false),
                ])->values(),
                'weekly_leaderboard' => $leaderboard,
            ],
            'pets' => $pets,
            'shop' => $shop,
        ];
    }
}
