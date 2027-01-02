import '../../../core/api/api_client.dart';
import '../../../core/clock/server_clock.dart';
import 'alliance_chat_message.dart';
import 'city.dart';
import 'mail.dart';
import 'next_step.dart';
import 'social.dart';
import 'player_profile.dart';
import 'player_settings.dart';
import 'reward.dart';

/// Every city endpoint answers with the whole city, so each call returns a fresh [City].
class CityRepository {
  CityRepository({required ApiClient api, required ServerClock clock})
      : _api = api,
        _clock = clock;

  final ApiClient _api;
  final ServerClock _clock;

  Future<City> fetch() async => _read(await _api.get('/city'));

  Future<City> upgrade(int buildingId) async =>
      _read(await _api.post('/city/buildings/$buildingId/upgrade'));

  Future<City> demolish(int buildingId) async =>
      _read(await _api.post('/city/buildings/$buildingId/demolish'));

  /// [plot] is null for buildings inside the wall.
  Future<City> build(String type, {int? plot}) async => _read(await _api
      .post('/city/buildings', {'type': type, if (plot != null) 'plot': plot}));

  /// [mode] is `free` or `gold`.

  /// Night 3 / stage 5: the server picks the speedup that wastes least; this asks what it would spend.
  Future<Map<String, dynamic>> smartSpeedupPreview(int actionId) async {
    final res = await _api.post('/city/actions/$actionId/smart-speedup/preview', const {});
    return Map<String, dynamic>.from((res['preview'] as Map?) ?? const {});
  }

  Future<City> smartSpeedup(int actionId) async {
    final res = await _api.post('/city/actions/$actionId/smart-speedup', const {});
    return _read(Map<String, dynamic>.from((res['city'] as Map?) ?? const {}));
  }

