import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/request_id.dart';
import '../../../core/clock/server_clock.dart';
import '../data/alliance_chat_message.dart';
import '../data/city.dart';
import '../data/affordability.dart';
import '../data/city_destination.dart';
import '../data/city_repository.dart';
import '../data/next_step.dart';
import '../data/mail.dart';
import '../data/social.dart';
import '../data/player_profile.dart';
import '../data/player_settings.dart';
import '../data/reward.dart';

class CityState extends Equatable {
  const CityState(
      {this.city,
      this.loading = false,
      this.busy = false,
      this.error,
      this.actionError,
      this.now,
      this.syncs = 0});

  final City? city;

  /// Loading the city itself.
  final bool loading;

  /// A build / upgrade / speed-up request is on its way.
  final bool busy;

  /// The city could not be loaded.
  final ApiException? error;

  /// A player action was refused (shown as a message, the city stays on screen).
  final ApiException? actionError;

  /// How many times the city was read again after an answer that never came.
  final int syncs;

  /// Server-corrected "now", ticking every second so counters and timers move.
  final DateTime? now;

  /// Live amount of one resource right now.
  double amountOf(ResourceStock stock) {
    final city = this.city;
    if (city == null || now == null) return stock.amount;
    // The army never eats the Warehouse's protected wheat (server, night 2 stage 6).
    final floor = stock.type == 'wheat'
        ? (city.warehouse?.protectedPerResource ?? 0).toDouble()
        : 0.0;
    return stock.amountAfter(
      now!.difference(city.serverTime.toUtc()),
      floor: floor,
    );
  }

  double amountOfType(String type) {
    final city = this.city;
    if (city == null) return 0;
    for (final stock in city.resources) {
      if (stock.type == type) return amountOf(stock);
    }
    return 0;
  }

  /// True when every resource of [cost] is in stock right now.
  bool canAfford(Map<String, int> cost) =>
      cost.entries.every((e) => e.value <= 0 || amountOfType(e.key) >= e.value);

  /// What is missing to pay [cost], and when the income covers it.
  List<Shortage> shortages(Map<String, int> cost) =>
      shortagesFor(cost, city?.resources ?? const [], amountOf);

  CityState copyWith({
    City? city,
    bool? loading,
    bool? busy,
    ApiException? error,
    ApiException? actionError,
    DateTime? now,
    int? syncs,
    bool clearErrors = false,
  }) =>
      CityState(
        city: city ?? this.city,
        loading: loading ?? this.loading,
        busy: busy ?? this.busy,
        error: clearErrors ? null : (error ?? this.error),
        actionError: clearErrors ? null : (actionError ?? this.actionError),
        now: now ?? this.now,
        syncs: syncs ?? this.syncs,
      );

  @override
  List<Object?> get props =>
      [city, loading, busy, error, actionError, now, syncs];
}

class CityCubit extends Cubit<CityState> {
  CityCubit({required CityRepository repository, required ServerClock clock})
      : _repository = repository,
        _clock = clock,
        super(const CityState());

  final CityRepository _repository;
  final ServerClock _clock;
  Timer? _ticker;
  final _rewards = StreamController<Reward>.broadcast();
  final _destinations = StreamController<CityDestination>.broadcast();

  /// Everything the player just received, whichever screen the claim came from.
  Stream<Reward> get rewards => _rewards.stream;

  /// Places the player asked to be taken to with a "Go" button.
  Stream<CityDestination> get destinations => _destinations.stream;

  void goTo(CityDestination destination) => _destinations.add(destination);

  /// Periodic idle refresh cadence for `GET /api/v1/city` so incoming attacks,
  /// alliance badges, and external changes appear without polling extra endpoints.
  static const periodicRefreshInterval = Duration(seconds: 30);

  bool _refreshingForTimer = false;
  DateTime? _lastTimerRefresh;
  DateTime? _lastCityFetch;

  Future<void> load() async {
    emit(state.copyWith(loading: true, clearErrors: true));
    try {
      _show(await _repository.fetch());
    } on ApiException catch (e) {
      emit(state.copyWith(loading: false, error: e));
    }
  }

  Future<void> upgrade(BuildingInfo building) =>
      _act(() => _repository.upgrade(building.id));

  Future<void> demolish(BuildingInfo building) =>
      _act(() => _repository.demolish(building.id));

  Future<void> build(String type, {int? plot}) =>
      _act(() => _repository.build(type, plot: plot));


