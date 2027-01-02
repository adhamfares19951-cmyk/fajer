<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Domain\BattleSimulator;
use App\Game\Domain\BattleSummary;
use App\Game\Exceptions\GameRuleViolation;
use App\Models\BattleReport;
use App\Models\City;
use App\Models\PlayerHero;
use App\Models\Troop;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * Orchestrates free battle simulation, PvE practice skirmishes, and saved battle reports (CLAUDE.md §10).
 */
class BattleService
{
    public function __construct(
        private readonly BonusResolver $bonuses,
        private readonly ResourceService $resources,
        private readonly TroopService $troops,
        private readonly EmirService $emir,
    ) {}

    /**
     * Free battle simulation (no troops lost, no report saved).
     *
     * @param  list<array{type: string, tier: int, count: int}>  $attackerTroops
     * @param  list<array{type: string, tier: int, count: int}>|null  $defenderTroops
     * @return array<string, mixed>
     */
    public function simulate(
        City $city,
        array $attackerTroops,
        string $formation,
        ?int $heroId = null,
        ?string $presetKey = null,
        ?array $defenderTroops = null,
        string $defenderFormation = 'balanced',
        string $mode = 'pve',
        ?int $seed = null,
    ): array {
        $cfg = GameConfig::battleConfig();
        $this->assertValidFormation($formation, $cfg);

        if ($presetKey !== null) {
            if (! isset($cfg['practice_presets'][$presetKey])) {
                throw new GameRuleViolation('unknown_preset', "Unknown preset [{$presetKey}].");
            }
            $preset = $cfg['practice_presets'][$presetKey];
            $defenderTroops = $preset['troops'];
            $defenderFormation = (string) $preset['formation'];
            $mode = 'pve';
        }

        if (empty($attackerTroops) || empty($defenderTroops)) {
            throw new GameRuleViolation('empty_army', 'Both sides need at least one troop.');
        }

        $context = $this->resolveHeroContext($city, $heroId);
        $this->resources->syncHungry($city);

        $hospitalFree = max(0, $this->troops->hospitalCapacity($city) - (int) $city->troops()->sum('wounded'));

        return BattleSimulator::run(
            [
                'troops' => $attackerTroops,
                'formation' => $formation,
                'bonuses' => $this->bonuses->all($city, $context),
                'hungry' => (bool) $city->hungry,
                'hospital_free' => $hospitalFree,
            ],
            [
                'troops' => $defenderTroops,
                'formation' => $defenderFormation,
                'bonuses' => [],
                'hungry' => false,
                'hospital_free' => 0,
            ],
            $cfg,
            mode: $mode,
            seed: $seed,
        );
    }

