<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\HeroRecruitState;
use App\Models\PlayerHero;
use App\Models\UserWallet;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/**
 * Hero recruitment (odds + pity), shards, leveling, stars, and skills (CLAUDE.md §8).
 */
class HeroService
{
    public function __construct(private readonly ResourceService $resources) {}

    public function hallLevel(City $city): int
    {
        return (int) ($city->buildings()->where('type', 'hero_hall')->value('level') ?? 0);
    }

    public function levelCap(City $city): int
    {
        $cfg = GameConfig::heroesConfig();
        $hall = $this->hallLevel($city);

        return min((int) $cfg['max_level'], max(1, $hall * (int) $cfg['level_cap_per_hall']));
    }

    /** Dinar cost to level a hero from $currentLevel to $currentLevel + 1. */
    public function levelUpCost(int $currentLevel): int
    {
        $cfg = GameConfig::heroesConfig();
        $base = (int) $cfg['level_up_dinar_base'];
        $growth = (float) $cfg['level_up_dinar_growth'];

        return (int) round($base * ($growth ** max(0, $currentLevel - 1)));
    }

    public function starUpCost(string $rarity, int $currentStars): ?int
    {
        $next = $currentStars + 1;
        $table = GameConfig::heroRarity($rarity)['star_shards'] ?? [];

        return isset($table[$next]) ? (int) $table[$next] : null;
    }

    /**
     * Compute attack, defense, leadership, and power for a hero at ($level, $stars).
     *
     * @return array{attack: int, defense: int, leadership: int, power: int}
     */
    public function statsFor(string $heroKey, int $level, int $stars): array
    {
        $cfg = GameConfig::heroesConfig();
        $def = GameConfig::heroDef($heroKey);
        $rarity = GameConfig::heroRarity($def['rarity']);

        $base = (float) $rarity['base_stat'];
        $levelMult = 1.0 + (float) $cfg['level_growth'] * max(0, $level - 1);
        $starMult = (float) ($cfg['star_mult'][$stars] ?? 1.0);
        $weights = $def['weights'];

        $attack = (int) round($base * $levelMult * $starMult * (float) $weights['attack']);
        $defense = (int) round($base * $levelMult * $starMult * (float) $weights['defense']);
        $leadership = (int) round($base * $levelMult * $starMult * (float) $weights['leadership']);

        return [
            'attack' => $attack,
            'defense' => $defense,
            'leadership' => $leadership,
            'power' => (int) round(($attack + $defense + $leadership) * 0.5),
        ];
    }

    /**
     * All skills for a hero with unlocked status and current bonus value.
     *
     * @return list<array{unlock_star: int, key: string, stat: string, value: float, unlocked: bool}>
     */
    public function skillsFor(string $heroKey, int $stars, bool $recruited): array
    {
        $def = GameConfig::heroDef($heroKey);
        $out = [];

        foreach ($def['skills'] as $unlockStar => $skill) {
            $unlockStar = (int) $unlockStar;
            $unlocked = $recruited && $stars >= $unlockStar;
            $extraStars = $unlocked ? max(0, $stars - $unlockStar) : 0;
            $value = round((float) $skill['base'] + $extraStars * (float) $skill['per_star'], 4);

            $out[] = [
                'unlock_star' => $unlockStar,
                'key' => (string) $skill['key'],
                'stat' => (string) $skill['stat'],
                'value' => $value,
                'unlocked' => $unlocked,
            ];
        }

        return $out;
    }

    public function heroPower(City $city): int
    {
        $total = 0;

        foreach ($city->heroes()->where('recruited', true)->get() as $hero) {
            $total += $this->statsFor($hero->hero_key, $hero->level, $hero->stars)['power'];
        }

        return $total;
    }

