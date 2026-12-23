<?php

use App\Http\Controllers\Api\V1\AccountComplianceController;
use App\Http\Controllers\Api\V1\AllianceController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\BattleController;
use App\Http\Controllers\Api\V1\BonusController;
use App\Http\Controllers\Api\V1\BuildingController;
use App\Http\Controllers\Api\V1\CityController;
use App\Http\Controllers\Api\V1\EmirController;
use App\Http\Controllers\Api\V1\EmirExtrasController;
use App\Http\Controllers\Api\V1\EventController;
use App\Http\Controllers\Api\V1\HealthController;
use App\Http\Controllers\Api\V1\HeroController;
use App\Http\Controllers\Api\V1\MapController;
use App\Http\Controllers\Api\V1\PetHuntController;
use App\Http\Controllers\Api\V1\ReportController;
use App\Http\Controllers\Api\V1\ResearchController;
use App\Http\Controllers\Api\V1\SettingsController;
use App\Http\Controllers\Api\V1\ShopVipController;
use App\Http\Controllers\Api\V1\TimeController;
use App\Http\Controllers\Api\V1\TroopController;
use App\Http\Controllers\Api\V1\TutorialController;
use Illuminate\Support\Facades\Route;

/*
| Game API v1 — consumed by the Flutter app (CLAUDE.md §2).
*/

