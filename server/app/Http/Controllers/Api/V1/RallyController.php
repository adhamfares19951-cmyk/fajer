<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\RallyService;
use App\Http\Controllers\Controller;
use App\Models\AllianceMember;
use App\Models\Rally;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class RallyController extends Controller
{
    /** GET /api/v1/alliance/war — active rallies, incoming attacks (defense), and recent rally history. */
    public function war(Request $request, RallyService $rallies): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($rallies->presentWarOverview($city));
    }

    /** GET /api/v1/alliance/rallies/{rally} — details for a single alliance rally. */
    public function show(Request $request, int $rally, RallyService $rallies): JsonResponse
    {
        $city = CityController::cityOf($request);
        $rallies->finishDueForCity($city);

        $model = Rally::query()->with(['participants.city', 'battleReport:id,winner'])->findOrFail($rally);
        $member = AllianceMember::query()->where('city_id', $city->id)->first();
        abort_if($member === null || (int) $member->alliance_id !== (int) $model->alliance_id, 404);

        return response()->json([
            'rally' => $rallies->presentRally($model, $city),
        ]);
    }

    /** POST /api/v1/alliance/rallies — open a new rally against a player city or Big Raider Camp. */
    public function open(Request $request, RallyService $rallies): JsonResponse
    {
        $data = $request->validate([
            'target_type' => ['required', 'string', 'in:city,big_raider_camp'],
            'to_x' => ['required', 'integer', 'min:0'],
            'to_y' => ['required', 'integer', 'min:0'],
            'duration_minutes' => ['required', 'integer', 'in:5,10,15'],
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
            'formation' => ['nullable', 'string'],
            'hero_id' => ['nullable', 'integer'],
        ]);

        $city = CityController::cityOf($request);
        $rally = $rallies->open(
            $city,
            $data['target_type'],
            (int) $data['to_x'],
            (int) $data['to_y'],
            (int) $data['duration_minutes'],
            $data['troops'],
            $data['formation'] ?? 'balanced',
            isset($data['hero_id']) ? (int) $data['hero_id'] : null,
        );

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['rally' => $rallies->presentRally($rally->load('participants.city'), $city)],
        ), 201);
    }

    /** POST /api/v1/alliance/rallies/{rally}/preview — read-only travel time and capacity preview before joining. */
    public function previewJoin(Request $request, int $rally, RallyService $rallies): JsonResponse
    {
        $data = $request->validate([
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);

        return response()->json($rallies->previewJoin($city, $rally, $data['troops']));
    }

    /** POST /api/v1/alliance/rallies/{rally}/join — join an open alliance rally. */
    public function join(Request $request, int $rally, RallyService $rallies): JsonResponse
    {
        $data = $request->validate([
            'troops' => ['required', 'array', 'min:1'],
            'troops.*.type' => ['required', 'string'],
            'troops.*.tier' => ['required', 'integer', 'min:1', 'max:5'],
            'troops.*.count' => ['required', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $rallies->join($city, $rally, $data['troops']);

        $model = Rally::query()->with(['participants.city', 'battleReport:id,winner'])->findOrFail($rally);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['rally' => $rallies->presentRally($model, $city)],
        ));
    }

    /** POST /api/v1/alliance/rallies/{rally}/withdraw — withdraw from a rally before launch. */
    public function withdraw(Request $request, int $rally, RallyService $rallies): JsonResponse
    {
        $city = CityController::cityOf($request);
        $rallies->withdraw($city, $rally);

        $model = Rally::query()->with(['participants.city', 'battleReport:id,winner'])->findOrFail($rally);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['rally' => $rallies->presentRally($model, $city)],
        ));
    }

    /** POST /api/v1/alliance/rallies/{rally}/kick/{participant} — leader kicks a participant before launch. */
    public function kick(Request $request, int $rally, int $participant, RallyService $rallies): JsonResponse
    {
        $city = CityController::cityOf($request);
        $rallies->kick($city, $rally, $participant);

        $model = Rally::query()->with(['participants.city', 'battleReport:id,winner'])->findOrFail($rally);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['rally' => $rallies->presentRally($model, $city)],
        ));
    }

    /** POST /api/v1/alliance/rallies/{rally}/cancel — leader cancels a rally before launch. */
    public function cancel(Request $request, int $rally, RallyService $rallies): JsonResponse
    {
        $city = CityController::cityOf($request);
        $rallies->cancel($city, $rally);

        $model = Rally::query()->with(['participants.city', 'battleReport:id,winner'])->findOrFail($rally);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['rally' => $rallies->presentRally($model, $city)],
        ));
    }
}
