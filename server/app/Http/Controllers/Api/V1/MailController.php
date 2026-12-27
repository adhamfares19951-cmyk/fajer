<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\MailService;
use App\Http\Controllers\Controller;
use App\Models\Mail;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class MailController extends Controller
{
    /** GET /api/v1/mail?category=battle|scout|system&battle_report_id=12 */
    public function index(Request $request, MailService $mail): JsonResponse
    {
        $city = CityController::cityOf($request);
        $category = $request->query('category');
        $request->validate(['battle_report_id' => ['nullable', 'integer', 'min:1']]);

        return response()->json($mail->listFor(
            $city,
            is_string($category) && $category !== '' ? $category : null,
            battleReportId: $request->filled('battle_report_id') ? $request->integer('battle_report_id') : null,
        ));
    }

    /** POST /api/v1/mail/{mail}/read */
    public function markRead(Request $request, Mail $mail, MailService $service): JsonResponse
    {
        $city = CityController::cityOf($request);
        $updated = $service->markRead($city, $mail);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'mail' => $service->present($updated),
                'unread' => $service->unreadBreakdown($city),
            ],
        ));
    }

    /** POST /api/v1/mail/read-all */
    public function markAllRead(Request $request, MailService $service): JsonResponse
    {
        $data = $request->validate([
            'category' => ['nullable', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $marked = $service->markAllRead($city, $data['category'] ?? null);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'marked_count' => $marked,
                'unread' => $service->unreadBreakdown($city),
            ],
        ));
    }

    /** POST /api/v1/mail/{mail}/claim */
    public function claim(Request $request, Mail $mail, MailService $service): JsonResponse
    {
        $city = CityController::cityOf($request);
        $reward = $service->claim($city, $mail);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'reward' => $reward,
                'unread' => $service->unreadBreakdown($city),
            ],
        ));
    }

    /** POST /api/v1/mail/claim-all */
    public function claimAll(Request $request, MailService $service): JsonResponse
    {
        $data = $request->validate([
            'category' => ['nullable', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $res = $service->claimAll($city, $data['category'] ?? null);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'claimed_count' => $res['claimed_count'],
                'reward' => $res['reward'],
                'unread' => $service->unreadBreakdown($city),
            ],
        ));
    }

    /** DELETE /api/v1/mail/{mail} */
    public function destroy(Request $request, Mail $mail, MailService $service): JsonResponse
    {
        $city = CityController::cityOf($request);
        $service->delete($city, $mail);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'unread' => $service->unreadBreakdown($city),
            ],
        ));
    }
}
