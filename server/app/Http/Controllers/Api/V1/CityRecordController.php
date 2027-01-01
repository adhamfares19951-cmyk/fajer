<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\CityRecordService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** The player's own battle record (night 1, stage 3). Only ever their own city. */
class CityRecordController extends Controller
{
    public function __construct(private readonly CityRecordService $records) {}

    /** GET /api/v1/city/record */
    public function show(Request $request): JsonResponse
    {
        return response()->json([
            'record' => $this->records->record(CityController::cityOf($request)),
        ]);
    }
}
