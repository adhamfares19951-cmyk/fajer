<?php

use App\Http\Controllers\Api\V1\AccountComplianceController;
use App\Http\Controllers\Api\V1\AllianceChatController;
use App\Http\Controllers\Api\V1\AllianceController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\BattleController;
use App\Http\Controllers\Api\V1\BonusController;
use App\Http\Controllers\Api\V1\BuildingController;
use App\Http\Controllers\Api\V1\BuildingLevelsController;
use App\Http\Controllers\Api\V1\CityController;
use App\Http\Controllers\Api\V1\CityRecordController;
use App\Http\Controllers\Api\V1\EmirController;
use App\Http\Controllers\Api\V1\EmirExtrasController;
use App\Http\Controllers\Api\V1\EventController;
use App\Http\Controllers\Api\V1\HealthController;
use App\Http\Controllers\Api\V1\HeroController;
use App\Http\Controllers\Api\V1\GiftCodeController;
use App\Http\Controllers\Api\V1\InventoryController;
use App\Http\Controllers\Api\V1\MailController;
use App\Http\Controllers\Api\V1\PalaceMilestonesController;
use App\Http\Controllers\Api\V1\MapController;
use App\Http\Controllers\Api\V1\PetHuntController;
use App\Http\Controllers\Api\V1\PlayerController;
use App\Http\Controllers\Api\V1\PowerController;
use App\Http\Controllers\Api\V1\RallyController;
use App\Http\Controllers\Api\V1\RankingController;
use App\Http\Controllers\Api\V1\ReinforcementController;
use App\Http\Controllers\Api\V1\ReportController;
use App\Http\Controllers\Api\V1\ResearchController;
use App\Http\Controllers\Api\V1\SettingsController;
use App\Http\Controllers\Api\V1\ShopVipController;
use App\Http\Controllers\Api\V1\TimeController;
use App\Http\Controllers\Api\V1\TroopController;
use App\Http\Controllers\Api\V1\TutorialController;
use App\Http\Middleware\TouchUserLastActive;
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

    Route::middleware(['auth:sanctum', TouchUserLastActive::class, 'throttle:120,1'])->group(function () {
        Route::post('auth/logout', [AuthController::class, 'logout']);
        Route::get('me', [AuthController::class, 'me']);
        Route::get('city', [CityController::class, 'show']);
        Route::get('city/next-steps', [CityController::class, 'nextSteps']);
        Route::get('city/bonuses', [BonusController::class, 'show']);
        Route::get('city/power', [PowerController::class, 'show']);
        Route::get('buildings/{type}/levels', [BuildingLevelsController::class, 'show']);
        Route::get('city/palace-milestones', [PalaceMilestonesController::class, 'show']);
        Route::get('city/record', [CityRecordController::class, 'show']);
        Route::post('city/buildings', [BuildingController::class, 'store']);
        Route::post('city/buildings/{building}/upgrade', [BuildingController::class, 'upgrade']);
        Route::post('city/buildings/{building}/demolish', [BuildingController::class, 'demolish']);
        Route::post('city/actions/{action}/cancel', [BuildingController::class, 'cancel']);
        Route::post('city/actions/{action}/speedup', [BuildingController::class, 'speedup']);
        Route::post('city/actions/{action}/smart-speedup/preview', [BuildingController::class, 'smartSpeedupPreview']);
        Route::post('city/actions/{action}/smart-speedup', [BuildingController::class, 'smartSpeedup']);
        Route::post('city/troops/train', [TroopController::class, 'train']);
        Route::post('city/troops/upgrade', [TroopController::class, 'upgrade']);
        Route::post('city/troops/upgrade/{action}/cancel', [TroopController::class, 'cancelUpgrade']);
        Route::post('city/troops/heal', [TroopController::class, 'heal']);
        Route::post('city/troops/heal-all', [TroopController::class, 'healAll']);
        Route::post('city/research', [ResearchController::class, 'start']);
        Route::post('city/research/{action}/cancel', [ResearchController::class, 'cancel']);
        Route::post('city/heroes/pull', [HeroController::class, 'pull']);
        Route::post('city/heroes/{heroKey}/recruit', [HeroController::class, 'recruit']);
        Route::post('city/heroes/{heroKey}/level-up', [HeroController::class, 'levelUp']);
        Route::post('city/heroes/{heroKey}/books', [HeroController::class, 'useBooks']);
        Route::post('city/heroes/{heroKey}/books/preview', [HeroController::class, 'previewBooks']);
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
        // Night 3 / stage 2: sections, favourites and sharing come before the {mail} wildcards.
        // Night 3 / stage 4: who hit me in the last three days.
        Route::get('city/revenge', function (\Illuminate\Http\Request $request, \App\Game\Services\RevengeService $revenge) {
            return response()->json([
                'attackers' => $revenge->attackers(\App\Http\Controllers\Api\V1\CityController::cityOf($request)),
            ]);
        });

        // Night 3 / stage 3: friends and private messages.
        Route::get('social/search', [\App\Http\Controllers\Api\V1\SocialController::class, 'search']);
        Route::get('social/friends', [\App\Http\Controllers\Api\V1\SocialController::class, 'friends']);
        Route::post('social/friends/{city}', [\App\Http\Controllers\Api\V1\SocialController::class, 'request'])->whereNumber('city');
        Route::post('social/friends/{city}/accept', [\App\Http\Controllers\Api\V1\SocialController::class, 'accept'])->whereNumber('city');
        Route::post('social/friends/{city}/decline', [\App\Http\Controllers\Api\V1\SocialController::class, 'decline'])->whereNumber('city');
        Route::delete('social/friends/{city}', [\App\Http\Controllers\Api\V1\SocialController::class, 'remove'])->whereNumber('city');
        Route::get('social/messages', [\App\Http\Controllers\Api\V1\SocialController::class, 'conversations']);
        Route::get('social/messages/{city}', [\App\Http\Controllers\Api\V1\SocialController::class, 'thread'])->whereNumber('city');
        Route::post('social/messages/{city}', [\App\Http\Controllers\Api\V1\SocialController::class, 'send'])->whereNumber('city');
        Route::post('social/messages/{city}/read', [\App\Http\Controllers\Api\V1\SocialController::class, 'markRead'])->whereNumber('city');
        Route::get('social/settings', [\App\Http\Controllers\Api\V1\SocialController::class, 'settings']);
        Route::put('social/settings', [\App\Http\Controllers\Api\V1\SocialController::class, 'saveSettings']);

        Route::get('mail/sections', [MailController::class, 'sections']);
        Route::get('mail', [MailController::class, 'index']);
        Route::post('mail/read-all', [MailController::class, 'markAllRead']);
        Route::post('mail/claim-all', [MailController::class, 'claimAll']);
        Route::post('mail/{mail}/read', [MailController::class, 'markRead'])->whereNumber('mail');
        Route::post('mail/{mail}/claim', [MailController::class, 'claim'])->whereNumber('mail');
        Route::post('mail/{mail}/star', [MailController::class, 'star'])->whereNumber('mail');
        Route::delete('mail/{mail}/star', [MailController::class, 'unstar'])->whereNumber('mail');
        Route::post('mail/{mail}/share', [MailController::class, 'share'])->whereNumber('mail');
        Route::delete('mail/{mail}', [MailController::class, 'destroy'])->whereNumber('mail');
        Route::get('map/chunk', [MapController::class, 'chunk']);
        Route::get('map/search', [MapController::class, 'search']);
        Route::get('map/favorites', [MapController::class, 'favorites']);
        Route::post('map/favorites', [MapController::class, 'addFavorite']);
        Route::delete('map/favorites/{id}', [MapController::class, 'deleteFavorite'])->whereNumber('id');
        Route::post('map/march/preview', [MapController::class, 'preview']);
        Route::post('map/march', [MapController::class, 'march']);
        Route::post('map/march/{id}/recall', [MapController::class, 'recall'])->whereNumber('id');
        Route::get('map/army-presets', [MapController::class, 'armyPresets']);
        Route::put('map/army-presets/{slot}', [MapController::class, 'saveArmyPreset'])->whereNumber('slot');
        Route::post('map/scout', [MapController::class, 'scout']);
        Route::post('city/shield', [MapController::class, 'shield']);
        Route::get('alliances', [AllianceController::class, 'index']);
        Route::post('alliances', [AllianceController::class, 'store']);
        Route::get('alliances/{alliance}', [AllianceController::class, 'showPublic'])->whereNumber('alliance');
        Route::post('alliances/{alliance}/join', [AllianceController::class, 'join']);
        Route::put('alliances/{alliance}/settings', [AllianceController::class, 'updateSettings']);
        Route::patch('alliances/{alliance}/settings', [AllianceController::class, 'updateSettings']);
        Route::get('alliance', [AllianceController::class, 'show']);
        Route::get('alliance/donations', [AllianceController::class, 'donations']);
        Route::get('alliance/reinforcements', [ReinforcementController::class, 'index']);
        Route::get('alliance/reinforcements/target/{cityId}', [ReinforcementController::class, 'targetCapacity'])->whereNumber('cityId');
        Route::post('alliance/reinforcements/send', [ReinforcementController::class, 'send']);
        Route::post('alliance/reinforcements/{marchId}/withdraw', [ReinforcementController::class, 'withdraw'])->whereNumber('marchId');
        Route::post('alliance/reinforcements/{marchId}/send-back', [ReinforcementController::class, 'sendBack'])->whereNumber('marchId');
        Route::get('alliance/war', [RallyController::class, 'war']);
        Route::get('alliance/rallies/{rally}', [RallyController::class, 'show'])->whereNumber('rally');
        Route::post('alliance/rallies', [RallyController::class, 'open']);
        Route::post('alliance/rallies/{rally}/preview', [RallyController::class, 'previewJoin'])->whereNumber('rally');
        Route::post('alliance/rallies/{rally}/join', [RallyController::class, 'join'])->whereNumber('rally');
        Route::post('alliance/rallies/{rally}/withdraw', [RallyController::class, 'withdraw'])->whereNumber('rally');
        Route::post('alliance/rallies/{rally}/kick/{participant}', [RallyController::class, 'kick'])->whereNumber(['rally', 'participant']);
        Route::post('alliance/rallies/{rally}/cancel', [RallyController::class, 'cancel'])->whereNumber('rally');
        Route::post('alliance/leave', [AllianceController::class, 'leave']);
        Route::post('alliance/requests/{joinRequest}/respond', [AllianceController::class, 'respondRequest']);
        Route::post('alliance/members/{member}/rank', [AllianceController::class, 'setRank']);
        Route::post('alliance/members/{member}/kick', [AllianceController::class, 'kick']);
        Route::post('alliance/transfer-leadership', [AllianceController::class, 'transferLeadership']);
        Route::post('alliance/help/{action}', [AllianceController::class, 'help']);
        Route::post('alliance/help-all', [AllianceController::class, 'helpAll']);
        Route::post('alliance/donate', [AllianceController::class, 'donate']);
        Route::post('alliance/shop/buy', [AllianceController::class, 'buyShopItem']);
        Route::get('alliance/chat', [AllianceChatController::class, 'index']);
        Route::get('alliance/chat/latest', [AllianceChatController::class, 'latest']);
        // Night 3 / stage 2: the report behind a shared chat message, alliance members only.
        Route::get('alliance/chat/{message}/battle-report', [AllianceChatController::class, 'sharedBattleReport'])->whereNumber('message');
        Route::post('alliance/chat', [AllianceChatController::class, 'store']);
        Route::get('players/{cityId}', [PlayerController::class, 'show'])->whereNumber('cityId');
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
        Route::post('tutorial/resume', [TutorialController::class, 'resume']);
        Route::post('tutorial/starter/claim', [TutorialController::class, 'claimStarter']);
        Route::get('inventory', [InventoryController::class, 'index']);
        Route::post('inventory/use', [InventoryController::class, 'useItem']);
        Route::post('gift-codes/redeem', [GiftCodeController::class, 'redeem']);
        Route::get('rankings', [RankingController::class, 'index']);
    });
});
