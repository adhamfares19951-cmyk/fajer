<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\MarchService;
use App\Http\Controllers\Controller;
use App\Models\City;
use App\Models\March;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ReinforcementController extends Controller
{
    /** GET /api/v1/alliance/reinforcements — Embassy reinforcement overview (incoming, garrisoned, outgoing). */
    public function index(Request $request, MarchService $marches): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json([
            'reinforcements' => $marches->presentReinforcements($city),
        ]);
    }

    /** GET /api/v1/alliance/reinforcements/target/{cityId} — ally Embassy capacity before sending. */
    public function targetCapacity(Request $request, int $cityId, MarchService $marches): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json([
            'target' => $marches->targetReinforcementCapacity($city, $cityId),
        ]);
    }

    /** POST /api/v1/alliance/reinforcements/send — send ally reinforcement troops (no hero, no siege). */
    public function send(Request $request, MarchService $marches): JsonResponse
    {
        $data = $request->validate([
            'target_city_id' => ['required', 'integer'],
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
            'hero_id' => ['nullable', 'integer'],
            'request_id' => ['nullable', 'string', 'max:64'],
        ]);

        $city = CityController::cityOf($request);
        $target = City::query()
            ->where('kingdom_id', $city->kingdom_id)
            ->findOrFail((int) $data['target_city_id']);

        $march = $marches->dispatch(
            $city,
            $target->x,
            $target->y,
            March::PURPOSE_REINFORCE,
            $data['troops'],
            'balanced',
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
                    'target_city_id' => $march->target_city_id,
                    'to_x' => $march->to_x,
                    'to_y' => $march->to_y,
                    'departs_at' => $march->departs_at->toIso8601String(),
                    'arrives_at' => $march->arrives_at->toIso8601String(),
                ],
                'reinforcements' => $marches->presentReinforcements($city),
            ],
        ));
    }

    /** POST /api/v1/alliance/reinforcements/{marchId}/withdraw — sender withdraws their reinforcement. */
    public function withdraw(Request $request, int $marchId, MarchService $marches): JsonResponse
    {
        $city = CityController::cityOf($request);
        $march = $marches->withdrawReinforcement($city, $marchId);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'march' => [
                    'id' => $march->id,
                    'status' => $march->status,
                    'returns_at' => $march->returns_at?->toIso8601String(),
                ],
                'reinforcements' => $marches->presentReinforcements($city),
            ],
        ));
    }

    /** POST /api/v1/alliance/reinforcements/{marchId}/send-back — host returns a garrisoned ally reinforcement. */
    public function sendBack(Request $request, int $marchId, MarchService $marches): JsonResponse
    {
        $city = CityController::cityOf($request);
        $march = $marches->sendBackReinforcement($city, $marchId);

        return response()->json([
            'march' => [
                'id' => $march->id,
                'status' => $march->status,
                'returns_at' => $march->returns_at?->toIso8601String(),
            ],
            'reinforcements' => $marches->presentReinforcements($city),
        ]);
    }
}
