<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BattleService;
use App\Http\Controllers\Controller;
use App\Models\BattleReport;
use App\Models\City;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class BattleController extends Controller
{
    /** POST /api/v1/city/battle/simulate — free simulation preview (no troops lost). */
    public function simulate(Request $request, BattleService $battles): JsonResponse
    {
        $data = $request->validate([
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
            'formation' => ['sometimes', 'string'],
            'hero_id' => ['sometimes', 'nullable', 'integer'],
            'preset_key' => ['sometimes', 'nullable', 'string'],
            'enemy_troops' => ['sometimes', 'array'],
            'enemy_formation' => ['sometimes', 'string'],
            'seed' => ['sometimes', 'nullable', 'integer'],
        ]);

        $city = CityController::cityOf($request);

        $sim = $battles->simulate(
            $city,
            $data['troops'],
            (string) ($data['formation'] ?? 'balanced'),
            isset($data['hero_id']) ? (int) $data['hero_id'] : null,
            $data['preset_key'] ?? null,
            $data['enemy_troops'] ?? null,
            (string) ($data['enemy_formation'] ?? 'balanced'),
            'pve',
            isset($data['seed']) ? (int) $data['seed'] : null,
        );

        return response()->json(['simulation' => $sim]);
    }

    /** POST /api/v1/city/battle/practice — real PvE battle vs preset bandits, saves report. */
    public function practice(Request $request, BattleService $battles): JsonResponse
    {
        $data = $request->validate([
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
            'formation' => ['sometimes', 'string'],
            'hero_id' => ['sometimes', 'nullable', 'integer'],
            'preset_key' => ['required', 'string'],
        ]);

        $city = CityController::cityOf($request);

        $report = $battles->practiceBattle(
            $city,
            $data['troops'],
            (string) ($data['formation'] ?? 'balanced'),
            isset($data['hero_id']) ? (int) $data['hero_id'] : null,
            $data['preset_key'],
        );

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['report' => self::formatReport($report, $city)],
        ));
    }

    /** GET /api/v1/city/battle/reports */
    public function reports(Request $request, BattleService $battles): JsonResponse
    {
        $city = CityController::cityOf($request);
        $list = $battles->reportsFor($city)->map(fn (BattleReport $r) => self::formatReport($r, $city))->values();

        return response()->json(['reports' => $list]);
    }

    /**
     * `winner` is about the battle; `side` and `outcome` are about the player who is reading.
     *
     * @return array<string, mixed>
     */
    private static function formatReport(BattleReport $r, City $viewer): array
    {
        $side = $r->defender_city_id === $viewer->id ? 'defender' : 'attacker';
        $outcome = match ($r->winner) {
            'draw' => 'draw',
            $side => 'victory',
            default => 'defeat',
        };

        return [
            'id' => $r->id,
            'mode' => $r->mode,
            'target_label' => $r->target_label,
            'seed' => $r->seed,
            'winner' => $r->winner,
            'side' => $side,
            'outcome' => $outcome,
            'opponent' => $side === 'defender' ? $r->attackerCity?->name : $r->defenderCity?->name,
            'loot' => (object) ($r->result['loot'] ?? []),
            'attacker' => $r->result['attacker'] ?? [],
            'defender' => $r->result['defender'] ?? [],
            'xp_gained' => (int) ($r->result['xp_gained'] ?? 0),
            'reasons' => $r->result['reasons'] ?? [],
            'round_log' => $r->round_log,
            'created_at' => $r->created_at?->toIso8601String(),
        ];
    }
}
