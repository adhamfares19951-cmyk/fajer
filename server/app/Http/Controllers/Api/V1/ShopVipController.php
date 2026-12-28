<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\ShopVipService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ShopVipController extends Controller
{
    /** GET /api/v1/shop — Shop catalog, VIP status, comfort perks, cosmetics & billing mode. */
    public function show(Request $request, ShopVipService $shop): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($shop->present($request->user(), $city));
    }

    /** POST /api/v1/shop/verify — Verify a Google Play (or dev fake) purchase token and grant items. */
    public function verifyPurchase(Request $request, ShopVipService $shop): JsonResponse
    {
        $data = $request->validate([
            'product_id' => ['required', 'string', 'max:64'],
            'purchase_token' => ['required', 'string', 'max:1024'],
        ]);

        $city = CityController::cityOf($request);
        $purchase = $shop->verifyAndGrantPurchase(
            $request->user(),
            $data['product_id'],
            $data['purchase_token'],
        );

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'purchase' => $purchase,
                'shop' => $shop->present($request->user()->fresh(), $city),
            ],
        ));
    }

    /** POST /api/v1/vip/daily — Claim daily login VIP points. */
    public function claimDailyVip(Request $request, ShopVipService $shop): JsonResponse
    {
        $city = CityController::cityOf($request);
        $claim = $shop->claimDailyVip($request->user(), $city);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'vip_claim' => $claim,
                'shop' => $shop->present($request->user()->fresh(), $city),
            ],
        ));
    }

    /** POST /api/v1/vip/cosmetics/equip — Equip unlocked cosmetic frame / castle skin. */
    public function equipCosmetic(Request $request, ShopVipService $shop): JsonResponse
    {
        $data = $request->validate([
            'frame' => ['nullable', 'string', 'max:40'],
            'castle_skin' => ['nullable', 'string', 'max:40'],
        ]);

        $city = CityController::cityOf($request);
        $shop->equipCosmetic(
            $request->user(),
            $data['frame'] ?? null,
            $data['castle_skin'] ?? null,
        );

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['shop' => $shop->present($request->user()->fresh(), $city)],
        ));
    }
}
