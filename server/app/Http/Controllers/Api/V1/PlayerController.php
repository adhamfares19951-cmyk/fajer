<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\PlayerProfileService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PlayerController extends Controller
{
    /** GET /api/v1/players/{cityId} */
    public function show(Request $request, int $cityId, PlayerProfileService $profiles): JsonResponse
    {
        return response()->json([
            'player' => $profiles->present(CityController::cityOf($request), $cityId),
        ]);
    }
}
