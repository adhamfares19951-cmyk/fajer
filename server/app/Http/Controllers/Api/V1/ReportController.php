<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Config\GameConfig;
use App\Game\Services\ContentModerationService;
use App\Http\Controllers\Controller;
use App\Models\ContentReport;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class ReportController extends Controller
{
    /** POST /api/v1/reports — report a player (city_id), alliance (alliance_id), or alliance chat message (message_id). */
    public function store(Request $request, ContentModerationService $moderation): JsonResponse
    {
        $reasons = GameConfig::moderationConfig()['report_reasons'] ?? ['other'];

        if ($request->filled('message_id') || $request->input('target_type') === ContentReport::TARGET_ALLIANCE_MESSAGE) {
            $data = $request->validate([
                'message_id' => ['required', 'integer', 'min:1'],
                'reason' => ['nullable', Rule::in($reasons)],
            ]);

            $report = $moderation->submitReport(
                $request->user(),
                ContentReport::TARGET_ALLIANCE_MESSAGE,
                (int) $data['message_id'],
                $data['reason'] ?? 'harassment',
                null,
            );
        } else {
            $data = $request->validate([
                'target_type' => ['required', Rule::in([ContentReport::TARGET_PLAYER, ContentReport::TARGET_ALLIANCE])],
                'target_id' => ['required', 'integer', 'min:1'],
                'reason' => ['required', Rule::in($reasons)],
                'details' => ['nullable', 'string', 'max:500'],
            ]);

            $report = $moderation->submitReport(
                $request->user(),
                $data['target_type'],
                (int) $data['target_id'],
                $data['reason'],
                $data['details'] ?? null,
            );
        }

        return response()->json([
            'report' => [
                'id' => $report->id,
                'target_type' => $report->target_type,
                'target_id' => $report->target_id,
                'reason' => $report->reason,
                'status' => $report->status,
                'created_at' => $report->created_at?->toIso8601String(),
            ],
        ], 201);
    }
}
