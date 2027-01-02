<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BuildingService;
use App\Game\Services\EventService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use App\Http\Controllers\Controller;
use App\Http\Resources\CityResource;
use App\Models\TimedAction;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class TroopController extends Controller
{
    /** POST /api/v1/city/troops/train */
    public function train(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
    ): CityResource {
        $data = $request->validate([
            'type' => ['required', 'string'],
            'tier' => ['required', 'integer', 'min:1', 'max:5'],
            'count' => ['required', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $buildings->finishDue($city);
        $research->finishDue($city);
        $troops->train($city, $data['type'], (int) $data['tier'], (int) $data['count']);
        app(EventService::class)->recordProgress($city, 'train_troops', 1, 60);

        return CityController::present($city);
    }

    /** POST /api/v1/city/troops/upgrade — promote existing lower-tier troops to a higher unlocked tier. */
    public function upgrade(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
    ): CityResource {
        $data = $request->validate([
            'type' => ['required', 'string'],
            'from_tier' => ['required', 'integer', 'min:1', 'max:4'],
            'to_tier' => ['required', 'integer', 'min:2', 'max:5'],
            'count' => ['required', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $buildings->finishDue($city);
        $research->finishDue($city);
        $troops->upgrade(
            $city,
            $data['type'],
            (int) $data['from_tier'],
            (int) $data['to_tier'],
            (int) $data['count'],
        );
        app(EventService::class)->recordProgress($city, 'train_troops', 1, 60);

        return CityController::present($city);
    }

    /** POST /api/v1/city/troops/heal */
    public function heal(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
    ): CityResource {
        $data = $request->validate([
            'type' => ['required', 'string'],
            'tier' => ['required', 'integer', 'min:1', 'max:5'],
            'count' => ['required', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $buildings->finishDue($city);
        $research->finishDue($city);
        $troops->heal($city, $data['type'], (int) $data['tier'], (int) $data['count']);

        return CityController::present($city);
    }

    /** POST /api/v1/city/troops/heal-all — every wounded stack in one timer. */
    public function healAll(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
    ): CityResource {
        $city = CityController::cityOf($request);
        $buildings->finishDue($city);
        $research->finishDue($city);
        $troops->healAll($city);

        return CityController::present($city);
    }

    /** POST /api/v1/city/troops/upgrade/{action}/cancel — the cost comes back, the soldiers keep their tier. */
    public function cancelUpgrade(Request $request, TimedAction $action, TroopService $troops): JsonResponse
    {
        $city = CityController::cityOf($request);
        $result = $troops->cancelUpgrade($city, $action);

        return response()->json([
            'refunded' => $result['refunded'],
            'troops_back' => $result['troops_back'],
            'speedups_not_refunded' => true,
            'city' => CityController::present($city)->resolve($request),
        ]);
    }
}
