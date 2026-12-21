<?php

namespace App\Http\Controllers\Api\V1;

use App\Game\Services\EmirSkillService;
use App\Game\Services\GemService;
use App\Game\Services\LoadoutService;
use App\Http\Controllers\Controller;
use App\Http\Resources\CityResource;
use App\Models\EmirItem;
use Illuminate\Http\Request;

class EmirExtrasController extends Controller
{
    /** POST /api/v1/city/gems/merge */
    public function mergeGem(Request $request, GemService $gems): CityResource
    {
        $data = $request->validate([
            'gem_key' => ['required', 'string'],
            'grade' => ['required', 'integer', 'min:1', 'max:5'],
            'times' => ['sometimes', 'integer', 'min:1'],
        ]);

        $city = CityController::cityOf($request);
        $gems->merge($city, $data['gem_key'], (int) $data['grade'], (int) ($data['times'] ?? 1));

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/items/{item}/gems/socket */
    public function socketGem(Request $request, EmirItem $item, GemService $gems): CityResource
    {
        $data = $request->validate([
            'socket' => ['required', 'integer', 'min:1', 'max:4'],
            'gem_key' => ['required', 'string'],
            'grade' => ['required', 'integer', 'min:1', 'max:5'],
        ]);

        $city = CityController::cityOf($request);
        $gems->socket($city, $item, (int) $data['socket'], $data['gem_key'], (int) $data['grade']);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/items/{item}/gems/unsocket */
    public function unsocketGem(Request $request, EmirItem $item, GemService $gems): CityResource
    {
        $data = $request->validate([
            'socket' => ['required', 'integer', 'min:1', 'max:4'],
        ]);

        $city = CityController::cityOf($request);
        $gems->unsocket($city, $item, (int) $data['socket']);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/loadouts/save */
    public function saveLoadout(Request $request, LoadoutService $loadouts): CityResource
    {
        $data = $request->validate([
            'slot_index' => ['required', 'integer', 'min:1', 'max:4'],
            'name' => ['required', 'string', 'max:32'],
        ]);

        $city = CityController::cityOf($request);
        $loadouts->save($city, (int) $data['slot_index'], $data['name']);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/loadouts/{slotIndex}/apply */
    public function applyLoadout(Request $request, int $slotIndex, LoadoutService $loadouts): CityResource
    {
        $city = CityController::cityOf($request);
        $loadouts->apply($city, $slotIndex);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/loadouts/unlock */
    public function unlockLoadout(Request $request, LoadoutService $loadouts): CityResource
    {
        $city = CityController::cityOf($request);
        $loadouts->unlockSlot($city);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/skills/upgrade */
    public function upgradeSkill(Request $request, EmirSkillService $skills): CityResource
    {
        $data = $request->validate([
            'node_key' => ['required', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $skills->upgradeNode($city, $data['node_key']);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/skills/activate */
    public function activateSkill(Request $request, EmirSkillService $skills): CityResource
    {
        $data = $request->validate([
            'skill_key' => ['required', 'string'],
        ]);

        $city = CityController::cityOf($request);
        $skills->activateSkill($city, $data['skill_key']);

        return CityController::present($city);
    }

    /** POST /api/v1/city/emir/skills/reset */
    public function resetSkills(Request $request, EmirSkillService $skills): CityResource
    {
        $data = $request->validate([
            'use_gold' => ['sometimes', 'boolean'],
        ]);

        $city = CityController::cityOf($request);
        $skills->resetSkills($city, (bool) ($data['use_gold'] ?? false));

        return CityController::present($city);
    }
}
