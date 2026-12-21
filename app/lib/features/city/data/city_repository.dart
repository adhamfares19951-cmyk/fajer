import '../../../core/api/api_client.dart';
import '../../../core/clock/server_clock.dart';
import 'city.dart';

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

  /// [plot] is null for buildings inside the wall.
  Future<City> build(String type, {int? plot}) async => _read(await _api
      .post('/city/buildings', {'type': type, if (plot != null) 'plot': plot}));

  /// [mode] is `free` or `gold`.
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

  Future<City> starUpHero(String heroKey) async =>
      _read(await _api.post('/city/heroes/$heroKey/star-up'));

  Future<City> convertUniversalShards({
    required String heroKey,
    required int count,
  }) async =>
      _read(await _api.post('/city/heroes/$heroKey/convert-shards', {
        'count': count,
      }));

  Future<City> claimDailyChest() async =>
      _read(await _api.post('/city/emir/chest/daily'));

  Future<City> claimStarterChest() async =>
      _read(await _api.post('/city/emir/chest/starter'));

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

  Future<City> resetEmirSkills({bool useGold = false}) async => _read(
        await _api.post('/city/emir/skills/reset', {'use_gold': useGold}),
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
  }) async =>
      _read(await _api.post('/map/march', {
        'to_x': toX,
        'to_y': toY,
        'purpose': purpose,
        'troops': troops,
        'formation': formation,
        if (heroId != null) 'hero_id': heroId,
      }));

  Future<({City city, Map<String, dynamic> scout})> scoutTile(
      int tileId) async {
    final json = await _api.post('/map/scout', {'tile_id': tileId});
    final city = _read(json);
    final scout = (json['scout'] as Map<String, dynamic>?) ?? const {};
    return (city: city, scout: scout);
  }

  Future<City> activateShield(String tier) async =>
      _read(await _api.post('/city/shield', {'tier': tier}));

  City _read(Map<String, dynamic> json) {
    final city = City.fromJson(json);
    _clock.sync(city.serverTime);
    return city;
  }
}