Route::prefix('v1')->group(function () {
    Route::get('time', TimeController::class)->middleware('throttle:120,1');
    Route::get('health', HealthController::class)->middleware('throttle:120,1');
    Route::get('privacy', [AccountComplianceController::class, 'privacy'])->middleware('throttle:120,1');

    Route::middleware('throttle:auth-device')->group(function () {
        Route::post('auth/register', [AuthController::class, 'register']);
        Route::post('auth/login', [AuthController::class, 'login']);
    });

    Route::middleware(['auth:sanctum', 'throttle:120,1'])->group(function () {
        Route::post('auth/logout', [AuthController::class, 'logout']);
        Route::get('me', [AuthController::class, 'me']);
        Route::get('city', [CityController::class, 'show']);
        Route::get('city/bonuses', [BonusController::class, 'show']);
        Route::post('city/buildings', [BuildingController::class, 'store']);
        Route::post('city/buildings/{building}/upgrade', [BuildingController::class, 'upgrade']);
        Route::post('city/actions/{action}/speedup', [BuildingController::class, 'speedup']);
        Route::post('city/troops/train', [TroopController::class, 'train']);
        Route::post('city/troops/heal', [TroopController::class, 'heal']);
        Route::post('city/troops/heal-all', [TroopController::class, 'healAll']);
        Route::post('city/research', [ResearchController::class, 'start']);
        Route::post('city/heroes/pull', [HeroController::class, 'pull']);
        Route::post('city/heroes/{heroKey}/recruit', [HeroController::class, 'recruit']);
        Route::post('city/heroes/{heroKey}/level-up', [HeroController::class, 'levelUp']);
        Route::post('city/heroes/{heroKey}/star-up', [HeroController::class, 'starUp']);
        Route::post('city/heroes/{heroKey}/convert-shards', [HeroController::class, 'convertShards']);
        Route::post('city/emir/chest/daily', [EmirController::class, 'dailyChest']);
        Route::post('city/emir/chest/starter', [EmirController::class, 'starterChest']);
        Route::post('city/emir/items/{item}/equip', [EmirController::class, 'equip']);
        Route::post('city/emir/items/{item}/unequip', [EmirController::class, 'unequip']);
        Route::post('city/forge/craft', [EmirController::class, 'craft']);
        Route::post('city/forge/items/{item}/dismantle', [EmirController::class, 'dismantle']);
        Route::post('city/forge/materials/merge', [EmirController::class, 'mergeMaterial']);
        Route::post('city/forge/materials/split', [EmirController::class, 'splitMaterial']);
        Route::post('city/gems/merge', [EmirExtrasController::class, 'mergeGem']);
        Route::post('city/emir/items/{item}/gems/socket', [EmirExtrasController::class, 'socketGem']);
        Route::post('city/emir/items/{item}/gems/unsocket', [EmirExtrasController::class, 'unsocketGem']);
        Route::post('city/emir/loadouts/save', [EmirExtrasController::class, 'saveLoadout']);
        Route::post('city/emir/loadouts/{slotIndex}/apply', [EmirExtrasController::class, 'applyLoadout']);
        Route::post('city/emir/loadouts/unlock', [EmirExtrasController::class, 'unlockLoadout']);
        Route::post('city/emir/skills/upgrade', [EmirExtrasController::class, 'upgradeSkill']);
        Route::post('city/emir/skills/activate', [EmirExtrasController::class, 'activateSkill']);
        Route::post('city/emir/skills/reset', [EmirExtrasController::class, 'resetSkills']);
        Route::post('city/battle/simulate', [BattleController::class, 'simulate']);
        Route::post('city/battle/practice', [BattleController::class, 'practice']);
        Route::get('city/battle/reports', [BattleController::class, 'reports']);
        Route::get('map/chunk', [MapController::class, 'chunk']);
        Route::post('map/march', [MapController::class, 'march']);
        Route::post('map/scout', [MapController::class, 'scout']);
        Route::post('city/shield', [MapController::class, 'shield']);
        Route::get('alliances', [AllianceController::class, 'index']);
        Route::post('alliances', [AllianceController::class, 'store']);
        Route::post('alliances/{alliance}/join', [AllianceController::class, 'join']);
        Route::get('alliance', [AllianceController::class, 'show']);
        Route::post('alliance/leave', [AllianceController::class, 'leave']);
        Route::post('alliance/requests/{joinRequest}/respond', [AllianceController::class, 'respondRequest']);
        Route::post('alliance/members/{member}/rank', [AllianceController::class, 'setRank']);
        Route::post('alliance/members/{member}/kick', [AllianceController::class, 'kick']);
        Route::post('alliance/transfer-leadership', [AllianceController::class, 'transferLeadership']);
        Route::post('alliance/help/{action}', [AllianceController::class, 'help']);
        Route::post('alliance/help-all', [AllianceController::class, 'helpAll']);
        Route::post('alliance/donate', [AllianceController::class, 'donate']);
        Route::post('alliance/shop/buy', [AllianceController::class, 'buyShopItem']);
        Route::get('events', [EventController::class, 'show']);
        Route::post('events/daily/chest', [EventController::class, 'claimDailyChest']);
        Route::post('events/sign-in', [EventController::class, 'claimSignIn']);
        Route::post('events/achievements/claim', [EventController::class, 'claimAchievement']);
        Route::post('events/titles/equip', [EventController::class, 'equipTitle']);
        Route::post('events/race/claim', [EventController::class, 'claimRaceMilestone']);
        Route::post('events/seasonal/claim', [EventController::class, 'claimSeasonal']);
        Route::get('pets', [PetHuntController::class, 'show']);
        Route::post('pets/hunt/start', [PetHuntController::class, 'startHunt']);
        Route::post('pets/hunt/finish', [PetHuntController::class, 'finishHunt']);
        Route::post('pets/shop/buy', [PetHuntController::class, 'buyShopItem']);
        Route::post('pets/{petKey}/unlock', [PetHuntController::class, 'unlock']);
        Route::post('pets/{petKey}/activate', [PetHuntController::class, 'activate']);
        Route::post('pets/{petKey}/feed', [PetHuntController::class, 'feed']);
        Route::get('shop', [ShopVipController::class, 'show']);
        Route::post('shop/verify', [ShopVipController::class, 'verifyPurchase']);
        Route::post('vip/daily', [ShopVipController::class, 'claimDailyVip']);
        Route::post('vip/cosmetics/equip', [ShopVipController::class, 'equipCosmetic']);
        Route::post('devices/fcm-token', [AccountComplianceController::class, 'registerFcmToken']);
        Route::post('reports', [ReportController::class, 'store']);
        Route::get('settings', [SettingsController::class, 'show']);
        Route::put('settings/notifications', [SettingsController::class, 'notifications']);
        Route::post('settings/blocks', [SettingsController::class, 'block']);
        Route::delete('settings/blocks/{cityId}', [SettingsController::class, 'unblock'])->whereNumber('cityId');
        Route::delete('account', [AccountComplianceController::class, 'deleteAccount']);
        Route::get('tutorial', [TutorialController::class, 'show']);
        Route::post('tutorial/claim', [TutorialController::class, 'claim']);
        Route::post('tutorial/skip', [TutorialController::class, 'skip']);
    });
});
