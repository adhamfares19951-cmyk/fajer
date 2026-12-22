<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\PetHuntService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PetHuntController extends Controller
{
    /** GET /api/v1/pets — Pets roster, wallet, daily hunt arrows & hunt shop. */
    public function show(Request $request, PetHuntService $pets): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($pets->present($city));
    }

    /** POST /api/v1/pets/{petKey}/unlock — Unlock a pet using shards. */
    public function unlock(Request $request, string $petKey, PetHuntService $pets): JsonResponse
    {
        $city = CityController::cityOf($request);
        $pets->unlockPet($city, $petKey);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['pets_detail' => $pets->present($city)],
        ));
    }

    /** POST /api/v1/pets/{petKey}/activate — Set an unlocked pet as the sole active pet. */
    public function activate(Request $request, string $petKey, PetHuntService $pets): JsonResponse
    {
        $city = CityController::cityOf($request);
        $pets->activatePet($city, $petKey);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['pets_detail' => $pets->present($city)],
        ));
    }

    /** POST /api/v1/pets/{petKey}/feed — Feed pet food to level up an unlocked pet (1..60). */
    public function feed(Request $request, string $petKey, PetHuntService $pets): JsonResponse
    {
        $city = CityController::cityOf($request);
        $pets->feedPet($city, $petKey);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['pets_detail' => $pets->present($city)],
        ));
    }

    /** POST /api/v1/pets/hunt/start — Start a seeded Daily Hunt wave (uses daily arrows, never Energy/Stamina). */
    public function startHunt(Request $request, PetHuntService $pets): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($pets->startHunt($city));
    }

    /** POST /api/v1/pets/hunt/finish — Submit arrow timings for server-authoritative scoring & rewards. */
    public function finishHunt(Request $request, PetHuntService $pets): JsonResponse
    {
        $data = $request->validate([
            'run_id' => ['required', 'integer'],
            'shots' => ['required', 'array', 'min:1', 'max:20'],
            'shots.*.target_index' => ['required', 'integer', 'min:0'],
            'shots.*.tap_ms' => ['required', 'integer', 'min:0'],
        ]);

        $city = CityController::cityOf($request);
        $result = $pets->finishHunt($city, (int) $data['run_id'], $data['shots']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['hunt_result' => $result, 'pets_detail' => $pets->present($city)],
        ));
    }

    /** POST /api/v1/pets/shop/buy — Buy pet food, shards, or gems with Hunt Tokens. */
    public function buyShopItem(Request $request, PetHuntService $pets): JsonResponse
    {
        $data = $request->validate([
            'item_key' => ['required', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $purchase = $pets->buyShopItem($city, $data['item_key']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['shop_purchase' => $purchase, 'pets_detail' => $pets->present($city)],
        ));
    }
}