    /**
     * Raw (uncapped) hero bonuses for BonusResolver::heroBonuses().
     * City-scope recruited heroes always contribute their unlocked skills;
     * when context['hero_id'] is provided (e.g. a march), that hero's combat stats + skills are included.
     *
     * @param  array<string, mixed>  $context
     * @return array<string, float>
     */
    public function bonusesFor(City $city, array $context = []): array
    {
        $totals = [];
        $roster = GameConfig::heroRoster();
        $heroId = isset($context['hero_id']) ? (int) $context['hero_id'] : null;

        foreach ($city->heroes()->where('recruited', true)->get() as $hero) {
            $def = $roster[$hero->hero_key] ?? null;
            if ($def === null) {
                continue;
            }

            $isCityHero = ($def['scope'] ?? 'march') === 'city';
            $isMarchCommander = $heroId !== null && (int) $hero->id === $heroId;

            if (! $isCityHero && ! $isMarchCommander) {
                continue;
            }

            foreach ($this->skillsFor($hero->hero_key, $hero->stars, true) as $skill) {
                if (! $skill['unlocked']) {
                    continue;
                }
                $stat = $skill['stat'];
                $totals[$stat] = ($totals[$stat] ?? 0.0) + $skill['value'];
            }

            if ($isMarchCommander) {
                $stats = $this->statsFor($hero->hero_key, $hero->level, $hero->stars);
                $totals['all_attack'] = ($totals['all_attack'] ?? 0.0) + round($stats['attack'] / 6000, 4);
                $totals['all_defense'] = ($totals['all_defense'] ?? 0.0) + round($stats['defense'] / 6000, 4);
            }
        }

        return $totals;
    }

    public function recruitState(City $city): HeroRecruitState
    {
        return HeroRecruitState::query()->firstOrCreate(
            ['city_id' => $city->id],
            [
                'advanced_pity' => 0,
                'monthly_gold_pulls' => 0,
                'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
            ],
        );
    }

    /** Current YYYY-MM month key in the city's kingdom timezone. */
    public function currentMonthKey(City $city, ?Carbon $now = null): string
    {
        $tz = $city->kingdom->timezone ?? 'UTC';

        return ($now ?? now())->copy()->setTimezone($tz)->format('Y-m');
    }

    /** Gold recruitment pulls used in the current kingdom month. */
    public function monthlyGoldPullsUsed(City $city, ?HeroRecruitState $state = null, ?Carbon $now = null): int
    {
        $state ??= $this->recruitState($city);
        $monthKey = $this->currentMonthKey($city, $now);

        return $state->monthly_gold_month === $monthKey ? (int) $state->monthly_gold_pulls : 0;
    }

    public function monthlyGoldPullsCap(): int
    {
        return (int) (GameConfig::heroesConfig()['monthly_gold_pulls_cap'] ?? 30);
    }

    public function heroOfTheMonth(): string
    {
        return (string) (GameConfig::heroesConfig()['hero_of_the_month'] ?? 'tariq_ibn_ziyad');
    }

    /**
     * Perform a recruitment pull on `basic` or `advanced` banner (free or gold).
     *
     * @return array{banner: string, hero_key: string, rarity: string, is_duplicate: bool, shards_gained: int, advanced_pity: int, monthly_gold_pulls: int}
     */
    public function pull(City $city, string $banner, bool $useFree, ?int $roll = null): array
    {
        if (! isset(GameConfig::heroBanners()[$banner])) {
            throw new GameRuleViolation('unknown_banner', "Unknown banner [{$banner}].");
        }

        return DB::transaction(function () use ($city, $banner, $useFree, $roll) {
            $city = City::query()->with('kingdom')->lockForUpdate()->findOrFail($city->id);

            if ($this->hallLevel($city) < 1) {
                throw new GameRuleViolation('no_hero_hall', 'Build the Hero Hall first.');
            }

            $bannerDef = GameConfig::heroBanner($banner);
            $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                [
                    'advanced_pity' => 0,
                    'monthly_gold_pulls' => 0,
                    'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                ],
            );

            $now = now();
            $monthKey = $this->currentMonthKey($city, $now);
            if ($state->monthly_gold_month !== $monthKey) {
                $state->monthly_gold_month = $monthKey;
                $state->monthly_gold_pulls = 0;
            }

            $freeCol = $banner === 'advanced' ? 'free_advanced_at' : 'free_basic_at';

            if ($useFree) {
                $readyAt = $state->{$freeCol};
                if ($readyAt !== null && $readyAt->isFuture()) {
                    throw new GameRuleViolation('free_recruit_not_ready', 'Free recruit is not ready yet.');
                }
                $state->{$freeCol} = $now->copy()->addHours((int) $bannerDef['free_cooldown_hours']);
            } else {
                // Enforce monthly gold pull cap (free pulls and event rewards do not count).
                $cap = $this->monthlyGoldPullsCap();
                if ($state->monthly_gold_pulls >= $cap) {
                    throw new GameRuleViolation('monthly_limit', "Monthly gold recruit limit ({$cap}) reached.");
                }

                $cost = (int) $bannerDef['gold_cost'];
                $wallet = UserWallet::query()->where('user_id', $city->user_id)->lockForUpdate()->firstOrFail();
                if ($wallet->gold < $cost) {
                    throw new GameRuleViolation('not_enough_gold', 'Not enough gold.');
                }
                $wallet->decrement('gold', $cost);
                $state->monthly_gold_pulls += 1;
            }

            $pityThreshold = (int) ($bannerDef['pity_threshold'] ?? 0);
            $guaranteedLegendary = $banner === 'advanced'
                && $pityThreshold > 0
                && ($state->advanced_pity + 1) >= $pityThreshold;

            $rarity = $guaranteedLegendary
                ? 'legendary'
                : $this->rollRarity($bannerDef['odds'], $roll);

            if ($banner === 'advanced') {
                $state->advanced_pity = $rarity === 'legendary' ? 0 : $state->advanced_pity + 1;
            }
            $state->save();

            $pickedKey = $this->pickHeroOfRarity($rarity, $banner);
            $hero = PlayerHero::query()->firstOrCreate(
                ['city_id' => $city->id, 'hero_key' => $pickedKey],
                ['recruited' => false, 'level' => 1, 'xp' => 0, 'stars' => 1, 'shards' => 0, 'status' => 'idle'],
            );

            $isDuplicate = (bool) $hero->recruited;
            $shardsGained = 0;

            if ($isDuplicate) {
                $shardsGained = (int) GameConfig::heroRarity($rarity)['duplicate_shards'];
                $hero->shards += $shardsGained;
            } else {
                $hero->recruited = true;
                $hero->level = 1;
                $hero->stars = 1;
            }
            $hero->save();

            $this->syncCityAfterHeroChange($city, $now);

            return [
                'banner' => $banner,
                'hero_key' => $pickedKey,
                'rarity' => $rarity,
                'is_duplicate' => $isDuplicate,
                'shards_gained' => $shardsGained,
                'advanced_pity' => $state->advanced_pity,
                'monthly_gold_pulls' => $state->monthly_gold_pulls,
            ];
        });
    }

