<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use App\Game\Services\AllianceChatService;
use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AllianceChatController extends Controller
{
    /** GET /api/v1/alliance/chat?before_id=&after_id=&limit= */
    public function index(Request $request, AllianceChatService $chat): JsonResponse
    {
        $maxPage = (int) (GameConfig::chatConfig()['max_page_size'] ?? 50);

        $data = $request->validate([
            'before_id' => ['nullable', 'integer', 'min:1'],
            'after_id' => ['nullable', 'integer', 'min:0'],
            'limit' => ['nullable', 'integer', 'min:1', "max:{$maxPage}"],
        ]);

        $city = CityController::cityOf($request);

        try {
            $result = $chat->listMessages(
                $city,
                isset($data['before_id']) ? (int) $data['before_id'] : null,
                isset($data['after_id']) ? (int) $data['after_id'] : null,
                isset($data['limit']) ? (int) $data['limit'] : null,
            );
        } catch (GameRuleViolation $e) {
            return $this->violationResponse($e);
        }

        return response()->json($result);
    }

    /** GET /api/v1/alliance/chat/latest */
    public function latest(Request $request, AllianceChatService $chat): JsonResponse
    {
        try {
            return response()->json($chat->latestMessage(CityController::cityOf($request)));
        } catch (GameRuleViolation $e) {
            return $this->violationResponse($e);
        }
    }

    /** POST /api/v1/alliance/chat */
    public function store(Request $request, AllianceChatService $chat): JsonResponse
    {
        $data = $request->validate([
            'body' => ['nullable', 'string'],
            'client_message_id' => ['required', 'string', 'max:64'],
        ]);

        $city = CityController::cityOf($request);

        try {
            $result = $chat->sendMessage(
                $city,
                (string) ($data['body'] ?? ''),
                (string) $data['client_message_id'],
            );
        } catch (GameRuleViolation $e) {
            return $this->violationResponse($e);
        }

        return response()->json(
            ['message' => $result['message']],
            $result['duplicate'] ? 200 : 201,
        );
    }

    private function violationResponse(GameRuleViolation $e): JsonResponse
    {
        $status = match ($e->errorCode) {
            'not_in_alliance' => 403,
            'chat_rate_limited' => 429,
            default => 422,
        };

        return response()->json([
            'message' => $e->getMessage(),
            'code' => $e->errorCode,
        ], $status);
    }

    /** GET /api/v1/alliance/chat/{message}/battle-report — the shared report, members only. */
    public function sharedBattleReport(
        Request $request,
        \App\Models\AllianceMessage $message,
        \App\Game\Services\BattleShareService $share,
    ): JsonResponse {
        $city = CityController::cityOf($request);

        return response()->json([
            'report' => $share->reportFor($city, $message),
        ]);
    }
}