  /// Cancelling a build or a demolition.
  Future<Map<String, dynamic>> cancelAction(int actionId) async {
    final res = await _api.post('/city/actions/$actionId/cancel', const {});
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> cancelResearch(int actionId) async {
    final res = await _api.post('/city/research/$actionId/cancel', const {});
    return Map<String, dynamic>.from(res);
  }

  Future<Map<String, dynamic>> cancelUpgrade(int actionId) async {
    final res = await _api.post('/city/troops/upgrade/$actionId/cancel', const {});
    return Map<String, dynamic>.from(res);
  }

  Future<City> speedup(int actionId, String mode) async =>
      _read(await _api.post('/city/actions/$actionId/speedup', {'mode': mode}));

  Future<City> trainTroops({
    required String type,
    required int tier,
    required int count,
  }) async =>
      _read(await _api.post('/city/troops/train', {
        'type': type,
        'tier': tier,
        'count': count,
      }));

  Future<City> upgradeTroops({
    required String type,
    required int fromTier,
    required int toTier,
    required int count,
  }) async =>
      _read(await _api.post('/city/troops/upgrade', {
        'type': type,
        'from_tier': fromTier,
        'to_tier': toTier,
        'count': count,
      }));

  Future<City> healTroops({
    required String type,
    required int tier,
    required int count,
  }) async =>
      _read(await _api.post('/city/troops/heal', {
        'type': type,
        'tier': tier,
        'count': count,
      }));

  /// Every wounded soldier and broken engine in one timer.
  Future<City> healAllTroops() async =>
      _read(await _api.post('/city/troops/heal-all'));

  Future<City> startResearch(String techKey) async =>
      _read(await _api.post('/city/research', {'tech_key': techKey}));

  Future<({City city, HeroPullResult? pull})> pullHero({
    required String banner,
    required bool free,
  }) async {
    final json = await _api.post('/city/heroes/pull', {
      'banner': banner,
      'free': free,
    });
    final city = _read(json);
    final pullJson = json['pull'];
    final pull = pullJson is Map<String, dynamic>
        ? HeroPullResult.fromJson(pullJson)
        : null;
    return (city: city, pull: pull);
  }

  Future<City> recruitHero(String heroKey) async =>
      _read(await _api.post('/city/heroes/$heroKey/recruit'));

  Future<City> levelUpHero(String heroKey) async =>
      _read(await _api.post('/city/heroes/$heroKey/level-up'));

  /// Spend training books on one hero (night 2, stage 4).
  Future<City> useHeroBooks(String heroKey, Map<String, int> items) async =>
      _read(await _api.post('/city/heroes/$heroKey/books', {'items': items}));

  /// What the books would do, without spending them.
  Future<Map<String, dynamic>> previewHeroBooks(
    String heroKey,
    Map<String, int> items,
  ) async =>
      await _api.post('/city/heroes/$heroKey/books/preview', {'items': items});

  Future<City> starUpHero(String heroKey) async =>
      _read(await _api.post('/city/heroes/$heroKey/star-up'));

  Future<City> convertUniversalShards({
    required String heroKey,
    required int count,
  }) async =>
      _read(await _api.post('/city/heroes/$heroKey/convert-shards', {
        'count': count,
      }));

  /// [chest] is `daily` or `starter`.
  Future<({City city, Reward reward})> claimEmirChest(String chest) async {
    final json = await _api.post('/city/emir/chest/$chest');
    return (city: _read(json), reward: Reward.fromJson(json['reward']));
  }

  Future<City> equipItem(int itemId, {String? slot}) async => _read(
        await _api.post('/city/emir/items/$itemId/equip', {
          if (slot != null) 'slot': slot,
        }),
      );

  Future<City> unequipItem(int itemId) async =>
      _read(await _api.post('/city/emir/items/$itemId/unequip'));

  Future<City> craftItem({
    required String setKey,
    required String slotType,
    required String quality,
    int? baseItemId,
  }) async =>
      _read(await _api.post('/city/forge/craft', {
        'set_key': setKey,
        'slot_type': slotType,
        'quality': quality,
        if (baseItemId != null) 'base_item_id': baseItemId,
      }));

  Future<City> dismantleItem(int itemId) async =>
      _read(await _api.post('/city/forge/items/$itemId/dismantle'));

  Future<City> mergeMaterial({
    required String materialKey,
    required String quality,
    int times = 1,
  }) async =>
      _read(await _api.post('/city/forge/materials/merge', {
        'material_key': materialKey,
        'quality': quality,
        'times': times,
      }));

  Future<City> splitMaterial({
    required String materialKey,
    required String quality,
    int times = 1,
  }) async =>
      _read(await _api.post('/city/forge/materials/split', {
        'material_key': materialKey,
        'quality': quality,
        'times': times,
      }));

  Future<City> mergeGem({
    required String gemKey,
    required int grade,
    int times = 1,
  }) async =>
      _read(await _api.post('/city/gems/merge', {
        'gem_key': gemKey,
        'grade': grade,
        'times': times,
      }));

  Future<City> socketGem({
    required int itemId,
    required int socket,
    required String gemKey,
    required int grade,
  }) async =>
      _read(await _api.post('/city/emir/items/$itemId/gems/socket', {
        'socket': socket,
        'gem_key': gemKey,
        'grade': grade,
      }));

  Future<City> unsocketGem({
    required int itemId,
    required int socket,
  }) async =>
      _read(await _api.post('/city/emir/items/$itemId/gems/unsocket', {
        'socket': socket,
      }));

  Future<City> saveLoadout({
    required int slotIndex,
    required String name,
  }) async =>
      _read(await _api.post('/city/emir/loadouts/save', {
        'slot_index': slotIndex,
        'name': name,
      }));

  Future<City> applyLoadout(int slotIndex) async =>
      _read(await _api.post('/city/emir/loadouts/$slotIndex/apply'));

  Future<City> unlockLoadout() async =>
      _read(await _api.post('/city/emir/loadouts/unlock'));

  Future<City> upgradeEmirSkill(String nodeKey) async =>
      _read(await _api.post('/city/emir/skills/upgrade', {'node_key': nodeKey}));

  Future<City> activateEmirSkill(String skillKey) async => _read(
        await _api.post('/city/emir/skills/activate', {'skill_key': skillKey}),
      );

  Future<City> resetEmirSkills() async => _read(
        await _api.post('/city/emir/skills/reset'),
      );

  Future<Map<String, dynamic>> simulateBattle({
    required List<Map<String, dynamic>> troops,
    required String formation,
    required String presetKey,
    int? heroId,
  }) async {
    final res = await _api.post('/city/battle/simulate', {
      'troops': troops,
      'formation': formation,
      'preset_key': presetKey,
      if (heroId != null) 'hero_id': heroId,
    });
    return (res['simulation'] as Map<String, dynamic>?) ?? const {};
  }

  Future<({City city, Map<String, dynamic> report})> practiceBattle({
    required List<Map<String, dynamic>> troops,
    required String formation,
    required String presetKey,
    int? heroId,
  }) async {
    final json = await _api.post('/city/battle/practice', {
      'troops': troops,
      'formation': formation,
      'preset_key': presetKey,
      if (heroId != null) 'hero_id': heroId,
    });
    final city = _read(json);
    final report = (json['report'] as Map<String, dynamic>?) ?? const {};
    return (city: city, report: report);
  }

  Future<List<Map<String, dynamic>>> fetchBattleReports() async {
    final json = await _api.get('/city/battle/reports');
    return ((json['reports'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  Future<Map<String, dynamic>> fetchMapChunk({int? x, int? y}) async {
    final query = (x != null && y != null) ? '?x=$x&y=$y' : '';
    return await _api.get('/map/chunk$query');
  }

  Future<City> dispatchMarch({
    required int toX,
    required int toY,
    required String purpose,
    required List<Map<String, dynamic>> troops,
    String formation = 'balanced',
    int? heroId,
    String? requestId,
  }) async =>
      _read(await _api.post('/map/march', {
        'to_x': toX,
        'to_y': toY,
        'purpose': purpose,
        'troops': troops,
        'formation': formation,
        if (heroId != null) 'hero_id': heroId,
        if (requestId != null) 'request_id': requestId,
      }));

  Future<MarchPreview> previewMarch({
    required int toX,
    required int toY,
    required String purpose,
    required List<Map<String, dynamic>> troops,
    String formation = 'balanced',
    int? heroId,
  }) async {
    final json = await _api.post('/map/march/preview', {
      'to_x': toX,
      'to_y': toY,
      'purpose': purpose,
      'troops': troops,
      'formation': formation,
      if (heroId != null) 'hero_id': heroId,
    });
    return MarchPreview.fromJson(json);
  }

  Future<City> recallMarch(int marchId) async =>
      _read(await _api.post('/map/march/$marchId/recall'));

  Future<List<ArmyPreset>> fetchArmyPresets() async {
    final json = await _api.get('/map/army-presets');
    return ((json['presets'] as List?) ?? const [])
        .map((e) => ArmyPreset.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ArmyPreset>> saveArmyPreset({
    required int slot,
    required List<Map<String, dynamic>> troops,
    String? name,
  }) async {
    final json = await _api.put('/map/army-presets/$slot', {
      'troops': troops,
      if (name != null) 'name': name,
    });
    return ((json['presets'] as List?) ?? const [])
        .map((e) => ArmyPreset.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MapSearchResult>> searchMap({
    required String type,
    required int level,
    String? resource,
  }) async {
    final q = StringBuffer('/map/search?type=$type&level=$level');
    if (type == 'resource' && resource != null && resource.isNotEmpty) {
      q.write('&resource=$resource');
    }
    final json = await _api.get(q.toString());
    return ((json['results'] as List?) ?? const [])
        .map((e) => MapSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MapFavoriteItem>> fetchFavorites() async {
    final json = await _api.get('/map/favorites');
    return ((json['favorites'] as List?) ?? const [])
        .map((e) => MapFavoriteItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MapFavoriteItem>> addFavorite({
    required int x,
    required int y,
    String? label,
  }) async {
    final json = await _api.post('/map/favorites', {
      'x': x,
      'y': y,
      if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
    });
    return ((json['favorites'] as List?) ?? const [])
        .map((e) => MapFavoriteItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<MapFavoriteItem>> deleteFavorite(int id) async {
    final json = await _api.delete('/map/favorites/$id');
    return ((json['favorites'] as List?) ?? const [])
        .map((e) => MapFavoriteItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<BagItem>> fetchInventory() async {
    final json = await _api.get('/inventory');
    return ((json['items'] as List?) ?? const [])
        .map((e) => BagItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<({City city, List<BagItem> items, Map<String, dynamic> usedItem})>
      useItem({
    required String itemKey,
    Map<String, dynamic>? target,
  }) async {
    final json = await _api.post('/inventory/use', {
      'item_key': itemKey,
      if (target != null) 'target': target,
    });
    final city = _read(json);
    final items = ((json['items'] as List?) ?? const [])
        .map((e) => BagItem.fromJson(e as Map<String, dynamic>))
        .toList();
    final usedItem = (json['used_item'] as Map<String, dynamic>?) ?? const {};
    return (city: city, items: items, usedItem: usedItem);
  }

  Future<RankingBoard> fetchRankings({String type = 'cities'}) async {
    final json = await _api.get('/rankings?type=$type');
    return RankingBoard.fromJson(json);
  }

  Future<({City city, Map<String, dynamic> scout})> scoutTile(
      int tileId) async {
    final json = await _api.post('/map/scout', {'tile_id': tileId});
    final city = _read(json);
    final scout = (json['scout'] as Map<String, dynamic>?) ?? const {};
    return (city: city, scout: scout);
  }

  Future<City> activateShield(String tier, {required bool fromBag}) async =>
      _read(await _api.post('/city/shield', {
        'tier': tier,
        'source': fromBag ? 'item' : 'gold',
      }));

  Future<Map<String, dynamic>> fetchAlliances({String? q}) async {
    final query = (q != null && q.trim().isNotEmpty)
        ? '?q=${Uri.encodeQueryComponent(q.trim())}'
        : '';
    return await _api.get('/alliances$query');
  }

  /// Night 3 / stage 7: donations this week and all time.
  /// Night 3 / stage 7: R4/R5 edit the description, join mode and the floor.
  Future<Map<String, dynamic>> updateAllianceSettings(
    int allianceId, {
    String? description,
    String? joinMode,
    int? minPalaceLevel,
    int? minPower,
  }) async =>
      await _api.put('/alliances/$allianceId/settings', {
        'description': description,
        'join_mode': joinMode,
        'min_palace_level': minPalaceLevel,
        'min_power': minPower,
      });

  /// Night 3 / stage 8: seven days from today, today first.
  Future<Map<String, dynamic>> fetchEventWeek() async =>
      await _api.get('/events/week');

  Future<Map<String, dynamic>> fetchAllianceDonations() async =>
      await _api.get('/alliance/donations');

  Future<Map<String, dynamic>?> fetchMyAlliance() async {
    final res = await _api.get('/alliance');
    return res['alliance'] as Map<String, dynamic>?;
  }

  Future<({City city, Map<String, dynamic>? detail})> createAlliance({
    required String name,
    required String tag,
    required String emblem,
    required String joinMode,
    String? description,
  }) async {
    final json = await _api.post('/alliances', {
      'name': name,
      'tag': tag,
      'emblem': emblem,
      'join_mode': joinMode,
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
    });
    return (
      city: _read(json),
      detail: json['alliance_detail'] as Map<String, dynamic>?,
    );
  }

  Future<({City city, String status, Map<String, dynamic>? detail})>
      joinAlliance(int allianceId) async {
    final json = await _api.post('/alliances/$allianceId/join');
    final jr = (json['join_result'] as Map<String, dynamic>?) ?? const {};
    return (
      city: _read(json),
      status: (jr['status'] as String?) ?? 'joined',
      detail: json['alliance_detail'] as Map<String, dynamic>?,
    );
  }

  Future<City> leaveAlliance() async =>
      _read(await _api.post('/alliance/leave'));

  Future<Map<String, dynamic>?> respondAllianceRequest(
    int requestId, {
    required bool approve,
  }) async {
    final json = await _api.post('/alliance/requests/$requestId/respond', {
      'approve': approve,
    });
    return json['alliance'] as Map<String, dynamic>?;
  }

  Future<Map<String, dynamic>?> setAllianceMemberRank(
    int memberId,
    int rank,
  ) async {
    final json =
        await _api.post('/alliance/members/$memberId/rank', {'rank': rank});
    return json['alliance'] as Map<String, dynamic>?;
  }

  Future<Map<String, dynamic>?> kickAllianceMember(int memberId) async {
    final json = await _api.post('/alliance/members/$memberId/kick');
    return json['alliance'] as Map<String, dynamic>?;
  }

  Future<Map<String, dynamic>?> transferAllianceLeadership(int memberId) async {
    final json = await _api.post('/alliance/transfer-leadership', {
      'member_id': memberId,
    });
    return json['alliance'] as Map<String, dynamic>?;
  }

  Future<Map<String, dynamic>?> helpAllianceAction(int actionId) async {
    final json = await _api.post('/alliance/help/$actionId');
    return json['alliance'] as Map<String, dynamic>?;
  }

  Future<({int helpedCount, int honorGained, Map<String, dynamic>? alliance})>
      helpAllAllianceActions() async {
    final json = await _api.post('/alliance/help-all');
    final help = (json['help'] as Map<String, dynamic>?) ?? const {};
    return (
      helpedCount: (help['helped_count'] as num?)?.toInt() ?? 0,
      honorGained: (help['honor_gained'] as num?)?.toInt() ?? 0,
      alliance: json['alliance'] as Map<String, dynamic>?,
    );
  }

  Future<({City city, Map<String, dynamic>? detail})> donateAllianceTech({
    required String techKey,
    required String resource,
  }) async {
    final json = await _api.post('/alliance/donate', {
      'tech_key': techKey,
      'resource': resource,
    });
    return (
      city: _read(json),
      detail: json['alliance_detail'] as Map<String, dynamic>?,
    );
  }

  Future<({City city, Map<String, dynamic>? detail})> buyAllianceShopItem(
    String itemKey,
  ) async {
    final json = await _api.post('/alliance/shop/buy', {'item_key': itemKey});
    return (
      city: _read(json),
      detail: json['alliance_detail'] as Map<String, dynamic>?,
    );
  }

  Future<AllianceChatPage> fetchAllianceChat({
    int? beforeId,
    int? afterId,
    int? limit,
  }) async {
    final params = <String>[];
    if (beforeId != null) params.add('before_id=$beforeId');
    if (afterId != null) params.add('after_id=$afterId');
    if (limit != null) params.add('limit=$limit');
    final query = params.isEmpty ? '' : '?${params.join('&')}';
    final json = await _api.get('/alliance/chat$query');
    return AllianceChatPage.fromJson(json);
  }

  Future<LatestAllianceMessage> fetchLatestAllianceMessage() async {
    final json = await _api.get('/alliance/chat/latest');
    final message = json['message'] as Map<String, dynamic>?;
    return (
      message: message == null ? null : AllianceChatMessage.fromJson(message),
      pollIntervalSeconds:
          (json['poll_interval_seconds'] as num?)?.toInt() ?? 20,
    );
  }

  Future<PlayerProfile> fetchPlayerProfile(int cityId) async {
    final json = await _api.get('/players/$cityId');
    return PlayerProfile.fromJson(
      (json['player'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> reportPlayer({
    required int cityId,
    required String reason,
  }) async {
    await _api.post('/reports', {
      'target_type': 'player',
      'target_id': cityId,
      'reason': reason,
    });
  }

  Future<AllianceChatMessage> sendAllianceChat({
    required String body,
    required String clientMessageId,
  }) async {
    final json = await _api.post('/alliance/chat', {
      'body': body,
      'client_message_id': clientMessageId,
    });
    return AllianceChatMessage.fromJson(
      (json['message'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> reportAllianceMessage({
    required int messageId,
    String reason = 'harassment',
  }) async {
    await _api.post('/reports', {
      'message_id': messageId,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> fetchEvents() async =>
      await _api.get('/events');

  Future<({City city, Map<String, dynamic> events, Reward reward})> claimDailyQuestChest(
    int threshold,
  ) async {
    final json =
        await _api.post('/events/daily/chest', {'threshold': threshold});
    return (
      city: _read(json),
      events: (json['events'] as Map<String, dynamic>?) ?? const {},
      reward: Reward.fromJson(json['reward']),
    );
  }

  Future<({City city, Map<String, dynamic> events, Reward reward})> claimSignIn() async {
    final json = await _api.post('/events/sign-in');
    return (
      city: _read(json),
      events: (json['events'] as Map<String, dynamic>?) ?? const {},
      reward: Reward.fromJson((json['sign_in_claim'] as Map?)?['reward']),
    );
  }

  Future<({City city, Map<String, dynamic> events, Reward reward})> claimAchievement(
    String achievementKey,
  ) async {
    final json = await _api.post('/events/achievements/claim', {
      'achievement_key': achievementKey,
    });
    return (
      city: _read(json),
      events: (json['events'] as Map<String, dynamic>?) ?? const {},
      reward: _achievementReward(json['achievement_claim']),
    );
  }

  Future<({City city, Map<String, dynamic> events})> equipTitle(
    String? titleKey,
  ) async {
    final json = await _api.post('/events/titles/equip', {
      'title_key': titleKey,
    });
    return (
      city: _read(json),
      events: (json['events'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<({City city, Map<String, dynamic> events, Reward reward})> claimRaceMilestone(
    int milestone,
  ) async {
    final json =
        await _api.post('/events/race/claim', {'milestone': milestone});
    return (
      city: _read(json),
      events: (json['events'] as Map<String, dynamic>?) ?? const {},
      reward: Reward.fromJson(json['reward']),
    );
  }

  Future<({City city, Map<String, dynamic> events, Reward reward})> claimSeasonalEvent(
    String eventKey,
  ) async {
    final json =
        await _api.post('/events/seasonal/claim', {'event_key': eventKey});
    return (
      city: _read(json),
      events: (json['events'] as Map<String, dynamic>?) ?? const {},
      reward: Reward.fromJson(json['reward']),
    );
  }

  Future<Map<String, dynamic>> fetchPets() async => await _api.get('/pets');

  Future<({City city, Map<String, dynamic> petsDetail})> unlockPet(
    String petKey,
  ) async {
    final json = await _api.post('/pets/$petKey/unlock');
    return (
      city: _read(json),
      petsDetail: (json['pets_detail'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<({City city, Map<String, dynamic> petsDetail})> activatePet(
    String petKey,
  ) async {
    final json = await _api.post('/pets/$petKey/activate');
    return (
      city: _read(json),
      petsDetail: (json['pets_detail'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<({City city, Map<String, dynamic> petsDetail})> feedPet(
    String petKey,
  ) async {
    final json = await _api.post('/pets/$petKey/feed');
    return (
      city: _read(json),
      petsDetail: (json['pets_detail'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<Map<String, dynamic>> startHunt() async =>
      await _api.post('/pets/hunt/start');

  Future<
      ({
        City city,
        Map<String, dynamic> huntResult,
        Map<String, dynamic> petsDetail,
      })> finishHunt(int runId, List<Map<String, int>> shots) async {
    final json = await _api.post('/pets/hunt/finish', {
      'run_id': runId,
      'shots': shots,
    });
    return (
      city: _read(json),
      huntResult: (json['hunt_result'] as Map<String, dynamic>?) ?? const {},
      petsDetail: (json['pets_detail'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<({City city, Map<String, dynamic> petsDetail})> buyHuntShopItem(
    String itemKey,
  ) async {
    final json = await _api.post('/pets/shop/buy', {'item_key': itemKey});
    return (
      city: _read(json),
      petsDetail: (json['pets_detail'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<Map<String, dynamic>> fetchShop() async => await _api.get('/shop');

  Future<({City city, Map<String, dynamic> shop, Reward reward})> verifyPurchase({
    required String productId,
    required String purchaseToken,
  }) async {
    final json = await _api.post('/shop/verify', {
      'product_id': productId,
      'purchase_token': purchaseToken,
    });
    return (
      city: _read(json),
      shop: (json['shop'] as Map<String, dynamic>?) ?? const {},
      reward: Reward.fromJson(json['purchase']),
    );
  }

  Future<({City city, Map<String, dynamic> shop, Reward reward})> claimDailyVip() async {
    final json = await _api.post('/vip/daily');
    return (
      city: _read(json),
      shop: (json['shop'] as Map<String, dynamic>?) ?? const {},
      reward: Reward.fromJson(json['vip_claim']),
    );
  }

  Future<({City city, Map<String, dynamic> shop})> equipCosmetic({
    String? frame,
    String? castleSkin,
  }) async {
    final json = await _api.post('/vip/cosmetics/equip', {
      'frame': frame,
      'castle_skin': castleSkin,
    });
    return (
      city: _read(json),
      shop: (json['shop'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<PlayerSettings> fetchSettings() async =>
      PlayerSettings.fromJson(await _api.get('/settings'));

  Future<PlayerSettings> setNotification(String type, bool enabled) async =>
      PlayerSettings.fromJson(await _api.put('/settings/notifications', {
        'notifications': {type: enabled},
      }));

  Future<PlayerSettings> blockPlayer(int cityId) async =>
      PlayerSettings.fromJson(
          await _api.post('/settings/blocks', {'city_id': cityId}));

  Future<PlayerSettings> unblockPlayer(int cityId) async =>
      PlayerSettings.fromJson(await _api.delete('/settings/blocks/$cityId'));

  Future<void> deleteAccount(String password) async {
    await _api.delete('/account', {'password': password});
  }

  Future<({City city, Reward reward})> claimTutorialStep(String stepKey) async {
    final json = await _api.post('/tutorial/claim', {'step_key': stepKey});
    final claim = (json['tutorial_claim'] as Map?) ?? const {};
    return (
      city: _read(json),
      reward: Reward.fromJson(claim['reward']) +
          Reward.fromJson(claim['completion_bonus']),
    );
  }

  Future<City> skipTutorial() async =>
      _read(await _api.post('/tutorial/skip'));

  Future<City> resumeTutorial() async =>
      _read(await _api.post('/tutorial/resume'));

  Future<({City city, Reward reward})> claimStarterQuest(
      String questKey) async {
    final json =
        await _api.post('/tutorial/starter/claim', {'quest_key': questKey});
    final claim = (json['starter_claim'] as Map?) ?? const {};
    return (
      city: _read(json),
      reward: Reward.fromJson(claim['reward']),
    );
  }

  Future<Map<String, dynamic>> fetchPowerBreakdown() async =>
      await _api.get('/city/power');

  Future<Map<String, dynamic>> fetchBonusBreakdown() async =>
      await _api.get('/city/bonuses');

  /// The whole level ladder of one building type (night 1, stage 1).
  Future<Map<String, dynamic>> fetchBuildingLevels(String type) async =>
      await _api.get('/buildings/$type/levels');

  /// What every Palace level opens (night 1, stage 2).
  Future<Map<String, dynamic>> fetchPalaceMilestones() async =>
      await _api.get('/city/palace-milestones');

  /// The player's own battle record (night 1, stage 3).
  Future<Map<String, dynamic>> fetchCityRecord() async =>
      await _api.get('/city/record');

  /// [battleReportId] finds the player's own mail of that battle, however old it is.
  // Night 3 / stage 4: who attacked me in the last three days.

  // Night 3 / stage 5: what to do now, and one-tap speedups and cancels.

  Future<({City city, Reward reward})> redeemGiftCode(String code) async {
    final res = await _api.post('/gift-codes/redeem', {'code': code});
    final city = _read(Map<String, dynamic>.from((res['city'] as Map?) ?? const {}));
    return (city: city, reward: Reward.fromJson(res['granted']));
  }

  Future<List<NextStep>> fetchNextSteps() async {
    final res = await _api.get('/city/next-steps');
    return ((res['suggestions'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => NextStep.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<RevengeTarget>> fetchRevenge() async {
    final res = await _api.get('/city/revenge');
    return ((res['attackers'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => RevengeTarget.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  // Night 3 / stage 3: friends and private messages.

  Future<List<SocialPlayer>> searchPlayers(String query) async {
    final res = await _api.get('/social/search?q=${Uri.encodeQueryComponent(query)}');
    return ((res['players'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => SocialPlayer.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<FriendsData> fetchFriends() async =>
      FriendsData.fromJson(await _api.get('/social/friends'));

  Future<FriendsData> requestFriend(int cityId) async =>
      FriendsData.fromJson(await _api.post('/social/friends/$cityId'));

  Future<FriendsData> acceptFriend(int cityId) async =>
      FriendsData.fromJson(await _api.post('/social/friends/$cityId/accept'));

  Future<FriendsData> declineFriend(int cityId) async =>
      FriendsData.fromJson(await _api.post('/social/friends/$cityId/decline'));

  Future<FriendsData> removeFriend(int cityId) async =>
      FriendsData.fromJson(await _api.delete('/social/friends/$cityId'));

  Future<List<Conversation>> fetchConversations() async {
    final res = await _api.get('/social/messages');
    return ((res['conversations'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Conversation.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<ChatThread> fetchThread(int cityId, {int? before}) async =>
      ChatThread.fromJson(await _api.get(
        '/social/messages/$cityId${before == null ? '' : '?before=$before'}',
      ));

  Future<ChatMessage> sendMessage(int cityId, String body, String clientId) async {
    final res = await _api.post('/social/messages/$cityId', {
      'body': body,
      'client_message_id': clientId,
    });
    return ChatMessage.fromJson(Map<String, dynamic>.from(res['message'] as Map));
  }

  Future<void> markThreadRead(int cityId) async {
    await _api.post('/social/messages/$cityId/read');
  }

  Future<String> fetchMessagePolicy() async =>
      (await _api.get('/social/settings'))['message_policy'] as String;

  Future<String> saveMessagePolicy(String policy) async =>
      (await _api.put('/social/settings', {'message_policy': policy}))['message_policy']
          as String;

  /// One card per mail section (night 3, stage 2).
  Future<List<MailSection>> fetchMailSections() async {
    final res = await _api.get('/mail/sections');
    return ((res['sections'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => MailSection.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Star or unstar a mail. The list is capped on the server.
  Future<MailItem> starMail(int mailId, {required bool starred}) async {
    final res = starred
        ? await _api.post('/mail/$mailId/star')
        : await _api.delete('/mail/$mailId/star');
    return MailItem.fromJson(Map<String, dynamic>.from(res['mail'] as Map));
  }

  /// The report behind a shared alliance message (night 3, stage 2).
  Future<MailItem> fetchSharedBattleReport(int messageId) async {
    final res = await _api.get('/alliance/chat/$messageId/battle-report');
    return MailItem.fromJson(
      Map<String, dynamic>.from(res['report'] as Map),
    );
  }

  /// Share a battle report with the alliance chat.
  Future<Map<String, dynamic>> shareMail(int mailId) async {
    final res = await _api.post('/mail/$mailId/share');
    return Map<String, dynamic>.from(res['message'] as Map);
  }

  Future<MailboxData> fetchMail({String? category, int? battleReportId}) async {
    final query = [
      if (category != null && category.isNotEmpty)
        'category=${Uri.encodeQueryComponent(category)}',
      if (battleReportId != null) 'battle_report_id=$battleReportId',
    ].join('&');
    return MailboxData.fromJson(
        await _api.get(query.isEmpty ? '/mail' : '/mail?$query'));
  }

  Future<({City city, MailUnreadCounts unread})> markMailRead(
      int mailId) async {
    final json = await _api.post('/mail/$mailId/read');
    return (city: _read(json), unread: MailUnreadCounts.fromJson(json['unread']));
  }

  Future<({City city, MailUnreadCounts unread})> markAllMailRead(
      {String? category}) async {
    final json = await _api.post('/mail/read-all', {
      if (category != null) 'category': category,
    });
    return (city: _read(json), unread: MailUnreadCounts.fromJson(json['unread']));
  }

  Future<({City city, Reward reward, MailUnreadCounts unread})> claimMail(
      int mailId) async {
    final json = await _api.post('/mail/$mailId/claim');
    return (
      city: _read(json),
      reward: Reward.fromJson(json['reward']),
      unread: MailUnreadCounts.fromJson(json['unread']),
    );
  }

  Future<({City city, Reward reward, int claimedCount, MailUnreadCounts unread})>
      claimAllMail({String? category}) async {
    final json = await _api.post('/mail/claim-all', {
      if (category != null) 'category': category,
    });
    return (
      city: _read(json),
      reward: Reward.fromJson(json['reward']),
      claimedCount: (json['claimed_count'] as num?)?.toInt() ?? 0,
      unread: MailUnreadCounts.fromJson(json['unread']),
    );
  }

  Future<({City city, MailUnreadCounts unread})> deleteMail(int mailId) async {
    final json = await _api.delete('/mail/$mailId');
    return (city: _read(json), unread: MailUnreadCounts.fromJson(json['unread']));
  }

  static Reward _achievementReward(Object? claim) => claim is! Map
      ? Reward.empty
      : Reward.fromJson(claim['reward']) +
          Reward.fromJson({'title_unlocked': claim['title_unlocked']});

  City _read(Map<String, dynamic> json) {
    final city = City.fromJson(json);
    _clock.sync(city.serverTime);
    return city;
  }
}
