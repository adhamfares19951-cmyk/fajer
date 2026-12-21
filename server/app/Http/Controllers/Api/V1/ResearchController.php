<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BuildingService;
use App\Game\Services\EventService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use App\Http\Controllers\Controller;
use App\Http\Resources\CityResource;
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
}
