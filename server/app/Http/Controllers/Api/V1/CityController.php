<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BuildingService;
use App\Game\Services\ForgeService;
use App\Game\Services\MarchService;
use App\Game\Services\NextStepsService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use App\Http\Controllers\Controller;
use App\Http\Resources\CityResource;
use App\Models\City;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class CityController extends Controller
{
    /** GET /api/v1/city — the signed-in player's city. Finishes any timer that is due first. */
    public function show(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
        ForgeService $forge,
        MarchService $marches,
    ): CityResource {
        $city = self::cityOf($request);
        $buildings->finishDue($city);
        $troops->finishDue($city);
        $research->finishDue($city);
        $forge->finishDue($city);
        $marches->finishDue($city);

        return self::present($city);
    }

    public static function cityOf(Request $request): City
    {
        $city = $request->user()->currentCity();
        abort_if($city === null, 404, 'No city yet.');

        return $city;
    }

    /** The city payload every city endpoint answers with, so the app just replaces its state. */
    public static function present(City $city): CityResource
    {
        return new CityResource($city->fresh()->load([
            'buildings',
            'troops',
            'research',
            'heroes',
            'heroRecruitState',
            'emir',
            'emirItems.gems',
            'materials',
            'gems',
            'emirLoadouts',
            'emirSkills',
            'emirSkillCooldowns',
            'marches',
            'inventory',
            'allianceMember.alliance',
            'kingdom',
            'user.wallet',
        ]));
    }

    /** GET /api/v1/city/next-steps — up to three things worth doing now. */
    public function nextSteps(Request $request, NextStepsService $next): JsonResponse
    {
        $city = self::cityOf($request);

        return response()->json(['suggestions' => $next->suggestions($city)]);
    }
}
