<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\City;
use App\Models\HeroRecruitState;
use App\Models\InventoryItem;
use App\Models\PlayerHero;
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
        return GameConfig::heroLevelCapForHall($this->hallLevel($city));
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
     * Displayed hero power (night 2, stage 5):
     *   the old power + round(hero_full_power[rarity] × (level / 100)⁴ × hero_star_power[stars]).
     *
     * At level 100 and five stars the 26 heroes add up to 132,000,000. A star multiplier
     * above 1.00 (a later batch) is multiplied in as it is; nothing here is capped.
     * heroPower() above stays the battle estimate and is never changed.
     */
    public function displayedHeroPower(City $city): int
    {
        $config = GameConfig::powerConfig();
        $full = (array) ($config['hero_full_power'] ?? []);
        $starPower = (array) ($config['hero_star_power'] ?? []);
        $total = 0;

        foreach ($city->heroes()->where('recruited', true)->get() as $hero) {
            $stars = (int) $hero->stars;
            $level = max(1, (int) $hero->level);
            $rarity = (string) (GameConfig::heroDef($hero->hero_key)['rarity'] ?? 'common');
            $fullPower = (float) ($full[$rarity] ?? 0.0);
            $star = (float) ($starPower[$stars] ?? 1.0);

            $total += $this->statsFor($hero->hero_key, $level, $stars)['power']
                + (int) round($fullPower * (($level / 100) ** 4) * $star);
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
                'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
            ],
        );
    }

    /** Grant non-monetized summon seals (earned via quests, events, hunt, alliance). */
    public function grantSummonSeals(City $city, int $count): int
    {
        if ($count <= 0) {
            return (int) $this->recruitState($city)->summon_seals;
        }

        $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
            ['city_id' => $city->id],
            [
                'advanced_pity' => 0,
                'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
            ],
        );

        $state->summon_seals += $count;
        $state->save();

        return (int) $state->summon_seals;
    }

    public function heroOfTheMonth(): string
    {
        return (string) (GameConfig::heroesConfig()['hero_of_the_month'] ?? 'tariq_ibn_ziyad');
    }

    /**
     * Perform a recruitment pull on `basic` or `advanced` banner (free cooldown or summon_seal ONLY — never gold).
     *
     * @return array{banner: string, hero_key: string, rarity: string, is_duplicate: bool, shards_gained: int, advanced_pity: int, summon_seals: int}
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
                    'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                    'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                ],
            );

            $now = now();
            $freeCol = $banner === 'advanced' ? 'free_advanced_at' : 'free_basic_at';

            if ($useFree) {
                $readyAt = $state->{$freeCol};
                if ($readyAt !== null && $readyAt->isFuture()) {
                    throw new GameRuleViolation('free_recruit_not_ready', 'Free recruit is not ready yet.');
                }
                $state->{$freeCol} = $now->copy()->addHours((int) $bannerDef['free_cooldown_hours']);
            } else {
                $cost = (int) $bannerDef['seal_cost'];
                if ($state->summon_seals < $cost) {
                    throw new GameRuleViolation('not_enough_summon_seals', "Needs {$cost} summon seals.");
                }
                $state->summon_seals -= $cost;
            }

            $pityThreshold = (int) ($bannerDef['pity_threshold'] ?? 0);
            $guaranteedLegendary = $banner === 'advanced'
                && $pityThreshold > 0
                && ($state->advanced_pity + 1) >= $pityThreshold;

            // Batch 11: the first pull of a city gives the same configured hero to every player.
            $guaranteed = GameConfig::tutorialConfig()['guaranteed_hero'] ?? null;
            $firstHero = ! $guaranteedLegendary && ! $state->first_pull_done ? ($guaranteed['hero_key'] ?? null) : null;
            $state->first_pull_done = true;

            $rarity = match (true) {
                $firstHero !== null => (string) GameConfig::heroDef($firstHero)['rarity'],
                $guaranteedLegendary => 'legendary',
                default => $this->rollRarity($bannerDef['odds'], $roll),
            };

            if ($banner === 'advanced' && ($firstHero === null || ($guaranteed['affects_pity'] ?? true))) {
                $state->advanced_pity = $rarity === 'legendary' ? 0 : $state->advanced_pity + 1;
            }
            $state->save();

            $pickedKey = $firstHero ?? $this->pickHeroOfRarity($rarity, $banner, $city, $guaranteedLegendary);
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
                'summon_seals' => (int) $state->summon_seals,
            ];
        });
    }

    public function currentKingdomWeek(City $city, ?Carbon $now = null): string
    {
        $tz = $city->kingdom?->timezone ?: 'Asia/Riyadh';

        return ($now ?? now())->copy()->tz($tz)->format('o-\WW');
    }

    public function legendaryUniversalWeeklyUsed(City $city, ?HeroRecruitState $state = null, ?Carbon $now = null): int
    {
        $state ??= $this->recruitState($city);
        $week = $this->currentKingdomWeek($city, $now);

        return $state->legendary_univ_week === $week ? (int) $state->legendary_univ_used : 0;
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
            $city = City::query()->with('kingdom')->lockForUpdate()->findOrFail($city->id);

            $state = HeroRecruitState::query()->lockForUpdate()->firstOrCreate(
                ['city_id' => $city->id],
                [
                    'advanced_pity' => 0,
                    'universal_shards' => (int) (GameConfig::heroesConfig()['starting_universal_shards'] ?? 10),
                    'summon_seals' => (int) (GameConfig::heroesConfig()['starting_summon_seals'] ?? 5),
                ],
            );

            if ($state->universal_shards < $count) {
                throw new GameRuleViolation('not_enough_universal_shards', 'Not enough universal shards.');
            }

            $def = GameConfig::heroDef($heroKey);
            $legCap = (int) (GameConfig::heroesConfig()['legendary_universal_weekly_cap'] ?? 10);
            if (($def['rarity'] ?? '') === 'legendary' && $legCap > 0) {
                $week = $this->currentKingdomWeek($city);
                $used = $state->legendary_univ_week === $week ? (int) $state->legendary_univ_used : 0;
                if ($used + $count > $legCap) {
                    throw new GameRuleViolation(
                        'legendary_weekly_cap',
                        "Weekly universal shard limit for legendary heroes is {$legCap} ({$used}/{$legCap} used)."
                    );
                }
                $state->legendary_univ_week = $week;
                $state->legendary_univ_used = $used + $count;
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
    /** XP still needed to reach the next level (1 dinar = 1 xp). */
    public function xpNeeded(PlayerHero $hero): int
    {
        return $this->levelUpCost((int) $hero->level);
    }

    /** Dinar left to pay for the next level after the xp already stored on the hero. */
    public function levelUpDinar(PlayerHero $hero): int
    {
        return max(0, $this->xpNeeded($hero) - max(0, (int) $hero->xp));
    }

    /**
     * Spend training books on one hero (night 2, stage 3).
     *
     * @param array<string, int> $items item key => how many the player wants to use
     * @return array<string, mixed>
     */
    public function useBooks(City $city, string $heroKey, array $items): array
    {
        return DB::transaction(fn (): array => $this->applyBooks($city, $heroKey, $items, false));
    }

    /**
     * What the books would do, without changing a single row.
     *
     * @param array<string, int> $items
     * @return array<string, mixed>
     */
    public function previewBooks(City $city, string $heroKey, array $items): array
    {
        return $this->applyBooks($city, $heroKey, $items, true);
    }

    /** @param array<string, int> $items @return array<string, mixed> */
    private function applyBooks(City $city, string $heroKey, array $items, bool $dryRun): array
    {
        if (! isset(GameConfig::heroRoster()[$heroKey])) {
            throw new GameRuleViolation('unknown_hero', "Unknown hero [{$heroKey}].");
        }

        $catalog = GameConfig::itemsConfig()['catalog'] ?? [];
        $wanted = [];
        foreach ($items as $itemKey => $quantity) {
            $def = $catalog[$itemKey] ?? null;
            if ($def === null || ($def['category'] ?? '') !== 'hero_book') {
                throw new GameRuleViolation('invalid_item', "Item [{$itemKey}] is not a training book.");
            }
            $quantity = (int) $quantity;
            if ($quantity <= 0) {
                throw new GameRuleViolation('invalid_item_quantity', 'Quantity must be a positive number.');
            }
            $wanted[$itemKey] = $quantity;
        }

        if ($wanted === []) {
            throw new GameRuleViolation('invalid_request', 'Choose at least one book.');
        }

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

        $rows = InventoryItem::query()
            ->where('city_id', $city->id)
            ->whereIn('item_key', array_keys($wanted))
            ->lockForUpdate()
            ->get()
            ->keyBy('item_key');

        foreach (array_keys($wanted) as $itemKey) {
            if ((int) ($rows[$itemKey]->quantity ?? 0) < $wanted[$itemKey]) {
                throw new GameRuleViolation('not_enough_items', "Not enough of [{$itemKey}].");
            }
        }

        $levelBefore = (int) $hero->level;
        $powerBefore = $this->statsFor($heroKey, $levelBefore, (int) $hero->stars)['power'];
        $level = $levelBefore;
        $xp = max(0, (int) $hero->xp);
        $used = [];

        // Biggest book first, and stop the moment the hero reaches the hall cap.
        $order = array_keys($wanted);
        usort($order, static fn (string $a, string $b): int => (int) $catalog[$b]['hero_xp'] <=> (int) $catalog[$a]['hero_xp']);

        foreach ($order as $itemKey) {
            $remaining = $wanted[$itemKey];
            while ($remaining > 0 && $level < $cap) {
                $xp += (int) $catalog[$itemKey]['hero_xp'];
                $remaining--;
                $used[$itemKey] = ($used[$itemKey] ?? 0) + 1;

                while ($level < $cap && $xp >= $this->levelUpCost($level)) {
                    $xp -= $this->levelUpCost($level);
                    $level++;
                }
            }
        }

        if (! $dryRun) {
            foreach ($used as $itemKey => $count) {
                InventoryItem::query()
                    ->where('city_id', $city->id)
                    ->where('item_key', $itemKey)
                    ->decrement('quantity', $count);
            }

            $hero->level = $level;
            $hero->xp = $xp;
            $hero->save();

            $this->syncCityAfterHeroChange($city);
        }

        return [
            'level_before' => $levelBefore,
            'level_after' => $level,
            'xp' => $xp,
            'xp_needed' => $level < $cap ? $this->levelUpCost($level) : 0,
            'books_used' => $used,
            'power_before' => (int) $powerBefore,
            'power_after' => (int) $this->statsFor($heroKey, $level, (int) $hero->stars)['power'],
        ];
    }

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

            $needed = $this->levelUpCost((int) $hero->level);
            $storedXp = max(0, (int) $hero->xp);

            // Stored training xp covers the level: it goes up for free.
            if ($storedXp >= $needed) {
                $hero->xp = $storedXp - $needed;
                $hero->level = (int) $hero->level + 1;
                $hero->save();

                $this->syncCityAfterHeroChange($city);

                return $hero;
            }

            $dinarCost = $needed - $storedXp;
            $live = $this->resources->current($city);
            if (($live['dinar']['amount'] ?? 0) < $dinarCost) {
                throw new GameRuleViolation('not_enough_resources', 'Not enough dinar.');
            }

            $this->resources->change($city, 'dinar', -$dinarCost, 'hero_level_up', $hero);

            $hero->xp = 0;
            $hero->level = (int) $hero->level + 1;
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
        GameConfig::assertProbabilityTable($odds, 'hero_banner');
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

    /**
     * Pick a hero of $rarity; on the advanced banner, Hero of the Month gets boosted weight.
     * Smart Pity (Milestone 17): when advanced pity triggers, guarantee a Legendary from an
     * army troop type (infantry/cavalry/archer/siege) for which the city does not yet own a
     * recruited Legendary. If the city already owns all 4 army-type Legendaries, pick any Legendary.
     */
    private function pickHeroOfRarity(string $rarity, string $banner, ?City $city = null, bool $guaranteedLegendary = false): string
    {
        $roster = GameConfig::heroRoster();
        $pool = collect($roster)
            ->filter(fn (array $def) => $def['rarity'] === $rarity)
            ->keys()
            ->values();

        if ($guaranteedLegendary && $rarity === 'legendary' && $city !== null) {
            $armyTypes = ['infantry', 'cavalry', 'archer', 'siege'];
            $ownedKeys = $city->heroes()->where('recruited', true)->pluck('hero_key')->all();
            $ownedArmyLegTypes = [];
            foreach ($ownedKeys as $k) {
                $def = $roster[$k] ?? null;
                if ($def !== null
                    && ($def['rarity'] ?? '') === 'legendary'
                    && ($def['scope'] ?? '') === 'march'
                    && in_array($def['troop_type'] ?? '', $armyTypes, true)
                ) {
                    $ownedArmyLegTypes[$def['troop_type']] = true;
                }
            }

            $missingTypes = array_values(array_diff($armyTypes, array_keys($ownedArmyLegTypes)));
            if (! empty($missingTypes)) {
                $smartPool = collect($roster)
                    ->filter(fn (array $def) => ($def['rarity'] ?? '') === 'legendary'
                        && ($def['scope'] ?? '') === 'march'
                        && in_array($def['troop_type'] ?? '', $missingTypes, true))
                    ->keys()
                    ->values();
                if ($smartPool->isNotEmpty()) {
                    $pool = $smartPool;
                }
            }
        }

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
        app(CityPowerService::class)->sync($city);

        $this->resources->recalculate($city, $now ?? now());
    }
}
