<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\InventoryService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class InventoryController extends Controller
{
    /** GET /api/v1/inventory — list owned consumable items with catalog details. */
    public function index(Request $request, InventoryService $inventory): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json([
            'items' => $inventory->list($city),
        ]);
    }

    /** POST /api/v1/inventory/use — consume one item (speedup, resource chest, or shield). */
    public function useItem(Request $request, InventoryService $inventory): JsonResponse
    {
        $data = $request->validate([
            'item_key' => ['required', 'string', 'max:60'],
            'target' => ['nullable', 'array'],
            'target.action_id' => ['nullable', 'integer', 'min:1'],
            'target.id' => ['nullable', 'integer', 'min:1'],
            'target.type' => ['nullable', 'string', 'max:32'],
        ]);

        $city = CityController::cityOf($request);
        $used = $inventory->use($city, $data['item_key'], $data['target'] ?? null);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'used_item' => $used,
                'items' => $inventory->list($city),
            ],
        ));
    }
}