    /**
     * Run a real PvE practice skirmish against a bandit preset:
     * validates owned troops, settles resources, applies wounded (0% dead in PvE),
     * awards Emir XP on victory, and saves a BattleReport.
     *
     * @param  list<array{type: string, tier: int, count: int}>  $attackerTroops
     */
    public function practiceBattle(
        City $city,
        array $attackerTroops,
        string $formation,
        ?int $heroId,
        string $presetKey,
        ?int $seed = null,
    ): BattleReport {
        $cfg = GameConfig::battleConfig();
        $this->assertValidFormation($formation, $cfg);

        if (! isset($cfg['practice_presets'][$presetKey])) {
            throw new GameRuleViolation('unknown_preset', "Unknown preset [{$presetKey}].");
        }

        $preset = $cfg['practice_presets'][$presetKey];
        $normalized = $this->mergeInputTroops($attackerTroops);
        if ($normalized === []) {
            throw new GameRuleViolation('empty_army', 'Select at least one troop.');
        }

        return DB::transaction(function () use ($city, $normalized, $formation, $heroId, $presetKey, $preset, $cfg, $seed) {
            $city = City::query()->lockForUpdate()->findOrFail($city->id);
            $this->resources->settle($city);
            $this->resources->syncHungry($city);

            // Verify city owns all dispatched troops.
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
            }

            $context = $this->resolveHeroContext($city, $heroId);
            $hospitalFree = max(0, $this->troops->hospitalCapacity($city) - (int) $city->troops()->sum('wounded'));

            $result = BattleSimulator::run(
                [
                    'troops' => $normalized,
                    'formation' => $formation,
                    'bonuses' => $this->bonuses->all($city, $context),
                    'hungry' => (bool) $city->hungry,
                    'hospital_free' => $hospitalFree,
                ],
                [
                    'troops' => $preset['troops'],
                    'formation' => (string) $preset['formation'],
                    'bonuses' => [],
                    'hungry' => false,
                    'hospital_free' => 0,
                ],
                $cfg,
                mode: 'pve',
                seed: $seed,
            );

            // Apply attacker wounded/dead to city troops.
            foreach ($result['attacker']['stacks'] as $stack) {
                $wounded = (int) $stack['wounded'];
                $dead = (int) $stack['dead'];
                $totalLost = $wounded + $dead;
                if ($totalLost <= 0) {
                    continue;
                }

                $row = Troop::query()
                    ->where('city_id', $city->id)
                    ->where('type', $stack['type'])
                    ->where('tier', $stack['tier'])
                    ->lockForUpdate()
                    ->firstOrFail();

                $row->count = max(0, $row->count - $totalLost);
                $row->wounded += $wounded;
                $row->save();
            }

            $xpGained = 0;
            if ($result['winner'] === 'attacker') {
                $xpGained = (int) ($preset['xp_reward'] ?? 0);
                if ($xpGained > 0) {
                    $this->emir->addXp($city, $xpGained);
                }
            }

            $this->emir->syncCityPower($city);
            $this->resources->recalculate($city);

            $heroKey = isset($context['hero_id'])
                ? PlayerHero::query()->where('id', $context['hero_id'])->value('hero_key')
                : null;
            $reasons = BattleSummary::reasons(
                $result['attacker'],
                $result['defender'],
                [
                    'winner' => $result['winner'],
                    'attacker_hero_key' => $heroKey,
                    'attacker_hungry' => (bool) $city->hungry,
                ],
                $cfg,
                GameConfig::mailConfig()['reason_thresholds'] ?? [],
            );

            $report = BattleReport::create([
                'attacker_city_id' => $city->id,
                'defender_city_id' => null,
                'mode' => 'pve',
                'target_label' => $presetKey,
                'seed' => $result['seed'],
                'winner' => $result['winner'],
                'input' => [
                    'formation' => $formation,
                    'hero_id' => $context['hero_id'] ?? null,
                    'troops' => $normalized,
                ],
                'result' => [
                    'attacker' => $result['attacker'],
                    'defender' => $result['defender'],
                    'xp_gained' => $xpGained,
                    'attacker_hero_key' => $heroKey,
                    'reasons' => $reasons,
                ],
                'round_log' => $result['round_log'],
            ]);

            app(BattleRecordService::class)->record($report);

            app(MailService::class)->sendBattleMail($city, $report, 'attacker', [
                'opponent' => $presetKey,
                'attacker_name' => $city->name,
                'defender_name' => $presetKey,
                'attacker_coords' => ['x' => $city->x, 'y' => $city->y],
                'attacker_hero_key' => $heroKey,
            ]);

            return $report;
        });
    }

    /** @return Collection<int, BattleReport> */
    public function reportsFor(City $city, int $limit = 20): Collection
    {
        return BattleReport::query()
            ->with(['attackerCity', 'defenderCity'])
            ->where(function ($q) use ($city) {
                $q->where('attacker_city_id', $city->id)
                    ->orWhere('defender_city_id', $city->id);
            })
            ->orderByDesc('id')
            ->limit($limit)
            ->get();
    }

    /** @param array<string, mixed> $cfg */
    private function assertValidFormation(string $formation, array $cfg): void
    {
        if (! isset($cfg['formations'][$formation])) {
            throw new GameRuleViolation('unknown_formation', "Unknown formation [{$formation}].");
        }
    }

    /** @return array<string, mixed> */
    private function resolveHeroContext(City $city, ?int $heroId): array
    {
        if ($heroId === null) {
            return [];
        }

        $hero = PlayerHero::query()
            ->where('city_id', $city->id)
            ->where('id', $heroId)
            ->where('recruited', true)
            ->first();

        if ($hero === null) {
            throw new GameRuleViolation('hero_not_recruited', 'Selected hero is not recruited.');
        }

        return ['hero_id' => $hero->id];
    }

    /**
     * @param  list<array{type: string, tier: int, count: int}>  $troops
     * @return list<array{type: string, tier: int, count: int}>
     */
    private function mergeInputTroops(array $troops): array
    {
        $merged = [];
        foreach ($troops as $row) {
            $type = (string) ($row['type'] ?? '');
            $tier = (int) ($row['tier'] ?? 1);
            $count = (int) ($row['count'] ?? 0);
            if ($count <= 0 || ! in_array($type, GameConfig::troopTypes(), true)) {
                continue;
            }
            $k = "{$type}:{$tier}";
            if (! isset($merged[$k])) {
                $merged[$k] = ['type' => $type, 'tier' => $tier, 'count' => 0];
            }
            $merged[$k]['count'] += $count;
        }

        return array_values($merged);
    }
}
