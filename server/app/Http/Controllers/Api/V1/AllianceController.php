<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Config\GameConfig;
use App\Game\Services\AllianceService;
use App\Http\Controllers\Controller;
use App\Models\Alliance;
use App\Models\AllianceJoinRequest;
use App\Models\AllianceMember;
use App\Models\TimedAction;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AllianceController extends Controller
{
    /** GET /api/v1/alliances?q=.. — browse/search kingdom alliances + creation rules. */
    public function index(Request $request, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);
        $cfg = GameConfig::allianceConfig();

        return response()->json([
            'alliances' => $alliances->listAlliances($city, $request->query('q')),
            'rules' => [
                'create_cost_dinar' => (int) $cfg['create_cost_dinar'],
                'tag_length' => (int) $cfg['tag_length'],
                'emblems' => $cfg['emblems'],
                'join_modes' => $cfg['join_modes'],
            ],
        ]);
    }

    /** GET /api/v1/alliances/{alliance} — read-only public alliance profile card (Batch 20a). */
    public function showPublic(Request $request, Alliance $alliance, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json([
            'alliance' => $alliances->presentPublicAlliance($city, $alliance),
        ]);
    }

    /** GET /api/v1/alliance — current player's alliance details (null if none). */
    public function show(Request $request, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json([
            'alliance' => $alliances->presentAlliance($city),
        ]);
    }

    /** POST /api/v1/alliances — found a new alliance (costs dinar, not gold). */
    public function store(Request $request, AllianceService $alliances): JsonResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'min:3', 'max:40'],
            'tag' => ['required', 'string', 'min:3', 'max:6'],
            'emblem' => ['required', 'string'],
            'join_mode' => ['nullable', 'string'],
            'description' => ['nullable', 'string', 'max:200'],
        ]);

        $city = CityController::cityOf($request);
        $alliances->create(
            $city,
            $data['name'],
            $data['tag'],
            $data['emblem'],
            $data['join_mode'] ?? Alliance::JOIN_OPEN,
            $data['description'] ?? null,
        );

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['alliance_detail' => $alliances->presentAlliance($city)],
        ), 201);
    }

    /** POST /api/v1/alliances/{alliance}/join — join open alliance or submit request. */
    public function join(Request $request, Alliance $alliance, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);
        $res = $alliances->join($city, $alliance);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'join_result' => $res,
                'alliance_detail' => $alliances->presentAlliance($city),
            ],
        ));
    }

    /** POST /api/v1/alliance/leave — leave current alliance. */
    public function leave(Request $request, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);
        $alliances->leave($city);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            ['alliance_detail' => null],
        ));
    }

    /** POST /api/v1/alliance/requests/{joinRequest}/respond — approve/reject (R4/R5). */
    public function respondRequest(Request $request, AllianceJoinRequest $joinRequest, AllianceService $alliances): JsonResponse
    {
        $data = $request->validate(['approve' => ['required', 'boolean']]);
        $city = CityController::cityOf($request);
        $alliances->respondRequest($city, $joinRequest, (bool) $data['approve']);

        return response()->json(['alliance' => $alliances->presentAlliance($city)]);
    }

    /** POST /api/v1/alliance/members/{member}/rank — set R1..R4 (R5 only). */
    public function setRank(Request $request, AllianceMember $member, AllianceService $alliances): JsonResponse
    {
        $data = $request->validate(['rank' => ['required', 'integer', 'min:1', 'max:4']]);
        $city = CityController::cityOf($request);
        $alliances->setRank($city, $member, (int) $data['rank']);

        return response()->json(['alliance' => $alliances->presentAlliance($city)]);
    }

    /** POST /api/v1/alliance/members/{member}/kick — kick lower rank (R4/R5). */
    public function kick(Request $request, AllianceMember $member, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);
        $alliances->kick($city, $member);

        return response()->json(['alliance' => $alliances->presentAlliance($city)]);
    }

    /** POST /api/v1/alliance/transfer-leadership — transfer R5 to another member. */
    public function transferLeadership(Request $request, AllianceService $alliances): JsonResponse
    {
        $data = $request->validate(['member_id' => ['required', 'integer']]);
        $city = CityController::cityOf($request);
        $target = AllianceMember::query()->findOrFail((int) $data['member_id']);
        $alliances->transferLeadership($city, $target);

        return response()->json(['alliance' => $alliances->presentAlliance($city)]);
    }

    /** POST /api/v1/alliance/help/{action} — help one mate's timer. */
    public function help(Request $request, TimedAction $action, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);
        $res = $alliances->helpAction($city, $action);

        return response()->json([
            'help' => $res,
            'alliance' => $alliances->presentAlliance($city),
        ]);
    }

    /** POST /api/v1/alliance/help-all — help all eligible mates' timers. */
    public function helpAll(Request $request, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);
        $res = $alliances->helpAll($city);

        return response()->json([
            'help' => $res,
            'alliance' => $alliances->presentAlliance($city),
        ]);
    }

    /** POST /api/v1/alliance/donate — donate resources to an alliance tech. */
    public function donate(Request $request, AllianceService $alliances): JsonResponse
    {
        $data = $request->validate([
            'tech_key' => ['required', 'string'],
            'resource' => ['required', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $res = $alliances->donate($city, $data['tech_key'], $data['resource']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'donation' => $res,
                'alliance_detail' => $alliances->presentAlliance($city),
            ],
        ));
    }

    /** POST /api/v1/alliance/shop/buy — purchase with alliance honor points only (never gold). */
    public function buyShopItem(Request $request, AllianceService $alliances): JsonResponse
    {
        $data = $request->validate(['item_key' => ['required', 'string']]);
        $city = CityController::cityOf($request);
        $res = $alliances->buyShopItem($city, $data['item_key']);

        return response()->json(array_merge(
            CityController::present($city)->resolve($request),
            [
                'purchase' => $res,
                'alliance_detail' => $alliances->presentAlliance($city),
            ],
        ));
    }

    /** PATCH /api/v1/alliances/{alliance}/settings — R4/R5 set the description, join mode and floor. */
    public function updateSettings(Request $request, Alliance $alliance, AllianceService $alliances): JsonResponse
    {
        $data = $request->validate([
            'description' => ['nullable', 'string', 'max:200'],
            'join_mode' => ['nullable', 'string', 'max:16'],
            'min_palace_level' => ['nullable', 'integer', 'min:0', 'max:25'],
            'min_power' => ['nullable', 'integer', 'min:0'],
        ]);

        $city = CityController::cityOf($request);
        $updated = $alliances->updateSettings($city, $alliance, $data);

        return response()->json([
            'alliance' => $alliances->presentPublicAlliance($city, $updated->fresh()),
        ]);
    }

    /** GET /api/v1/alliance/donations — the ranking, this week and all time. */
    public function donations(Request $request, AllianceService $alliances): JsonResponse
    {
        $city = CityController::cityOf($request);

        return response()->json($alliances->donationRanking($city));
    }
}
