<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BuildingService;
use App\Game\Services\HeroService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use App\Http\Controllers\Controller;
use App\Http\Resources\CityResource;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class HeroController extends Controller
{
    /** POST /api/v1/city/heroes/pull */
    public function pull(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
        HeroService $heroes,
    ): JsonResponse {
        $data = $request->validate([
            'banner' => ['required', Rule::in(['basic', 'advanced'])],
            'free' => ['sometimes', 'boolean'],
        ]);

        $city = CityController::cityOf($request);
        $buildings->finishDue($city);
        $troops->finishDue($city);
        $research->finishDue($city);

        $result = $heroes->pull($city, $data['banner'], (bool) ($data['free'] ?? false));

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['pull' => $result],
        ));
    }

    /** POST /api/v1/city/heroes/{heroKey}/recruit */
    public function recruit(Request $request, string $heroKey, HeroService $heroes): CityResource
    {
        $city = CityController::cityOf($request);
        $heroes->summonFromShards($city, $heroKey);

        return CityController::present($city);
    }

    /** POST /api/v1/city/heroes/{heroKey}/level-up */
    public function levelUp(Request $request, string $heroKey, HeroService $heroes): CityResource
    {
        $city = CityController::cityOf($request);
        $heroes->levelUp($city, $heroKey);

        return CityController::present($city);
    }

    /** POST /api/v1/city/heroes/{heroKey}/star-up */
    public function starUp(Request $request, string $heroKey, HeroService $heroes): CityResource
    {
        $city = CityController::cityOf($request);
        $heroes->starUp($city, $heroKey);

        return CityController::present($city);
    }

    /** POST /api/v1/city/heroes/{heroKey}/convert-shards */
    public function convertShards(Request $request, string $heroKey, HeroService $heroes): CityResource
    {
        $data = $request->validate([
            'count' => ['required', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $heroes->convertUniversalShards($city, $heroKey, (int) $data['count']);

        return CityController::present($city);
    }
}
