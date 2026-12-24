<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\MapService;
use App\Game\Services\MarchService;
use App\Game\Services\ShieldService;
use App\Http\Controllers\Controller;
use App\Http\Resources\CityResource;
use App\Models\MapTile;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class MapController extends Controller
{
    /** GET /api/v1/map/chunk?x=..&y=.. — sparse world map chunk centered on (x, y). */
    public function chunk(Request $request, MapService $map, MarchService $marches): JsonResponse
    {
        $city = CityController::cityOf($request);
        $marches->finishDue($city);

        $x = $request->query('x') !== null ? (int) $request->query('x') : (int) $city->x;
        $y = $request->query('y') !== null ? (int) $request->query('y') : (int) $city->y;

        return response()->json($map->chunk($city, $x, $y));
    }

    /** POST /api/v1/map/march — dispatch a gather, PvE, or PvP march. */
    public function march(Request $request, MarchService $marches): JsonResponse
    {
        $data = $request->validate([
            'to_x' => ['required', 'integer', 'min:0'],
            'to_y' => ['required', 'integer', 'min:0'],
            'purpose' => ['required', 'string', 'in:gather,attack_pve,attack_city'],
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
            'formation' => ['nullable', 'string'],
            'hero_id' => ['nullable', 'integer'],
        ]);

        $city = CityController::cityOf($request);
        $march = $marches->dispatch(
            $city,
            (int) $data['to_x'],
            (int) $data['to_y'],
            $data['purpose'],
            $data['troops'],
            $data['formation'] ?? 'balanced',
            isset($data['hero_id']) ? (int) $data['hero_id'] : null,
        );

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'march' => [
                    'id' => $march->id,
                    'purpose' => $march->purpose,
                    'status' => $march->status,
                    'to_x' => $march->to_x,
                    'to_y' => $march->to_y,
                    'departs_at' => $march->departs_at->toIso8601String(),
                    'arrives_at' => $march->arrives_at->toIso8601String(),
                ],
            ],
        ));
    }

    /** POST /api/v1/map/scout — scout a player city tile (drops scouter's shield). */
    public function scout(Request $request, MapService $map): JsonResponse
    {
        $data = $request->validate([
            'tile_id' => ['required', 'integer'],
        ]);

        $city = CityController::cityOf($request);
        $tile = MapTile::query()->findOrFail((int) $data['tile_id']);
        $report = $map->scout($city, $tile);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['scout' => $report],
        ));
    }

    /** POST /api/v1/city/shield — raise a shield: body tier = 8h | 24h | 3d, source = item | gold. */
    public function shield(Request $request, ShieldService $shields): CityResource
    {
        $data = $request->validate([
            'tier' => ['required', 'string'],
            'source' => ['sometimes', 'string', 'in:item,gold'],
        ]);

        $city = CityController::cityOf($request);
        ($data['source'] ?? 'gold') === 'item'
            ? $shields->useItem($city, $data['tier'])
            : $shields->buy($city, $data['tier']);

        return CityController::present($city);
    }
}