    /** Convert $count universal shards (1:1) into shards for a specific hero. */
    public function convertUniversalShards(City $city, string $heroKey, int $count): PlayerHero
    {
        if (! isset(GameConfig::heroRoster()[$heroKey])) {
            throw new GameRuleViolation('unknown_hero', "Unknown hero [{$heroKey}].");
        }

        if ($count < 1) {
            throw new GameRuleViolation('invalid_count', 'Count must be at least 1.');
        }

        return DB::transaction(function () use ($city, $heroKey, $count) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                [
                    'advanced_pity' => 0,
                    'monthly_gold_pulls' => 0,
                    'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                ],
            );

            if ($state->universal_shards < $count) {
                throw new GameRuleViolation('not_enough_universal_shards', 'Not enough universal shards.');
            }

            $state->universal_shards -= $count;
            $state->save();

            $hero = PlayerHero::query()->firstOrCreate(
                ['city_id' => $city->id, 'hero_key' => $heroKey],
                ['recruited' => false, 'level' => 1, 'xp' => 0, 'stars' => 1, 'shards' => 0, 'status' => 'idle'],
            );
            $hero->shards += $count;
            $hero->save();

            return $hero;
        });
    }

    /** Recruit an unowned hero using accumulated shards. */
    public function summonFromShards(City $city, string $heroKey): PlayerHero
    {
        if (! isset(GameConfig::heroRoster()[$heroKey])) {
            throw new GameRuleViolation('unknown_hero', "Unknown hero [{$heroKey}].");
        }

        return DB::transaction(function () use ($city, $heroKey) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            if ($this->hallLevel($city) < 1) {
                throw new GameRuleViolation('no_hero_hall', 'Build the Hero Hall first.');
            }

            $def = GameConfig::heroDef($heroKey);
            $needed = (int) GameConfig::heroRarity($def['rarity'])['recruit_shards'];

            $hero = PlayerHero::query()
                ->where('city_id', $city->id)
                ->where('hero_key', $heroKey)
                ->lockForUpdate()
                ->first();

            if ($hero !== null && $hero->recruited) {
                throw new GameRuleViolation('hero_already_recruited', 'Hero is already recruited.');
            }

            if ($hero === null || $hero->shards < $needed) {
                throw new GameRuleViolation('not_enough_shards', "Needs {$needed} shards.");
            }

            $hero->shards -= $needed;
            $hero->recruited = true;
            $hero->level = 1;
            $hero->stars = 1;
            $hero->save();

            $this->syncCityAfterHeroChange($city);

            return $hero;
        });
    }

    /** Level up a recruited hero by 1 using Dinars (capped at Hero Hall level × 2). */
    public function levelUp(City $city, string $heroKey): PlayerHero
    {
        if (! isset(GameConfig::heroRoster()[$heroKey])) {
            throw new GameRuleViolation('unknown_hero', "Unknown hero [{$heroKey}].");
        }

        return DB::transaction(function () use ($city, $heroKey) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            if ($this->hallLevel($city) < 1) {
                throw new GameRuleViolation('no_hero_hall', 'Build the Hero Hall first.');
            }

            $hero = PlayerHero::query()
                ->where('city_id', $city->id)
                ->where('hero_key', $heroKey)
                ->lockForUpdate()
                ->first();

            if ($hero === null || ! $hero->recruited) {
                throw new GameRuleViolation('hero_not_recruited', 'Recruit this hero first.');
            }

            $cap = $this->levelCap($city);
            if ($hero->level >= $cap) {
                throw new GameRuleViolation('hero_level_capped', "Upgrade Hero Hall to raise the level cap above {$cap}.");
            }

            $dinarCost = $this->levelUpCost($hero->level);
            $live = $this->resources->current($city);
            if (($live['dinar']['amount'] ?? 0) < $dinarCost) {
                throw new GameRuleViolation('not_enough_resources', 'Not enough dinar.');
            }

            $this->resources->change($city, 'dinar', -$dinarCost, 'hero_level_up', $hero);

            $hero->level += 1;
            $hero->save();

            $this->syncCityAfterHeroChange($city);

            return $hero;
        });
    }

    /** Promote a recruited hero to the next star using shards. */
    public function starUp(City $city, string $heroKey): PlayerHero
    {
        if (! isset(GameConfig::heroRoster()[$heroKey])) {
            throw new GameRuleViolation('unknown_hero', "Unknown hero [{$heroKey}].");
        }

        return DB::transaction(function () use ($city, $heroKey) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);

            $hero = PlayerHero::query()
                ->where('city_id', $city->id)
                ->where('hero_key', $heroKey)
                ->lockForUpdate()
                ->first();

            if ($hero === null || ! $hero->recruited) {
                throw new GameRuleViolation('hero_not_recruited', 'Recruit this hero first.');
            }

            $def = GameConfig::heroDef($heroKey);
            $needed = $this->starUpCost($def['rarity'], $hero->stars);
            if ($needed === null) {
                throw new GameRuleViolation('hero_max_stars', 'Hero is already at 5 stars.');
            }

            if ($hero->shards < $needed) {
                throw new GameRuleViolation('not_enough_shards', "Needs {$needed} shards.");
            }

            $hero->shards -= $needed;
            $hero->stars += 1;
            $hero->save();

            $this->syncCityAfterHeroChange($city);

            return $hero;
        });
    }

    /** @param array<string, int> $odds */
    private function rollRarity(array $odds, ?int $forcedRoll = null): string
    {
        $total = array_sum($odds);
        $pick = $forcedRoll !== null ? max(1, min($total, $forcedRoll)) : random_int(1, $total);
        $cursor = 0;

        foreach ($odds as $rarity => $weight) {
            $cursor += (int) $weight;
            if ($pick <= $cursor) {
                return (string) $rarity;
            }
        }

        return 'common';
    }

    /** Pick a hero of $rarity; on the advanced banner, Hero of the Month gets boosted weight. */
    private function pickHeroOfRarity(string $rarity, string $banner): string
    {
        $pool = collect(GameConfig::heroRoster())
            ->filter(fn (array $def) => $def['rarity'] === $rarity)
            ->keys()
            ->values();

        $featured = $this->heroOfTheMonth();
        $featuredWeight = max(1, (int) (GameConfig::heroesConfig()['hero_of_the_month_weight'] ?? 3));

        $weights = [];
        foreach ($pool as $key) {
            $weights[$key] = ($banner === 'advanced' && $key === $featured) ? $featuredWeight : 1;
        }

        $total = array_sum($weights);
        $pick = random_int(1, $total);
        $cursor = 0;

        foreach ($weights as $key => $w) {
            $cursor += $w;
            if ($pick <= $cursor) {
                return (string) $key;
            }
        }

        return (string) $pool->first();
    }

    private function syncCityAfterHeroChange(City $city, ?Carbon $now = null): void
    {
        $city->power = app(BuildingService::class)->powerOf($city)
            + app(TroopService::class)->troopPower($city)
            + app(ResearchService::class)->researchPower($city)
            + $this->heroPower($city);
        $city->save();

        $this->resources->recalculate($city, $now ?? now());
    }
}
