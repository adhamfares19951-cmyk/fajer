<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\PlayerSettingsService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class SettingsController extends Controller
{
    public function __construct(private readonly PlayerSettingsService $settings) {}

    /** GET /api/v1/settings */
    public function show(Request $request): JsonResponse
    {
        return $this->answer($request);
    }

    /** PUT /api/v1/settings/notifications */
    public function notifications(Request $request): JsonResponse
    {
        $data = $request->validate([
            'notifications' => ['required', 'array'],
            'notifications.*' => ['boolean'],
        ]);
        $this->settings->setNotifications(
            $request->user(),
            array_map(fn ($on) => filter_var($on, FILTER_VALIDATE_BOOLEAN), $data['notifications']),
        );

        return $this->answer($request);
    }

    /** POST /api/v1/settings/blocks */
    public function block(Request $request): JsonResponse
    {
        $data = $request->validate(['city_id' => ['required', 'integer']]);
        $this->settings->block($request->user(), (int) $data['city_id']);

        return $this->answer($request);
    }

    /** DELETE /api/v1/settings/blocks/{cityId} */
    public function unblock(Request $request, int $cityId): JsonResponse
    {
        $this->settings->unblock($request->user(), $cityId);

        return $this->answer($request);
    }

    private function answer(Request $request): JsonResponse
    {
        return response()->json(['settings' => $this->settings->present($request->user())]);
    }
}
