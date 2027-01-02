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

class ResearchController extends Controller
{
    /** POST /api/v1/city/research — start researching the next level of a tech. */
    public function start(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
    ): CityResource {
        $data = $request->validate([
            'tech_key' => ['required', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $buildings->finishDue($city);
        $troops->finishDue($city);
        $research->start($city, $data['tech_key']);
        app(EventService::class)->recordProgress($city, 'start_research', 1, 60);

        return CityController::present($city);
    }

    /** POST /api/v1/city/research/{action}/cancel — give the research back. */
    public function cancel(Request $request, TimedAction $action, ResearchService $research): JsonResponse
    {
        $city = CityController::cityOf($request);
        $refunded = $research->cancel($city, $action);

        return response()->json([
            'refunded' => $refunded,
            'speedups_not_refunded' => true,
            'city' => CityController::present($city)->resolve($request),
        ]);
    }
}
