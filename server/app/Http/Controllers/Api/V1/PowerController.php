<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\CityPowerService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PowerController extends Controller
{
    /** GET /api/v1/city/power — where the signed-in player's own power comes from. */
    public function show(Request $request, CityPowerService $power): JsonResponse
    {
        return response()->json($power->breakdown(CityController::cityOf($request)));
    }
}
