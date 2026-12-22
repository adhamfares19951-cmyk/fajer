<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BonusBreakdownService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class BonusController extends Controller
{
    /** GET /api/v1/city/bonuses — Read-only per-stat & per-source bonus breakdown + caps. */
    public function show(Request $request, BonusBreakdownService $breakdown): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($breakdown->present($city));
    }
}
