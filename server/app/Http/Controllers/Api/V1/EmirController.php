<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\BuildingService;
use App\Game\Services\EmirService;
use App\Game\Services\ForgeService;
use App\Game\Services\ResearchService;
use App\Game\Services\TroopService;
use App\Http\Controllers\Controller;
use App\Http\Resources\CityResource;
use App\Models\EmirItem;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class EmirController extends Controller
{
    /** POST /api/v1/city/emir/chest/daily */
    public function dailyChest(Request $request, EmirService $emir): JsonResponse
    {
        $city = CityController::cityOf($request);
        $drops = $emir->claimDailyChest($city);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['chest_drops' => $drops['materials'], 'reward' => $drops],
        ));
    }

    /** POST /api/v1/city/emir/chest/starter */
    public function starterChest(Request $request, EmirService $emir): JsonResponse
    {
        $city = CityController::cityOf($request);
        $drops = $emir->claimStarterChest($city);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['chest_drops' => $drops['materials'], 'reward' => $drops],
        ));
    }

    /** POST /api/v1/city/emir/items/{item}/equip */
    public function equip(Request $request, EmirItem $item, EmirService $emir): CityResource
    {
        $data = $request->validate([
            'slot' => ['sometimes', 'nullable', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $emir->equip($city, $item, $data['slot'] ?? null);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/items/{item}/unequip */
    public function unequip(Request $request, EmirItem $item, EmirService $emir): CityResource
    {
        $city = CityController::cityOf($request);
        $emir->unequip($city, $item);

        return CityController::present($city);
    }

    /** POST /api/v1/city/forge/craft */
    public function craft(
        Request $request,
        BuildingService $buildings,
        TroopService $troops,
        ResearchService $research,
        ForgeService $forge,
    ): CityResource {
        $data = $request->validate([
            'set_key' => ['required', 'string'],
            'slot_type' => ['required', 'string'],
            'quality' => ['required', 'string'],
            'base_item_id' => ['sometimes', 'nullable', 'integer'],
        ]);

        $city = CityController::cityOf($request);
        $buildings->finishDue($city);
        $troops->finishDue($city);
        $research->finishDue($city);

        $forge->craft(
            $city,
            $data['set_key'],
            $data['slot_type'],
            $data['quality'],
            isset($data['base_item_id']) ? (int) $data['base_item_id'] : null,
        );

        return CityController::present($city);
    }

    /** POST /api/v1/city/forge/items/{item}/dismantle */
    public function dismantle(Request $request, EmirItem $item, ForgeService $forge): CityResource
    {
        $city = CityController::cityOf($request);
        $forge->dismantle($city, $item);

        return CityController::present($city);
    }

    /** POST /api/v1/city/forge/materials/merge */
    public function mergeMaterial(Request $request, ForgeService $forge): CityResource
    {
        $data = $request->validate([
            'material_key' => ['required', 'string'],
            'quality' => ['required', 'string'],
            'times' => ['sometimes', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $forge->mergeMaterial($city, $data['material_key'], $data['quality'], (int) ($data['times'] ?? 1));

        return CityController::present($city);
    }

    /** POST /api/v1/city/forge/materials/split */
    public function splitMaterial(Request $request, ForgeService $forge): CityResource
    {
        $data = $request->validate([
            'material_key' => ['required', 'string'],
            'quality' => ['required', 'string'],
            'times' => ['sometimes', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $forge->splitMaterial($city, $data['material_key'], $data['quality'], (int) ($data['times'] ?? 1));

        return CityController::present($city);
    }
}
