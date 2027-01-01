<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\PalaceMilestonesService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** What each Palace level opens, and how far the player has got (night 1, stage 2). */
class PalaceMilestonesController extends Controller
{
    public function __construct(private readonly PalaceMilestonesService $milestones) {}

    /** GET /api/v1/city/palace-milestones */
    public function show(Request $request): JsonResponse
    {
        $city = CityController::cityOf($request);
        $level = (int) $city->palace_level;

        return response()->json([
            'palace_level' => $level,
            'milestones' => $this->milestones->milestones($level),
        ]);
    }
}
