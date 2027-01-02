<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\SocialService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Night 3 / stage 3: friends and private messages. */
class SocialController extends Controller
{
    /** GET /api/v1/social/search?q= */
    public function search(Request $request, SocialService $social): JsonResponse
    {
        $data = $request->validate(['q' => ['required', 'string', 'min:2', 'max:32']]);
        $city = CityController::cityOf($request);

        return response()->json(['players' => $social->search($city, $data['q'])]);
    }

    /** GET /api/v1/social/friends */
    public function friends(Request $request, SocialService $social): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($social->friends($city));
    }

    /** POST /api/v1/social/friends/{city} */
    public function request(Request $request, int $city, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);
        $social->request($me, $city);

        return response()->json($social->friends($me), 201);
    }

    /** POST /api/v1/social/friends/{city}/accept */
    public function accept(Request $request, int $city, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);
        $social->accept($me, $city);

        return response()->json($social->friends($me));
    }

    /** POST /api/v1/social/friends/{city}/decline */
    public function decline(Request $request, int $city, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);
        $social->decline($me, $city);

        return response()->json($social->friends($me));
    }

    /** DELETE /api/v1/social/friends/{city} */
    public function remove(Request $request, int $city, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);
        $social->removeFriend($me, $city);

        return response()->json($social->friends($me));
    }

    /** GET /api/v1/social/messages */
    public function conversations(Request $request, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);

        return response()->json([
            'conversations' => $social->conversations($me),
            'unread' => $social->unreadCount($me),
        ]);
    }

    /** GET /api/v1/social/messages/{city}?before= */
    public function thread(Request $request, int $city, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);
        $before = $request->query('before');

        return response()->json($social->thread(
            $me,
            $city,
            is_numeric($before) ? (int) $before : null,
        ));
    }

    /** POST /api/v1/social/messages/{city} */
    public function send(Request $request, int $city, SocialService $social): JsonResponse
    {
        $data = $request->validate([
            'body' => ['required', 'string'],
            'client_message_id' => ['required', 'string', 'max:64'],
        ]);

        $me = CityController::cityOf($request);
        $message = $social->send($me, $city, $data['body'], $data['client_message_id']);

        return response()->json([
            'message' => [
                'id' => (int) $message->id,
                'mine' => true,
                'body' => $message->body,
                'created_at' => $message->created_at?->toIso8601String(),
            ],
            'unread' => $social->unreadCount($me),
        ], 201);
    }

    /** POST /api/v1/social/messages/{city}/read */
    public function markRead(Request $request, int $city, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);

        return response()->json([
            'marked' => $social->markThreadRead($me, $city),
            'unread' => $social->unreadCount($me),
        ]);
    }

    /** GET /api/v1/social/settings */
    public function settings(Request $request, SocialService $social): JsonResponse
    {
        $me = CityController::cityOf($request);

        return response()->json(['message_policy' => $social->policy($me)]);
    }

    /** PUT /api/v1/social/settings */
    public function saveSettings(Request $request, SocialService $social): JsonResponse
    {
        $data = $request->validate(['message_policy' => ['required', 'string']]);
        $me = CityController::cityOf($request);
        $social->setPolicy($me, $data['message_policy']);

        return response()->json(['message_policy' => $social->policy($me)]);
    }
}
