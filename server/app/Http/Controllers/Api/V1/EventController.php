<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\EventService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class EventController extends Controller
{
    /** GET /api/v1/events — daily quests, 7-day sign-in, achievements, titles, weekly race & seasonal events. */
    public function show(Request $request, EventService $events): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($events->presentEvents($city));
    }

    /** POST /api/v1/events/daily/chest — claim a daily milestone chest (20/40/60/80/100). */
    public function claimDailyChest(Request $request, EventService $events): JsonResponse
    {
        $data = $request->validate(['threshold' => ['required', 'integer']]);
        $city = CityController::cityOf($request);
        $reward = $events->claimDailyChest($city, (int) $data['threshold']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['reward' => $reward, 'events' => $events->presentEvents($city)],
        ));
    }

    /** POST /api/v1/events/sign-in — claim today's 7-day sign-in gift. */
    public function claimSignIn(Request $request, EventService $events): JsonResponse
    {
        $city = CityController::cityOf($request);
        $res = $events->claimSignIn($city);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['sign_in_claim' => $res, 'events' => $events->presentEvents($city)],
        ));
    }

    /** POST /api/v1/events/achievements/claim — claim a completed achievement & unlock its title. */
    public function claimAchievement(Request $request, EventService $events): JsonResponse
    {
        $data = $request->validate(['achievement_key' => ['required', 'string']]);
        $city = CityController::cityOf($request);
        $res = $events->claimAchievement($city, $data['achievement_key']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['achievement_claim' => $res, 'events' => $events->presentEvents($city)],
        ));
    }

    /** POST /api/v1/events/titles/equip — equip or unequip (null) an unlocked title. */
    public function equipTitle(Request $request, EventService $events): JsonResponse
    {
        $data = $request->validate(['title_key' => ['nullable', 'string']]);
        $city = CityController::cityOf($request);
        $city = $events->equipTitle($city, $data['title_key'] ?? null);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['events' => $events->presentEvents($city)],
        ));
    }

    /** POST /api/v1/events/race/claim — claim a weekly Race of Emirs milestone (50/150/300). */
    public function claimRaceMilestone(Request $request, EventService $events): JsonResponse
    {
        $data = $request->validate(['milestone' => ['required', 'integer']]);
        $city = CityController::cityOf($request);
        $reward = $events->claimRaceMilestone($city, (int) $data['milestone']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['reward' => $reward, 'events' => $events->presentEvents($city)],
        ));
    }

    /** POST /api/v1/events/seasonal/claim — claim active seasonal event daily gift (Ramadan / Eid). */
    public function claimSeasonal(Request $request, EventService $events): JsonResponse
    {
        $data = $request->validate(['event_key' => ['required', 'string']]);
        $city = CityController::cityOf($request);
        $reward = $events->claimSeasonalGift($city, $data['event_key']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['reward' => $reward, 'events' => $events->presentEvents($city)],
        ));
    }

    /** GET /api/v1/events/week — the next seven days in the kingdom's timezone. */
    public function week(Request $request, EventService $events): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($events->weekSchedule($city));
    }
}
