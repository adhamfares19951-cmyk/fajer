<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Config\GameConfig;
use App\Game\Services\BuildingLevelsService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;

/** The whole level ladder of one building type (night 1, stage 1). */
class BuildingLevelsController extends Controller
{
    public function __construct(private readonly BuildingLevelsService $levels) {}

    /** GET /api/v1/buildings/{type}/levels */
    public function show(string $type): JsonResponse
    {
        if (! in_array($type, GameConfig::buildingTypes(), true)) {
            abort(404, 'Unknown building type.');
        }

        return response()->json([
            'type' => $type,
            'levels' => $this->levels->levels($type),
        ]);
    }
}
