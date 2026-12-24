<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\TutorialService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class TutorialController extends Controller
{
    /** GET /api/v1/tutorial — Current guided tutorial state & steps. */
    public function show(Request $request, TutorialService $tutorial): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($tutorial->present($city));
    }

    /** POST /api/v1/tutorial/claim — Claim a completed tutorial step's reward. */
    public function claim(Request $request, TutorialService $tutorial): JsonResponse
    {
        $data = $request->validate([
            'step_key' => ['required', 'string', 'max:40'],
        ]);

        $city = CityController::cityOf($request);
        $claim = $tutorial->claimStep($city, $data['step_key']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['tutorial_claim' => $claim],
        ));
    }

    /** POST /api/v1/tutorial/skip — Skip the guided tutorial at any time. */
    public function skip(Request $request, TutorialService $tutorial): JsonResponse
    {
        $city = CityController::cityOf($request);
        $tutorial->skip($city);

        return response()->json(CityController::present($city)->resolve($request));
    }

    /** POST /api/v1/tutorial/resume — Resume a previously skipped tutorial from Settings. */
    public function resume(Request $request, TutorialService $tutorial): JsonResponse
    {
        $city = CityController::cityOf($request);
        $tutorial->resume($city);

        return response()->json(CityController::present($city)->resolve($request));
    }

    /** POST /api/v1/tutorial/starter/claim — Claim a completed 3-day starter quest. */
    public function claimStarter(Request $request, TutorialService $tutorial): JsonResponse
    {
        $data = $request->validate([
            'quest_key' => ['required', 'string', 'max:50'],
        ]);

        $city = CityController::cityOf($request);
        $claim = $tutorial->claimStarterQuest($city, $data['quest_key']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['starter_claim' => $claim],
        ));
    }
}
