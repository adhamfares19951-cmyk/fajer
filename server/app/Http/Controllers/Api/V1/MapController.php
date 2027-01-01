<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Config\GameConfig;
use App\Game\Services\ArmyPresetService;
use App\Game\Services\MapFavoriteService;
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

    /** GET /api/v1/map/search — find nearest matching resource or enemy tiles in the city's kingdom. */
    public function search(Request $request, MapService $map): JsonResponse
    {
        $data = $request->validate([
            'type' => ['required', 'string', 'in:resource,enemy,big_raider_camp'],
            'level' => ['required', 'integer', 'min:1', 'max:50'],
            'resource' => ['nullable', 'string', 'in:'.implode(',', GameConfig::resourceTypes())],
        ]);

        $city = CityController::cityOf($request);

        return response()->json([
            'results' => $map->search(
                $city,
                $data['type'],
                (int) $data['level'],
                $data['type'] === 'resource' ? ($data['resource'] ?? null) : null,
            ),
        ]);
    }

    /** GET /api/v1/map/favorites — list saved favorite coordinates for the current city. */
    public function favorites(Request $request, MapFavoriteService $favorites): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json([
            'favorites' => $favorites->list($city),
            'max' => $favorites->maxFavorites(),
        ]);
    }

    /** POST /api/v1/map/favorites — save or update a favorite coordinate. */
    public function addFavorite(Request $request, MapFavoriteService $favorites): JsonResponse
    {
        $data = $request->validate([
            'x' => ['required', 'integer'],
            'y' => ['required', 'integer'],
            'label' => ['nullable', 'string', 'max:40'],
        ]);

        $city = CityController::cityOf($request);
        $fav = $favorites->addOrUpdate($city, (int) $data['x'], (int) $data['y'], $data['label'] ?? null);

        return response()->json([
            'favorite' => $fav,
            'favorites' => $favorites->list($city),
            'max' => $favorites->maxFavorites(),
        ]);
    }

    /** DELETE /api/v1/map/favorites/{id} — remove a saved favorite belonging to the current city. */
    public function deleteFavorite(Request $request, int $id, MapFavoriteService $favorites): JsonResponse
    {
        $city = CityController::cityOf($request);
        $favorites->delete($city, $id);

        return response()->json([
            'favorites' => $favorites->list($city),
            'max' => $favorites->maxFavorites(),
        ]);
    }

    /** POST /api/v1/map/march — dispatch a gather, PvE, or PvP march. */
    public function march(Request $request, MarchService $marches): JsonResponse
    {
        $data = $request->validate([
            'to_x' => ['required', 'integer', 'min:0'],
            'to_y' => ['required', 'integer', 'min:0'],
            'purpose' => ['required', 'string', 'in:gather,attack_pve,attack_city,reinforce'],
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
            'formation' => ['nullable', 'string'],
            'hero_id' => ['nullable', 'integer'],
            'request_id' => ['nullable', 'string', 'max:64'],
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
            $data['request_id'] ?? null,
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

    /** POST /api/v1/map/march/preview — read-only travel time, load, and slot count preview. */
    public function preview(Request $request, MarchService $marches): JsonResponse
    {
        $data = $request->validate([
            'to_x' => ['required', 'integer', 'min:0'],
            'to_y' => ['required', 'integer', 'min:0'],
            'purpose' => ['required', 'string', 'in:gather,attack_pve,attack_city,reinforce'],
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
            'formation' => ['nullable', 'string'],
            'hero_id' => ['nullable', 'integer'],
        ]);

        $city = CityController::cityOf($request);

        return response()->json($marches->preview(
            $city,
            (int) $data['to_x'],
            (int) $data['to_y'],
            $data['purpose'],
            $data['troops'],
            $data['formation'] ?? 'balanced',
            isset($data['hero_id']) ? (int) $data['hero_id'] : null,
        ));
    }

    /** POST /api/v1/map/march/{id}/recall — recall a marching army belonging to the current city. */
    public function recall(Request $request, int $id, MarchService $marches): JsonResponse
    {
        $city = CityController::cityOf($request);
        $march = $marches->recall($city, $id);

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
                    'returns_at' => $march->returns_at?->toIso8601String(),
                ],
            ],
        ));
    }

    /** GET /api/v1/map/army-presets — list the city's saved army composition slots (1..3). */
    public function armyPresets(Request $request, ArmyPresetService $presets): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json([
            'presets' => $presets->list($city),
        ]);
    }

    /** PUT /api/v1/map/army-presets/{slot} — save an army composition template in slot 1..3. */
    public function saveArmyPreset(Request $request, int $slot, ArmyPresetService $presets): JsonResponse
    {
        $data = $request->validate([
            'name' => ['nullable', 'string', 'max:40'],
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $saved = $presets->save($city, $slot, $data['troops'], $data['name'] ?? null);

        return response()->json([
            'preset' => $saved,
            'presets' => $presets->list($city),
        ]);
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