  /// Night 3 / stage 5.
  Future<Map<String, dynamic>> smartSpeedupPreview(int actionId) =>
      _repository.smartSpeedupPreview(actionId);

  Future<void> smartSpeedup(int actionId) =>
      _act(() => _repository.smartSpeedup(actionId));

  Future<Map<String, dynamic>> cancelAction(int actionId) =>
      _cancel(() => _repository.cancelAction(actionId));

  Future<Map<String, dynamic>> cancelResearch(int actionId) =>
      _cancel(() => _repository.cancelResearch(actionId));

  Future<Map<String, dynamic>> cancelUpgrade(int actionId) =>
      _cancel(() => _repository.cancelUpgrade(actionId));

  Future<Map<String, dynamic>> _cancel(
    Future<Map<String, dynamic>> Function() request,
  ) async {
    if (_mustWait()) return const {};
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await request();
      _showFrom(res);
      return res;
    } on ApiException catch (e) {
      _fail(e);
      return const {};
    }
  }

  void _showFrom(Map<String, dynamic> res) {
    final city = res['city'];
    if (city is Map) _show(City.fromJson(Map<String, dynamic>.from(city)));
  }

  Future<void> speedup(
    BuildAction action, {
    required bool withGold,
    bool beginnerFree = false,
  }) =>
      _act(() => _repository.speedup(action.id,
          beginnerFree ? 'beginner_free' : (withGold ? 'gold' : 'free')));

  Future<void> speedupTroop(
    TroopAction action, {
    required bool withGold,
    bool beginnerFree = false,
  }) =>
      _act(() => _repository.speedup(action.id,
          beginnerFree ? 'beginner_free' : (withGold ? 'gold' : 'free')));

  Future<void> speedupResearch(
    ResearchAction action, {
    required bool withGold,
    bool beginnerFree = false,
  }) =>
      _act(() => _repository.speedup(action.id,
          beginnerFree ? 'beginner_free' : (withGold ? 'gold' : 'free')));

  Future<void> startResearch(String techKey) =>
      _act(() => _repository.startResearch(techKey));

  Future<HeroPullResult?> pullHero({
    required String banner,
    required bool free,
  }) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final result = await _repository.pullHero(banner: banner, free: free);
      _show(result.city);
      return result.pull;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<void> recruitHero(String heroKey) =>
      _act(() => _repository.recruitHero(heroKey));

  Future<void> levelUpHero(String heroKey) =>
      _act(() => _repository.levelUpHero(heroKey));

  Future<void> starUpHero(String heroKey) =>
      _act(() => _repository.starUpHero(heroKey));

  Future<void> useHeroBooks(String heroKey, Map<String, int> items) =>
      _act(() => _repository.useHeroBooks(heroKey, items));

  Future<Map<String, dynamic>> previewHeroBooks(
    String heroKey,
    Map<String, int> items,
  ) =>
      _repository.previewHeroBooks(heroKey, items);

  Future<void> convertUniversalShards({
    required String heroKey,
    required int count,
  }) =>
      _act(() => _repository.convertUniversalShards(
            heroKey: heroKey,
            count: count,
          ));

  Future<void> speedupForge(
    ForgeAction action, {
    required bool withGold,
    bool beginnerFree = false,
  }) =>
      _act(() => _repository.speedup(action.id,
          beginnerFree ? 'beginner_free' : (withGold ? 'gold' : 'free')));

  Future<void> claimDailyChest() =>
      _claim(() => _repository.claimEmirChest('daily'));

  Future<void> claimStarterChest() =>
      _claim(() => _repository.claimEmirChest('starter'));

  Future<void> equipItem(int itemId, {String? slot}) =>
      _act(() => _repository.equipItem(itemId, slot: slot));

  Future<void> unequipItem(int itemId) =>
      _act(() => _repository.unequipItem(itemId));

  Future<void> craftItem({
    required String setKey,
    required String slotType,
    required String quality,
    int? baseItemId,
  }) =>
      _act(() => _repository.craftItem(
            setKey: setKey,
            slotType: slotType,
            quality: quality,
            baseItemId: baseItemId,
          ));

  Future<void> dismantleItem(int itemId) =>
      _act(() => _repository.dismantleItem(itemId));

  Future<void> mergeMaterial({
    required String materialKey,
    required String quality,
    int times = 1,
  }) =>
      _act(() => _repository.mergeMaterial(
            materialKey: materialKey,
            quality: quality,
            times: times,
          ));

  Future<void> splitMaterial({
    required String materialKey,
    required String quality,
    int times = 1,
  }) =>
      _act(() => _repository.splitMaterial(
            materialKey: materialKey,
            quality: quality,
            times: times,
          ));

  Future<void> mergeGem({
    required String gemKey,
    required int grade,
    int times = 1,
  }) =>
      _act(() => _repository.mergeGem(
            gemKey: gemKey,
            grade: grade,
            times: times,
          ));

  Future<void> socketGem({
    required int itemId,
    required int socket,
    required String gemKey,
    required int grade,
  }) =>
      _act(() => _repository.socketGem(
            itemId: itemId,
            socket: socket,
            gemKey: gemKey,
            grade: grade,
          ));

  Future<void> unsocketGem({required int itemId, required int socket}) =>
      _act(() => _repository.unsocketGem(itemId: itemId, socket: socket));

  Future<void> saveLoadout({required int slotIndex, required String name}) =>
      _act(() => _repository.saveLoadout(slotIndex: slotIndex, name: name));

  Future<void> applyLoadout(int slotIndex) =>
      _act(() => _repository.applyLoadout(slotIndex));

  Future<void> unlockLoadout() => _act(_repository.unlockLoadout);

  Future<void> upgradeEmirSkill(String nodeKey) =>
      _act(() => _repository.upgradeEmirSkill(nodeKey));

  Future<void> activateEmirSkill(String skillKey) =>
      _act(() => _repository.activateEmirSkill(skillKey));

  Future<void> resetEmirSkills() => _act(_repository.resetEmirSkills);

  Future<Map<String, dynamic>?> simulateBattle({
    required List<Map<String, dynamic>> troops,
    required String formation,
    required String presetKey,
    int? heroId,
  }) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final sim = await _repository.simulateBattle(
        troops: troops,
        formation: formation,
        presetKey: presetKey,
        heroId: heroId,
      );
      emit(state.copyWith(busy: false));
      return sim;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> practiceBattle({
    required List<Map<String, dynamic>> troops,
    required String formation,
    required String presetKey,
    int? heroId,
  }) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.practiceBattle(
        troops: troops,
        formation: formation,
        presetKey: presetKey,
        heroId: heroId,
      );
      _show(res.city);
      return res.report;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchBattleReports() =>
      _repository.fetchBattleReports();

  Future<Map<String, dynamic>> fetchMapChunk({int? x, int? y}) =>
      _repository.fetchMapChunk(x: x, y: y);

  Future<bool> dispatchMarch({
    required int toX,
    required int toY,
    required String purpose,
    required List<Map<String, dynamic>> troops,
    String formation = 'balanced',
    int? heroId,
  }) async {
    if (_mustWait()) return false;
    if (lostMarchWentOut(toX: toX, toY: toY, purpose: purpose)) {
      emit(state.copyWith(clearErrors: true));
      return true;
    }
    // An army whose answer was lost keeps its number: if it did leave, the server
    // answers with that same army instead of sending a second one.
    final request = _marchRequest.forTarget('$purpose:$toX:$toY');
    _lostMarch = null;
    final known = {...?state.city?.marches.map((m) => m.id)};
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      _show(await _repository.dispatchMarch(
        toX: toX,
        toY: toY,
        purpose: purpose,
        troops: troops,
        formation: formation,
        heroId: heroId,
        requestId: request,
      ));
      _marchRequest.clear();
      return true;
    } on ApiException catch (e) {
      if (!e.isNetwork) _marchRequest.clear();
      if (e.isNetwork) {
        _lostMarch = (x: toX, y: toY, purpose: purpose, known: known);
      }
      _fail(e);
      return false;
    }
  }

  final RetryRequestId _marchRequest = RetryRequestId();

  /// The last army whose answer never came: the city it left tells whether it went out.
  ({int x, int y, String purpose, Set<int> known})? _lostMarch;

  /// Whether the army of an unanswered send did leave. Says so once.
  bool lostMarchWentOut({
    required int toX,
    required int toY,
    required String purpose,
  }) {
    final lost = _lostMarch;
    if (lost == null ||
        lost.x != toX ||
        lost.y != toY ||
        lost.purpose != purpose) {
      return false;
    }
    final out = state.city?.marches.any((m) =>
            !lost.known.contains(m.id) &&
            m.toX == toX &&
            m.toY == toY &&
            m.purpose == purpose) ??
        false;
    if (out) {
      _lostMarch = null;
      _marchRequest.clear();
    }
    return out;
  }

  /// Read-only preview of travel seconds, load, and slots before dispatching.
  /// Never sets [state.busy] or blocks dispatch on error.
  Future<MarchPreview?> previewMarch({
    required int toX,
    required int toY,
    required String purpose,
    required List<Map<String, dynamic>> troops,
    String formation = 'balanced',
    int? heroId,
  }) async {
    try {
      return await _repository.previewMarch(
        toX: toX,
        toY: toY,
        purpose: purpose,
        troops: troops,
        formation: formation,
        heroId: heroId,
      );
    } on ApiException {
      return null;
    }
  }

  /// Recall an in-flight march. Returns null on success, or the server error
  /// code (e.g. `already_arrived`) on failure. Refreshes the city on
  /// `already_arrived` so the march strip stays accurate.
  Future<String?> recallMarch(int marchId) async {
    if (_mustWait()) return 'busy';
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      _show(await _repository.recallMarch(marchId));
      return null;
    } on ApiException catch (e) {
      _fail(e);
      if (e.code == 'already_arrived') {
        await load();
      }
      return e.code;
    }
  }

  Future<List<ArmyPreset>> fetchArmyPresets() async {
    try {
      return await _repository.fetchArmyPresets();
    } on ApiException {
      return const [];
    }
  }

  Future<List<ArmyPreset>?> saveArmyPreset({
    required int slot,
    required List<Map<String, dynamic>> troops,
    String? name,
  }) async {
    try {
      return await _repository.saveArmyPreset(
        slot: slot,
        troops: troops,
        name: name,
      );
    } on ApiException catch (e) {
      emit(state.copyWith(actionError: e));
      return null;
    }
  }

  Future<List<MapSearchResult>> searchMap({
    required String type,
    required int level,
    String? resource,
  }) async {
    try {
      return await _repository.searchMap(
        type: type,
        level: level,
        resource: resource,
      );
    } on ApiException {
      return const [];
    }
  }

  Future<List<MapFavoriteItem>> fetchFavorites() =>
      _repository.fetchFavorites();

  Future<({List<MapFavoriteItem>? items, String? errorCode})> addFavorite({
    required int x,
    required int y,
    String? label,
  }) async {
    try {
      final items = await _repository.addFavorite(x: x, y: y, label: label);
      return (items: items, errorCode: null);
    } on ApiException catch (e) {
      return (items: null, errorCode: e.code);
    }
  }

  Future<List<MapFavoriteItem>?> deleteFavorite(int id) async {
    try {
      return await _repository.deleteFavorite(id);
    } on ApiException {
      return null;
    }
  }

  Future<List<BagItem>> fetchInventory() => _repository.fetchInventory();

  Future<List<RevengeTarget>> fetchRevenge() => _repository.fetchRevenge();

  Future<List<NextStep>> fetchNextSteps() => _repository.fetchNextSteps();

  Future<Map<String, dynamic>> fetchAllianceDonations() =>
      _repository.fetchAllianceDonations();

  Future<Map<String, dynamic>> fetchEventWeek() =>
      _repository.fetchEventWeek();

  Future<Map<String, dynamic>> updateAllianceSettings(
    int allianceId, {
    String? description,
    String? joinMode,
    int? minPalaceLevel,
    int? minPower,
  }) =>
      _repository.updateAllianceSettings(
        allianceId,
        description: description,
        joinMode: joinMode,
        minPalaceLevel: minPalaceLevel,
        minPower: minPower,
      );

  /// Night 3 / stage 6: a gift code pays once; the reward is shown by the caller.
  Future<Reward?> redeemGiftCode(String code) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final result = await _repository.redeemGiftCode(code);
      _show(result.city);
      return result.reward;
    } on ApiException catch (e) {
      _fail(e);
      rethrow;
    }
  }

  Future<List<SocialPlayer>> searchPlayers(String query) =>
      _repository.searchPlayers(query);

  Future<FriendsData> fetchFriends() => _repository.fetchFriends();

  Future<FriendsData> requestFriend(int cityId) =>
      _repository.requestFriend(cityId);

  Future<FriendsData> acceptFriend(int cityId) =>
      _repository.acceptFriend(cityId);

  Future<FriendsData> declineFriend(int cityId) =>
      _repository.declineFriend(cityId);

  Future<FriendsData> removeFriend(int cityId) =>
      _repository.removeFriend(cityId);

  Future<List<Conversation>> fetchConversations() =>
      _repository.fetchConversations();

  Future<ChatThread> fetchThread(int cityId, {int? before}) =>
      _repository.fetchThread(cityId, before: before);

  Future<ChatMessage> sendMessage(int cityId, String body, String clientId) =>
      _repository.sendMessage(cityId, body, clientId);

  Future<void> markThreadRead(int cityId) => _repository.markThreadRead(cityId);

  Future<String> fetchMessagePolicy() => _repository.fetchMessagePolicy();

  Future<String> saveMessagePolicy(String policy) =>
      _repository.saveMessagePolicy(policy);

  Future<List<MailSection>> fetchMailSections() =>
      _repository.fetchMailSections();

  Future<MailItem> starMail(int mailId, {required bool starred}) =>
      _repository.starMail(mailId, starred: starred);

  Future<Map<String, dynamic>> shareMail(int mailId) =>
      _repository.shareMail(mailId);

  Future<MailItem> fetchSharedBattleReport(int messageId) =>
      _repository.fetchSharedBattleReport(messageId);

  Future<
      ({
        List<BagItem>? items,
        Map<String, dynamic>? usedItem,
        String? errorCode,
      })> useItem({
    required String itemKey,
    Map<String, dynamic>? target,
  }) async {
    if (_mustWait()) {
      return (items: null, usedItem: null, errorCode: 'busy');
    }
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.useItem(itemKey: itemKey, target: target);
      _show(res.city);
      return (items: res.items, usedItem: res.usedItem, errorCode: null);
    } on ApiException catch (e) {
      _fail(e);
      return (items: null, usedItem: null, errorCode: e.code);
    }
  }

  /// Throws when the server cannot be reached; the screen says so and offers a retry.
  Future<RankingBoard?> fetchRankings({String type = 'cities'}) =>
      _repository.fetchRankings(type: type);

  Future<Map<String, dynamic>?> scoutTile(int tileId) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.scoutTile(tileId);
      _show(res.city);
      return res.scout;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<void> activateShield(String tier, {required bool fromBag}) =>
      _act(() => _repository.activateShield(tier, fromBag: fromBag));

  Future<Map<String, dynamic>> fetchAlliances({String? q}) =>
      _repository.fetchAlliances(q: q);

  Future<Map<String, dynamic>?> fetchMyAlliance() =>
      _repository.fetchMyAlliance();

  Future<Map<String, dynamic>?> createAlliance({
    required String name,
    required String tag,
    required String emblem,
    required String joinMode,
    String? description,
  }) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.createAlliance(
        name: name,
        tag: tag,
        emblem: emblem,
        joinMode: joinMode,
        description: description,
      );
      _show(res.city);
      return res.detail;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<({String status, Map<String, dynamic>? detail})?> joinAlliance(
    int allianceId,
  ) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.joinAlliance(allianceId);
      _show(res.city);
      return (status: res.status, detail: res.detail);
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<bool> leaveAlliance() async {
    if (_mustWait()) return false;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      _show(await _repository.leaveAlliance());
      return true;
    } on ApiException catch (e) {
      _fail(e);
      return false;
    }
  }

  Future<Map<String, dynamic>?> _allianceOp(
    Future<Map<String, dynamic>?> Function() op,
  ) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final detail = await op();
      emit(state.copyWith(busy: false));
      _refreshQuietly();
      return detail;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> respondAllianceRequest(
    int requestId, {
    required bool approve,
  }) =>
      _allianceOp(() =>
          _repository.respondAllianceRequest(requestId, approve: approve));

  Future<Map<String, dynamic>?> setAllianceMemberRank(int memberId, int rank) =>
      _allianceOp(() => _repository.setAllianceMemberRank(memberId, rank));

  Future<Map<String, dynamic>?> kickAllianceMember(int memberId) =>
      _allianceOp(() => _repository.kickAllianceMember(memberId));

  Future<Map<String, dynamic>?> transferAllianceLeadership(int memberId) =>
      _allianceOp(() => _repository.transferAllianceLeadership(memberId));

  Future<Map<String, dynamic>?> helpAllianceAction(int actionId) =>
      _allianceOp(() => _repository.helpAllianceAction(actionId));

  Future<Map<String, dynamic>?> helpAllAllianceActions() async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.helpAllAllianceActions();
      emit(state.copyWith(busy: false));
      _refreshQuietly();
      return res.alliance;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> donateAllianceTech({
    required String techKey,
    required String resource,
  }) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.donateAllianceTech(
        techKey: techKey,
        resource: resource,
      );
      _show(res.city);
      return res.detail;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> buyAllianceShopItem(String itemKey) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.buyAllianceShopItem(itemKey);
      _show(res.city);
      return res.detail;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<AllianceChatPage> fetchAllianceChat({
    int? beforeId,
    int? afterId,
    int? limit,
  }) =>
      _repository.fetchAllianceChat(
        beforeId: beforeId,
        afterId: afterId,
        limit: limit,
      );

  Future<LatestAllianceMessage> fetchLatestAllianceMessage() =>
      _repository.fetchLatestAllianceMessage();

  Future<PlayerProfile> fetchPlayerProfile(int cityId) =>
      _repository.fetchPlayerProfile(cityId);

  Future<void> reportPlayer({required int cityId, required String reason}) =>
      _repository.reportPlayer(cityId: cityId, reason: reason);

  Future<AllianceChatMessage> sendAllianceChat({
    required String body,
    required String clientMessageId,
  }) =>
      _repository.sendAllianceChat(
        body: body,
        clientMessageId: clientMessageId,
      );

  Future<void> reportAllianceMessage({
    required int messageId,
    String reason = 'harassment',
  }) =>
      _repository.reportAllianceMessage(
        messageId: messageId,
        reason: reason,
      );

  Future<Map<String, dynamic>> fetchEvents() => _repository.fetchEvents();

  Future<Map<String, dynamic>?> _eventOp(
    Future<({City city, Map<String, dynamic> events})> Function() op,
  ) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await op();
      _show(res.city);
      return res.events;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> _eventClaim(
    Future<({City city, Map<String, dynamic> events, Reward reward})> Function()
        op,
  ) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await op();
      _show(res.city);
      _announce(res.reward);
      return res.events;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> claimDailyQuestChest(int threshold) =>
      _eventClaim(() => _repository.claimDailyQuestChest(threshold));

  Future<Map<String, dynamic>?> claimSignIn() =>
      _eventClaim(_repository.claimSignIn);

  Future<Map<String, dynamic>?> claimAchievement(String key) =>
      _eventClaim(() => _repository.claimAchievement(key));

  Future<Map<String, dynamic>?> equipTitle(String? titleKey) =>
      _eventOp(() => _repository.equipTitle(titleKey));

  Future<Map<String, dynamic>?> claimRaceMilestone(int milestone) =>
      _eventClaim(() => _repository.claimRaceMilestone(milestone));

  Future<Map<String, dynamic>?> claimSeasonalEvent(String key) =>
      _eventClaim(() => _repository.claimSeasonalEvent(key));

  Future<Map<String, dynamic>> fetchPets() => _repository.fetchPets();

  Future<Map<String, dynamic>?> _petOp(
    Future<({City city, Map<String, dynamic> petsDetail})> Function() op,
  ) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await op();
      _show(res.city);
      return res.petsDetail;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> unlockPet(String petKey) =>
      _petOp(() => _repository.unlockPet(petKey));

  Future<Map<String, dynamic>?> activatePet(String petKey) =>
      _petOp(() => _repository.activatePet(petKey));

  Future<Map<String, dynamic>?> feedPet(String petKey) =>
      _petOp(() => _repository.feedPet(petKey));

  Future<Map<String, dynamic>?> buyHuntShopItem(String itemKey) =>
      _petOp(() => _repository.buyHuntShopItem(itemKey));

  Future<Map<String, dynamic>?> startHunt() async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final wave = await _repository.startHunt();
      emit(state.copyWith(busy: false));
      return wave;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<({Map<String, dynamic> huntResult, Map<String, dynamic> petsDetail})?>
      finishHunt(int runId, List<Map<String, int>> shots) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.finishHunt(runId, shots);
      _show(res.city);
      return (huntResult: res.huntResult, petsDetail: res.petsDetail);
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>> fetchShop() => _repository.fetchShop();

  Future<Map<String, dynamic>?> _shopOp(
    Future<({City city, Map<String, dynamic> shop})> Function() op,
  ) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await op();
      _show(res.city);
      return res.shop;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> _shopClaim(
    Future<({City city, Map<String, dynamic> shop, Reward reward})> Function()
        op,
  ) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await op();
      _show(res.city);
      _announce(res.reward);
      return res.shop;
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<Map<String, dynamic>?> verifyPurchase({
    required String productId,
    required String purchaseToken,
  }) =>
      _shopClaim(() => _repository.verifyPurchase(
            productId: productId,
            purchaseToken: purchaseToken,
          ));

  Future<Map<String, dynamic>?> claimDailyVip() =>
      _shopClaim(() => _repository.claimDailyVip());

  Future<Map<String, dynamic>?> equipCosmetic({
    String? frame,
    String? castleSkin,
  }) =>
      _shopOp(() => _repository.equipCosmetic(
            frame: frame,
            castleSkin: castleSkin,
          ));

  Future<bool> deleteAccount(String password) async {
    if (_mustWait()) return false;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      await _repository.deleteAccount(password);
      emit(state.copyWith(busy: false));
      return true;
    } on ApiException catch (e) {
      _fail(e);
      return false;
    }
  }

  Future<void> claimTutorialStep(String stepKey) =>
      _claim(() => _repository.claimTutorialStep(stepKey));

  Future<void> skipTutorial() => _act(() => _repository.skipTutorial());

  Future<void> resumeTutorial() => _act(() => _repository.resumeTutorial());

  Future<void> claimStarterQuest(String questKey) =>
      _claim(() => _repository.claimStarterQuest(questKey));

  Future<Map<String, dynamic>> fetchPowerBreakdown() =>
      _repository.fetchPowerBreakdown();

  Future<Map<String, dynamic>> fetchBonusBreakdown() =>
      _repository.fetchBonusBreakdown();

  Future<Map<String, dynamic>> fetchBuildingLevels(String type) =>
      _repository.fetchBuildingLevels(type);

  Future<Map<String, dynamic>> fetchPalaceMilestones() =>
      _repository.fetchPalaceMilestones();

  Future<Map<String, dynamic>> fetchCityRecord() =>
      _repository.fetchCityRecord();

  Future<MailboxData> fetchMail({String? category, int? battleReportId}) =>
      _repository.fetchMail(category: category, battleReportId: battleReportId);

  Future<MailUnreadCounts?> markMailRead(int mailId) async {
    try {
      final res = await _repository.markMailRead(mailId);
      _show(res.city);
      return res.unread;
    } on ApiException catch (e) {
      emit(state.copyWith(actionError: e));
      return null;
    }
  }

  Future<MailUnreadCounts?> markAllMailRead({String? category}) async {
    try {
      final res = await _repository.markAllMailRead(category: category);
      _show(res.city);
      return res.unread;
    } on ApiException catch (e) {
      emit(state.copyWith(actionError: e));
      return null;
    }
  }

  Future<({Reward reward, MailUnreadCounts unread})?> claimMail(
      int mailId) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.claimMail(mailId);
      _show(res.city);
      _announce(res.reward);
      return (reward: res.reward, unread: res.unread);
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<({Reward reward, int claimedCount, MailUnreadCounts unread})?>
      claimAllMail({String? category}) async {
    if (_mustWait()) return null;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      final res = await _repository.claimAllMail(category: category);
      _show(res.city);
      _announce(res.reward);
      return (
        reward: res.reward,
        claimedCount: res.claimedCount,
        unread: res.unread,
      );
    } on ApiException catch (e) {
      _fail(e);
      return null;
    }
  }

  Future<MailUnreadCounts?> deleteMail(int mailId) async {
    try {
      final res = await _repository.deleteMail(mailId);
      _show(res.city);
      return res.unread;
    } on ApiException catch (e) {
      emit(state.copyWith(actionError: e));
      return null;
    }
  }

  Future<void> trainTroops({
    required String type,
    required int tier,
    required int count,
  }) =>
      _act(() => _repository.trainTroops(type: type, tier: tier, count: count));

  Future<void> upgradeTroops({
    required String type,
    required int fromTier,
    required int toTier,
    required int count,
  }) =>
      _act(() => _repository.upgradeTroops(
            type: type,
            fromTier: fromTier,
            toTier: toTier,
            count: count,
          ));

  Future<void> healTroops({
    required String type,
    required int tier,
    required int count,
  }) =>
      _act(() => _repository.healTroops(type: type, tier: tier, count: count));

  Future<void> healAllTroops() => _act(_repository.healAllTroops);

  Future<PlayerSettings> fetchSettings() => _repository.fetchSettings();

  Future<PlayerSettings> setNotification(String type, bool enabled) =>
      _repository.setNotification(type, enabled);

  Future<PlayerSettings> blockPlayer(int cityId) async {
    final settings = await _repository.blockPlayer(cityId);
    // Hidden requests also leave the alliance badge.
    _refreshQuietly();
    return settings;
  }

  Future<PlayerSettings> unblockPlayer(int cityId) =>
      _repository.unblockPlayer(cityId);

  void clearActionError() => emit(state.copyWith(clearErrors: true));

  /// A request left and no answer came back, so the server may have done it already.
  /// Until a fresh city arrives nothing else is sent, or the player could send the same
  /// army twice.
  bool _outOfSync = false;
  bool _syncing = false;
  DateTime? _lastSync;

  bool _mustWait() {
    if (state.busy) return true;
    if (!_outOfSync) return false;
    emit(state.copyWith(clearErrors: true)); // the same message, said again
    emit(state.copyWith(actionError: const ApiException(message: 'network')));
    unawaited(_sync());
    return true;
  }

  void _fail(ApiException e) {
    if (isClosed) return;
    emit(state.copyWith(busy: false, actionError: e));
    if (!e.isNetwork || state.city == null) return;
    _outOfSync = true;
    unawaited(_sync());
  }

  /// Asks for the true state once; the ticker repeats it until the connection is back.
  Future<void> _sync() async {
    if (_syncing) return;
    _syncing = true;
    _lastSync = _clock.now();
    try {
      final city = await _repository.fetch();
      _outOfSync = false;
      _lastCityFetch = _clock.now();
      // The message stays: the player still has to read what happened.
      if (!isClosed) {
        emit(state.copyWith(
            city: city, now: _clock.now(), syncs: state.syncs + 1));
      }
    } on ApiException {
      // Still no connection.
    } finally {
      _syncing = false;
    }
  }

  /// Back from the background: hours may have passed, and somebody may have attacked.
  Future<void> refreshOnReturn() async {
    if (state.city == null || state.busy) return;
    await _sync();
  }

  Future<void> _act(Future<City> Function() request) async {
    if (_mustWait()) return;
    emit(state.copyWith(busy: true, clearErrors: true));
    try {
      _show(await request());
    } on ApiException catch (e) {
      _fail(e);
    }
  }

  Future<void> _claim(
    Future<({City city, Reward reward})> Function() request,
  ) async {
    Reward? reward;
    await _act(() async {
      final result = await request();
      reward = result.reward;
      return result.city;
    });
    if (reward != null) _announce(reward!);
  }

  void _announce(Reward reward) {
    if (reward.isNotEmpty && !_rewards.isClosed) _rewards.add(reward);
  }

  /// Fresh city in the background, for answers that do not carry one.
  void _refreshQuietly() {
    _repository.fetch().then((city) {
      if (!isClosed && !state.busy) _show(city);
    }).catchError((Object _) {});
  }

  void _show(City city) {
    if (isClosed) return;
    _lastCityFetch = _clock.now();
    emit(CityState(city: city, now: _clock.now(), syncs: state.syncs));
    _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final city = state.city;
      if (isClosed || city == null) return;

      final now = _clock.now();
      emit(state.copyWith(now: now));

      final lastSync = _lastSync;
      if (_outOfSync &&
          (lastSync == null ||
              now.difference(lastSync) >= const Duration(seconds: 3))) {
        unawaited(_sync());
        return;
      }

      // Refresh immediately when a timer/incoming attack ends, or every 30s while idle.
      final due = city.hasDueTimer(now);
      final stale = _lastCityFetch != null &&
          now.difference(_lastCityFetch!) >= periodicRefreshInterval;
      final last = _lastTimerRefresh;
      final waited =
          last == null || now.difference(last) >= const Duration(seconds: 3);
      if ((due || stale) && waited && !_refreshingForTimer && !state.busy) {
        _refreshingForTimer = true;
        _lastTimerRefresh = now;
        if (stale) _lastCityFetch = now;
        _repository
            .fetch()
            .then(_show)
            .catchError((Object _) {})
            .whenComplete(() {
          _refreshingForTimer = false;
        });
      }
    });
  }

  @override
  Future<void> close() {
    _ticker?.cancel();
    _rewards.close();
    _destinations.close();
    return super.close();
  }
}
