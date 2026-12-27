<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\DailyState;
use App\Models\HeroRecruitState;
use App\Models\PlayerAchievement;
use App\Models\PlayerTitle;
use App\Models\SignInState;
use App\Models\UserWallet;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Milestone 10: Daily quests (kingdom TZ reset), 7-day sign-in, achievements & titles (<=10% via BonusResolver),
 * weekly Andalusian Race of Emirs, and date-toggled seasonal events (Ramadan / Eid al-Fitr / Eid al-Adha).
 */
class EventService
{
    public function __construct(
        private readonly ResourceService $resources,
        private readonly EmirService $emir,
        private readonly GemService $gems,
        private readonly ShieldService $shields,
    ) {}

    /** Current YYYY-MM-DD in the city's kingdom timezone. */
    public function kingdomDay(City $city, ?Carbon $now = null): string
    {
        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';

        return ($now ?? now())->copy()->setTimezone($tz)->format('Y-m-d');
    }

    /** Current ISO weekday (1=Mon .. 7=Sun) in the city's kingdom timezone. */
    public function kingdomWeekday(City $city, ?Carbon $now = null): int
    {
        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';

        return (int) ($now ?? now())->copy()->setTimezone($tz)->dayOfWeekIso;
    }

    /** Record progress on a daily quest + matching weekly race day. Safe to call from any game service. */
    public function recordProgress(City $city, string $questKey, int $delta = 1, int $racePoints = 50, ?Carbon $now = null): void
    {
        $cfg = GameConfig::eventsConfig();
        $day = $this->kingdomDay($city, $now);
        $weekday = $this->kingdomWeekday($city, $now);

        DB::transaction(function () use ($city, $questKey, $delta, $racePoints, $day, $weekday, $cfg) {
            $state = DailyState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id, 'day' => $day],
                ['progress' => ['daily_login' => 1], 'claimed_chests' => [], 'race_points' => 0, 'race_claimed' => [], 'seasonal_claimed' => []],
            );

            $progress = $state->progress ?? [];
            $progress['daily_login'] = max(1, (int) ($progress['daily_login'] ?? 0));
            if (isset($cfg['daily_quests'][$questKey])) {
                $progress[$questKey] = (int) ($progress[$questKey] ?? 0) + max(1, $delta);
            }
            $state->progress = $progress;

            $todayRace = $cfg['weekly_race']['days'][$weekday] ?? null;
            if ($todayRace !== null && ($todayRace['quest'] === $questKey || $todayRace['quest'] === 'any')) {
                $state->race_points += max(1, $racePoints);
            }

            $state->save();
        });
    }

    /**
     * Reverse previously recorded progress on a daily quest + weekly race day (e.g. cancelled upgrade).
     * Floors counters at 0 so cancelling can never farm or underflow progress.
     */
    public function revertProgress(City $city, string $questKey, int $delta = 1, int $racePoints = 50, ?Carbon $at = null): void
    {
        $cfg = GameConfig::eventsConfig();
        $day = $this->kingdomDay($city, $at);
        $weekday = $this->kingdomWeekday($city, $at);

        DB::transaction(function () use ($city, $questKey, $delta, $racePoints, $day, $weekday, $cfg) {
            $state = DailyState::query()
                ->where('city_id', $city->id)
                ->where('day', $day)
                ->lockForUpdate()
                ->first();

            if ($state === null) {
                return;
            }

            $progress = $state->progress ?? [];
            if (isset($cfg['daily_quests'][$questKey]) && isset($progress[$questKey])) {
                $progress[$questKey] = max(0, (int) $progress[$questKey] - max(1, $delta));
            }
            $state->progress = $progress;

            $todayRace = $cfg['weekly_race']['days'][$weekday] ?? null;
            if ($todayRace !== null && ($todayRace['quest'] === $questKey || $todayRace['quest'] === 'any')) {
                $state->race_points = max(0, (int) $state->race_points - max(1, $racePoints));
            }

            $state->save();
        });
    }

    /** Claim a daily milestone chest (20 / 40 / 60 / 80 / 100 points). */
    public function claimDailyChest(City $city, int $threshold, ?Carbon $now = null): array
    {
        $cfg = GameConfig::eventsConfig();
        if (! isset($cfg['daily_chests'][$threshold])) {
            throw new GameRuleViolation('unknown_chest', "Unknown daily chest threshold [{$threshold}].");
        }

        $day = $this->kingdomDay($city, $now);

        return DB::transaction(function () use ($city, $threshold, $day, $cfg) {
            $state = DailyState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id, 'day' => $day],
                ['progress' => ['daily_login' => 1], 'claimed_chests' => [], 'race_points' => 0, 'race_claimed' => [], 'seasonal_claimed' => []],
            );

            $claimed = array_map('intval', $state->claimed_chests ?? []);
            if (in_array($threshold, $claimed, true)) {
                throw new GameRuleViolation('already_claimed', 'Daily chest already claimed.');
            }

            $points = $this->dailyPointsOf($state->progress ?? []);
            if ($points < $threshold) {
                throw new GameRuleViolation('not_enough_points', "Needs {$threshold} daily points.");
            }

            $claimed[] = $threshold;
            $state->claimed_chests = $claimed;
            $state->save();

            return $this->grantRewardBundle($city, $cfg['daily_chests'][$threshold], "daily_chest:{$threshold}");
        });
    }

    /** Claim today's 7-day rolling sign-in reward (once per kingdom day). */
    public function claimSignIn(City $city, ?Carbon $now = null): array
    {
        $cfg = GameConfig::eventsConfig();
        $day = $this->kingdomDay($city, $now);

        return DB::transaction(function () use ($city, $day, $cfg) {
            $state = SignInState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['streak_day' => 0, 'last_claimed_day' => null, 'total_days' => 0],
            );

            if ($state->last_claimed_day === $day) {
                throw new GameRuleViolation('already_signed_in', 'Today sign-in reward already claimed.');
            }

            $nextDay = ($state->streak_day % 7) + 1;
            $state->streak_day = $nextDay;
            $state->last_claimed_day = $day;
            $state->total_days += 1;
            $state->save();

            $bundle = $cfg['sign_in_rewards'][$nextDay] ?? [];
            $granted = $this->grantRewardBundle($city, $bundle, "sign_in:day_{$nextDay}");

            return ['day' => $nextDay, 'reward' => $granted];
        });
    }

    /** Claim a completed achievement reward and unlock its associated title. */
    public function claimAchievement(City $city, string $key): array
    {
        $cfg = GameConfig::eventsConfig();
        if (! isset($cfg['achievements'][$key])) {
            throw new GameRuleViolation('unknown_achievement', "Unknown achievement [{$key}].");
        }

        $def = $cfg['achievements'][$key];

        return DB::transaction(function () use ($city, $key, $def) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $current = $this->metricValue($city, (string) $def['metric']);
            if ($current < (int) $def['target']) {
                throw new GameRuleViolation('achievement_not_ready', 'Achievement requirement not met yet.');
            }

            $row = PlayerAchievement::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id, 'achievement_key' => $key],
                ['unlocked_at' => now(), 'claimed_at' => null],
            );

            if ($row->claimed_at !== null) {
                throw new GameRuleViolation('already_claimed', 'Achievement already claimed.');
            }

            $row->unlocked_at ??= now();
            $row->claimed_at = now();
            $row->save();

            $unlockedTitle = null;
            if (! empty($def['title'])) {
                $unlockedTitle = (string) $def['title'];
                PlayerTitle::query()->firstOrCreate(
                    ['city_id' => $city->id, 'title_key' => $unlockedTitle],
                    ['unlocked_at' => now()],
                );
            }

            $granted = $this->grantRewardBundle($city, $def['reward'] ?? [], "achievement:{$key}");

            return ['achievement_key' => $key, 'title_unlocked' => $unlockedTitle, 'reward' => $granted];
        });
    }

    /** Equip (or unequip with null) an unlocked title. Bonuses flow through BonusResolver (cap 10%). */
    public function equipTitle(City $city, ?string $titleKey): City
    {
        return DB::transaction(function () use ($city, $titleKey) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            if ($titleKey === null || $titleKey === '') {
                $city->equipped_title = null;
                $city->save();
                $this->resources->recalculate($city);

                return $city;
            }

            $titles = GameConfig::eventsConfig()['titles'];
            if (! isset($titles[$titleKey])) {
                throw new GameRuleViolation('unknown_title', "Unknown title [{$titleKey}].");
            }

            $owns = PlayerTitle::query()
                ->where('city_id', $city->id)
                ->where('title_key', $titleKey)
                ->exists();

            if (! $owns) {
                throw new GameRuleViolation('title_locked', 'Unlock this title through achievements first.');
            }

            $city->equipped_title = $titleKey;
            $city->save();
            $this->resources->recalculate($city);

            return $city;
        });
    }

    /** Claim a weekly Race of Emirs daily milestone (50 / 150 / 300 points). */
    public function claimRaceMilestone(City $city, int $milestone, ?Carbon $now = null): array
    {
        $cfg = GameConfig::eventsConfig();
        if (! isset($cfg['weekly_race']['milestones'][$milestone])) {
            throw new GameRuleViolation('unknown_milestone', "Unknown race milestone [{$milestone}].");
        }

        $day = $this->kingdomDay($city, $now);

        return DB::transaction(function () use ($city, $milestone, $day, $cfg) {
            $state = DailyState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id, 'day' => $day],
                ['progress' => ['daily_login' => 1], 'claimed_chests' => [], 'race_points' => 0, 'race_claimed' => [], 'seasonal_claimed' => []],
            );

            $claimed = array_map('intval', $state->race_claimed ?? []);
            if (in_array($milestone, $claimed, true)) {
                throw new GameRuleViolation('already_claimed', 'Race milestone already claimed.');
            }

            if ($state->race_points < $milestone) {
                throw new GameRuleViolation('not_enough_points', "Needs {$milestone} race points.");
            }

            $claimed[] = $milestone;
            $state->race_claimed = $claimed;
            $state->save();

            return $this->grantRewardBundle($city, $cfg['weekly_race']['milestones'][$milestone], "weekly_race:{$milestone}");
        });
    }

    /** Claim a date-driven seasonal event daily gift (Ramadan / Eid al-Fitr / Eid al-Adha). */
    public function claimSeasonalGift(City $city, string $eventKey, ?Carbon $now = null): array
    {
        $cfg = GameConfig::eventsConfig()['seasonal_events'];
        if (! isset($cfg[$eventKey])) {
            throw new GameRuleViolation('unknown_event', "Unknown seasonal event [{$eventKey}].");
        }

        $ev = $cfg[$eventKey];
        $now ??= now();
        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';
        $day = $this->kingdomDay($city, $now);
        $window = $this->resolveSeasonalWindow($ev, $now, $tz);

        if (! ($ev['enabled'] ?? false) || $day < $window['starts_at'] || $day > $window['ends_at']) {
            throw new GameRuleViolation('event_not_active', 'This seasonal event is not active today.');
        }

        return DB::transaction(function () use ($city, $eventKey, $ev, $day) {
            $state = DailyState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id, 'day' => $day],
                ['progress' => ['daily_login' => 1], 'claimed_chests' => [], 'race_points' => 0, 'race_claimed' => [], 'seasonal_claimed' => []],
            );

            $claimed = $state->seasonal_claimed ?? [];
            if (in_array($eventKey, $claimed, true)) {
                throw new GameRuleViolation('already_claimed', 'Seasonal gift already claimed today.');
            }

            $claimed[] = $eventKey;
            $state->seasonal_claimed = $claimed;
            $state->save();

            return $this->grantRewardBundle($city, $ev['daily_gift'] ?? [], "seasonal:{$eventKey}");
        });
    }

    /**
     * Raw (uncapped) title bonuses for BonusResolver::titleBonuses().
     * BonusResolver clamps 'titles' to 10%.
     *
     * @return array<string, float>
     */
    public function titleBonusesFor(City $city): array
    {
        if (empty($city->equipped_title)) {
            return [];
        }

        $titles = GameConfig::eventsConfig()['titles'];

        return $titles[$city->equipped_title]['effects'] ?? [];
    }

    /** Full payload for the Daily / Sign-In / Achievements & Titles / Events Calendar screen. */
    public function presentEvents(City $city, ?Carbon $now = null): array
    {
        $cfg = GameConfig::eventsConfig();
        $day = $this->kingdomDay($city, $now);
        $weekday = $this->kingdomWeekday($city, $now);

        $daily = DailyState::query()->firstOrCreate(
            ['city_id' => $city->id, 'day' => $day],
            ['progress' => ['daily_login' => 1], 'claimed_chests' => [], 'race_points' => 0, 'race_claimed' => [], 'seasonal_claimed' => []],
        );

        $progress = $daily->progress ?? [];
        if (($progress['daily_login'] ?? 0) < 1) {
            $progress['daily_login'] = 1;
            $daily->progress = $progress;
            $daily->save();
        }

        $dailyPoints = $this->dailyPointsOf($progress);
        $claimedChests = array_map('intval', $daily->claimed_chests ?? []);

        $quests = [];
        foreach ($cfg['daily_quests'] as $key => $def) {
            $cur = min((int) $def['target'], (int) ($progress[$key] ?? 0));
            $quests[] = [
                'key' => $key,
                'current' => $cur,
                'target' => (int) $def['target'],
                'points' => (int) $def['points'],
                'done' => $cur >= (int) $def['target'],
            ];
        }

        $chests = [];
        foreach ($cfg['daily_chests'] as $threshold => $reward) {
            $t = (int) $threshold;
            $chests[] = [
                'threshold' => $t,
                'claimed' => in_array($t, $claimedChests, true),
                'ready' => $dailyPoints >= $t && ! in_array($t, $claimedChests, true),
                'reward' => $reward,
            ];
        }

        $signIn = SignInState::query()->firstOrCreate(
            ['city_id' => $city->id],
            ['streak_day' => 0, 'last_claimed_day' => null, 'total_days' => 0],
        );

        $achRows = PlayerAchievement::query()->where('city_id', $city->id)->get()->keyBy('achievement_key');
        $achievements = [];
        foreach ($cfg['achievements'] as $key => $def) {
            $cur = $this->metricValue($city, (string) $def['metric']);
            $target = (int) $def['target'];
            $claimed = $achRows->get($key)?->claimed_at !== null;
            $achievements[] = [
                'key' => $key,
                'current' => min($target, $cur),
                'target' => $target,
                'ready' => $cur >= $target && ! $claimed,
                'claimed' => $claimed,
                'title' => $def['title'] ?? null,
                'reward' => $def['reward'] ?? [],
            ];
        }

        $ownedTitles = PlayerTitle::query()->where('city_id', $city->id)->pluck('title_key')->all();
        $titles = [];
        foreach ($cfg['titles'] as $key => $def) {
            $titles[] = [
                'key' => $key,
                'unlocked' => in_array($key, $ownedTitles, true),
                'equipped' => $city->equipped_title === $key,
                'effects' => (object) ($def['effects'] ?? []),
            ];
        }

        $todayRace = $cfg['weekly_race']['days'][$weekday];
        $raceClaimed = array_map('intval', $daily->race_claimed ?? []);
        $raceMilestones = [];
        foreach ($cfg['weekly_race']['milestones'] as $m => $reward) {
            $mv = (int) $m;
            $raceMilestones[] = [
                'points' => $mv,
                'claimed' => in_array($mv, $raceClaimed, true),
                'ready' => $daily->race_points >= $mv && ! in_array($mv, $raceClaimed, true),
                'reward' => $reward,
            ];
        }

        $now ??= now();
        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';
        $seasonalClaimed = $daily->seasonal_claimed ?? [];
        $seasonal = [];
        foreach ($cfg['seasonal_events'] as $key => $ev) {
            $window = $this->resolveSeasonalWindow($ev, $now, $tz);
            $active = (bool) ($ev['enabled'] ?? false) && $day >= $window['starts_at'] && $day <= $window['ends_at'];
            $seasonal[] = [
                'key' => $key,
                'enabled' => (bool) ($ev['enabled'] ?? false),
                'starts_at' => $window['starts_at'],
                'ends_at' => $window['ends_at'],
                'hijri_year' => $window['hijri_year'],
                'active' => $active,
                'claimed_today' => in_array($key, $seasonalClaimed, true),
                'daily_gift' => $ev['daily_gift'] ?? [],
            ];
        }

        return [
            'day' => $day,
            'kingdom_timezone' => $city->kingdom?->timezone ?? 'Asia/Riyadh',
            'daily' => [
                'points' => $dailyPoints,
                'quests' => $quests,
                'chests' => $chests,
            ],
            'sign_in' => [
                'streak_day' => (int) $signIn->streak_day,
                'total_days' => (int) $signIn->total_days,
                'can_claim_today' => $signIn->last_claimed_day !== $day,
                'next_day' => ($signIn->streak_day % 7) + 1,
                'rewards' => collect($cfg['sign_in_rewards'])->map(fn ($r, $d) => ['day' => (int) $d, 'reward' => $r])->values()->all(),
            ],
            'achievements' => $achievements,
            'titles' => $titles,
            'equipped_title' => $city->equipped_title,
            'weekly_race' => [
                'weekday' => $weekday,
                'today_key' => $todayRace['key'],
                'today_quest' => $todayRace['quest'],
                'points' => (int) $daily->race_points,
                'milestones' => $raceMilestones,
                'schedule' => collect($cfg['weekly_race']['days'])->map(fn ($d, $w) => [
                    'weekday' => (int) $w,
                    'key' => $d['key'],
                    'is_today' => (int) $w === $weekday,
                ])->values()->all(),
            ],
            'seasonal' => $seasonal,
        ];
    }

    /**
     * How many rewards are waiting to be claimed right now, for the red badges. Reads only.
     *
     * @return array{sign_in: int, daily_chests: int, achievements: int, race: int, seasonal: int}
     */
    public function claimableCounts(City $city, ?Carbon $now = null): array
    {
        $cfg = GameConfig::eventsConfig();
        $now ??= now();
        $day = $this->kingdomDay($city, $now);
        $daily = DailyState::query()->where('city_id', $city->id)->where('day', $day)->first();

        // Being here is the daily login, so that quest counts even before the day's row exists.
        $points = $this->dailyPointsOf(array_merge($daily?->progress ?? [], ['daily_login' => 1]));
        $claimedChests = array_map('intval', $daily?->claimed_chests ?? []);
        $racePoints = (int) ($daily?->race_points ?? 0);
        $raceClaimed = array_map('intval', $daily?->race_claimed ?? []);
        $waiting = fn (array $steps, int $have, array $claimed): int => count(array_filter(
            array_keys($steps),
            fn ($step) => $have >= (int) $step && ! in_array((int) $step, $claimed, true),
        ));

        $claimedAchievements = PlayerAchievement::query()
            ->where('city_id', $city->id)
            ->whereNotNull('claimed_at')
            ->pluck('achievement_key')
            ->all();
        $achievements = 0;
        foreach ($cfg['achievements'] as $key => $def) {
            if (! in_array($key, $claimedAchievements, true)
                && $this->metricValue($city, (string) $def['metric']) >= (int) $def['target']) {
                $achievements++;
            }
        }

        $tz = $city->kingdom?->timezone ?? GameConfig::map()['timezone'] ?? 'Asia/Riyadh';
        $seasonal = 0;
        foreach ($cfg['seasonal_events'] as $key => $ev) {
            if (! ($ev['enabled'] ?? false) || in_array($key, $daily?->seasonal_claimed ?? [], true)) {
                continue;
            }
            $window = $this->resolveSeasonalWindow($ev, $now, $tz);
            if ($day >= $window['starts_at'] && $day <= $window['ends_at']) {
                $seasonal++;
            }
        }

        $lastSignIn = SignInState::query()->where('city_id', $city->id)->value('last_claimed_day');

        return [
            'sign_in' => $lastSignIn === $day ? 0 : 1,
            'daily_chests' => $waiting($cfg['daily_chests'], $points, $claimedChests),
            'achievements' => $achievements,
            'race' => $waiting($cfg['weekly_race']['milestones'], $racePoints, $raceClaimed),
            'seasonal' => $seasonal,
        ];
    }

    /** Grant any standard reward bundle exclusively through existing core systems. */
    /** @param array<string, mixed> $bundle */
    private function grantRewardBundle(City $city, array $bundle, string $reason): array
    {
        $granted = [];

        foreach ($bundle['resources'] ?? [] as $res => $amount) {
            if ((int) $amount > 0) {
                $this->resources->change($city, (string) $res, (int) $amount, $reason);
                $granted['resources'][$res] = (int) $amount;
            }
        }

        if ((int) ($bundle['materials'] ?? 0) > 0) {
            $families = GameConfig::materialFamilies();
            $mats = [];
            for ($i = 0; $i < (int) $bundle['materials']; $i++) {
                $mat = $families[random_int(0, count($families) - 1)];
                $qual = random_int(1, 100) <= 25 ? 'green' : 'grey';
                $this->emir->grantMaterial($city, $mat, $qual, 1);
                $mats[] = ['material_key' => $mat, 'quality' => $qual, 'quantity' => 1];
            }
            $granted['materials'] = $mats;
        }

        if ((int) ($bundle['gems'] ?? 0) > 0) {
            $gemTypes = array_keys(GameConfig::gemsConfig()['types']);
            $gems = [];
            for ($i = 0; $i < (int) $bundle['gems']; $i++) {
                $gKey = $gemTypes[random_int(0, count($gemTypes) - 1)];
                $this->gems->grantGem($city, $gKey, 1, 1);
                $gems[] = ['gem_key' => $gKey, 'grade' => 1, 'quantity' => 1];
            }
            $granted['gems'] = $gems;
        }

        if ((int) ($bundle['universal_shards'] ?? 0) > 0) {
            $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['advanced_pity' => 0, 'universal_shards' => 0, 'summon_seals' => 0],
            );
            $state->universal_shards += (int) $bundle['universal_shards'];
            $state->save();
            $granted['universal_shards'] = (int) $bundle['universal_shards'];
        }

        if ((int) ($bundle['summon_seals'] ?? 0) > 0) {
            $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                ['advanced_pity' => 0, 'universal_shards' => 0, 'summon_seals' => 0],
            );
            $state->summon_seals += (int) $bundle['summon_seals'];
            $state->save();
            $granted['summon_seals'] = (int) $bundle['summon_seals'];
        }

        foreach ($bundle['items'] ?? [] as $itemKey => $quantity) {
            $this->shields->grant($city, (string) $itemKey, (int) $quantity);
            $granted['items'][$itemKey] = (int) $quantity;
        }

        if ((int) ($bundle['gold'] ?? 0) > 0) {
            $wallet = UserWallet::query()->where('user_id', $city->user_id)->lockForUpdate()->first();
            if ($wallet !== null) {
                $wallet->increment('gold', (int) $bundle['gold']);
                $granted['gold'] = (int) $bundle['gold'];
            }
        }

        return $granted;
    }

    /**
     * Resolve start/end Gregorian dates (YYYY-MM-DD in $tz) for a seasonal event.
     * For Hijri events (Ramadan, Eid al-Fitr, Eid al-Adha), uses PHP IntlCalendar (islamic-umalqura)
     * plus optional admin `moon_offset_days` (±1 day).
     *
     * @param  array<string, mixed>  $ev
     * @return array{starts_at: string, ends_at: string, hijri_year: int|null}
     */
    public function resolveSeasonalWindow(array $ev, Carbon $now, string $tz): array
    {
        if (($ev['calendar'] ?? 'gregorian') !== 'hijri') {
            return [
                'starts_at' => (string) ($ev['starts_at'] ?? '1970-01-01'),
                'ends_at' => (string) ($ev['ends_at'] ?? '1970-01-01'),
                'hijri_year' => null,
            ];
        }

        $localNow = $now->copy()->setTimezone($tz);
        $today = $localNow->format('Y-m-d');

        $cal = \IntlCalendar::createInstance($tz, 'en_US@calendar=islamic-umalqura');
        $cal->setTime((float) $localNow->getTimestamp() * 1000.0);
        $currentHijriYear = (int) $cal->get(\IntlCalendar::FIELD_YEAR);

        // Check current, previous, and next Hijri year so cross-boundary or upcoming displays are always exact.
        $candidates = [];
        foreach ([$currentHijriYear - 1, $currentHijriYear, $currentHijriYear + 1] as $hy) {
            $win = $this->hijriEventDatesForYear($ev, $hy, $tz);
            if ($today >= $win['starts_at'] && $today <= $win['ends_at']) {
                return $win;
            }
            $candidates[] = $win;
        }

        // Not currently active: return the next upcoming window (or current Hijri year's window as fallback).
        foreach ($candidates as $win) {
            if ($win['starts_at'] > $today) {
                return $win;
            }
        }

        return $candidates[1];
    }

    /**
     * Compute exact Gregorian start/end dates for a given Hijri year using IntlCalendar (islamic-umalqura).
     *
     * @param  array<string, mixed>  $ev
     * @return array{starts_at: string, ends_at: string, hijri_year: int}
     */
    private function hijriEventDatesForYear(array $ev, int $hijriYear, string $tz): array
    {
        $cal = \IntlCalendar::createInstance($tz, 'en_US@calendar=islamic-umalqura');
        $monthZeroBased = ((int) $ev['hijri_month']) - 1; // IntlCalendar months are 0-based (Ramadan=8, Shawwal=9, Dhu al-Hijjah=11)
        $day = (int) $ev['hijri_day'];
        $offset = (int) ($ev['moon_offset_days'] ?? 0);

        $cal->set($hijriYear, $monthZeroBased, $day, 12, 0, 0);
        $start = Carbon::createFromTimestamp((int) round($cal->getTime() / 1000.0), $tz)->addDays($offset);

        if (! empty($ev['full_hijri_month'])) {
            // End on the day before the 1st of the next Hijri month (handles 29 vs 30 days automatically).
            $nextMonth = ($monthZeroBased + 1) % 12;
            $nextYear = $monthZeroBased === 11 ? $hijriYear + 1 : $hijriYear;
            $cal->set($nextYear, $nextMonth, 1, 12, 0, 0);
            $end = Carbon::createFromTimestamp((int) round($cal->getTime() / 1000.0), $tz)->addDays($offset - 1);
        } else {
            $duration = max(1, (int) ($ev['duration_days'] ?? 1));
            $end = $start->copy()->addDays($duration - 1);
        }

        return [
            'starts_at' => $start->format('Y-m-d'),
            'ends_at' => $end->format('Y-m-d'),
            'hijri_year' => $hijriYear,
        ];
    }

    /** @param array<string, int> $progress */
    private function dailyPointsOf(array $progress): int
    {
        $quests = GameConfig::eventsConfig()['daily_quests'];
        $total = 0;
        foreach ($quests as $key => $def) {
            if ((int) ($progress[$key] ?? 0) >= (int) $def['target']) {
                $total += (int) $def['points'];
            }
        }

        return $total;
    }

    private function metricValue(City $city, string $metric): int
    {
        return match ($metric) {
            'palace_level' => (int) $city->palace_level,
            'total_troops' => (int) $city->troops()->sum('count'),
            'research_levels' => (int) $city->research()->sum('level'),
            'recruited_heroes' => (int) $city->heroes()->where('recruited', true)->count(),
            'emir_items' => (int) $city->emirItems()->count(),
            'in_alliance' => $city->allianceMember()->exists() ? 1 : 0,
            default => 0,
        };
    }
}
