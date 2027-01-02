<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BuildingService;
use App\Game\Services\ResearchService;
use App\Game\Services\SmartSpeedupService;
use App\Http\Controllers\Controller;
use App\Http\Requests\BuildRequest;
use App\Http\Resources\CityResource;
use App\Models\Building;
use App\Models\TimedAction;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/** Building, upgrading and speeding up (milestone 2). Every answer is the whole city. */
class BuildingController extends Controller
{
    public function __construct(
        private readonly BuildingService $buildings,
        private readonly ResearchService $research,
        private readonly SmartSpeedupService $smartSpeedup,
    ) {}

    /** POST /api/v1/city/buildings — start a new building. */
    public function store(BuildRequest $request): CityResource
    {
        $city = CityController::cityOf($request);
        $this->research->finishDue($city);
        $plot = $request->validated('plot');

        $this->buildings->build($city, $request->validated('type'), $plot === null ? null : (int) $plot);

        return CityController::present($city);
    }

    /** POST /api/v1/city/buildings/{building}/upgrade */
    public function upgrade(Request $request, Building $building): CityResource
    {
        $city = CityController::cityOf($request);
        $this->research->finishDue($city);
        $this->buildings->upgrade($city, $building);

        return CityController::present($city);
    }

    /** POST /api/v1/city/buildings/{building}/demolish */
    public function demolish(Request $request, Building $building): CityResource
    {
        $city = CityController::cityOf($request);
        $this->research->finishDue($city);
        $this->buildings->demolish($city, $building);

        return CityController::present($city);
    }

    /** POST /api/v1/city/actions/{action}/speedup — body: mode = free | gold | beginner_free */
    /** POST /api/v1/city/actions/{action}/smart-speedup/preview — what one tap would spend. */
    public function smartSpeedupPreview(Request $request, TimedAction $action): JsonResponse
    {
        $city = CityController::cityOf($request);
        $this->buildings->finishDue($city);

        return response()->json(['preview' => $this->smartSpeedup->preview($city, $action->fresh())]);
    }

    /** POST /api/v1/city/actions/{action}/smart-speedup — spend it. */
    public function smartSpeedup(Request $request, TimedAction $action): JsonResponse
    {
        $city = CityController::cityOf($request);
        $this->buildings->finishDue($city);
        $spent = $this->smartSpeedup->confirm($city, $action->fresh());

        return response()->json([
            'spent' => $spent,
            'city' => CityController::present($city)->resolve($request),
        ]);
    }

    /** POST /api/v1/city/actions/{action}/cancel — stop a build or a demolition and take the cost back. */
    public function cancel(Request $request, TimedAction $action): JsonResponse
    {
        $city = CityController::cityOf($request);
        $refunded = $this->buildings->cancel($city, $action);

        return response()->json([
            'refunded' => $refunded,
            'speedups_not_refunded' => true,
            'city' => CityController::present($city)->resolve($request),
        ]);
    }

    public function speedup(Request $request, TimedAction $action): CityResource
    {
        $data = $request->validate(['mode' => ['required', Rule::in(['free', 'gold', 'beginner_free'])]]);
        $city = CityController::cityOf($request);

        $this->buildings->speedup($city, $action, $data['mode']);

        return CityController::present($city);
    }
}
