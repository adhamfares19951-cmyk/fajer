<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\RankingService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class RankingController extends Controller
{
    /** GET /api/v1/rankings?type=cities|alliances — read-only kingdom rankings. */
    public function index(Request $request, RankingService $rankings): JsonResponse
    {
        $data = $request->validate([
            'type' => ['nullable', 'string', 'in:cities,alliances'],
        ]);

        $city = CityController::cityOf($request);
        $type = $data['type'] ?? 'cities';

        return response()->json(
            $type === 'alliances'
                ? $rankings->alliances($city)
                : $rankings->cities($city),
        );
    }
}
