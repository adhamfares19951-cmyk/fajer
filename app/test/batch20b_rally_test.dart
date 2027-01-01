import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/api/api_client.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/rally/bloc/war_cubit.dart';
import 'package:fajr_andalus/features/rally/data/rally_models.dart';
import 'package:fajr_andalus/features/rally/data/rally_repository.dart';
import 'package:fajr_andalus/features/rally/view/join_rally_sheet.dart';
import 'package:fajr_andalus/features/rally/view/open_rally_sheet.dart';
import 'package:fajr_andalus/features/rally/view/war_screen.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'support/city_harness.dart';

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String token) async {}
}

class _FakeRallyRepository extends RallyRepository {
  _FakeRallyRepository({
    WarOverview? overview,
    RallyJoinPreview? preview,
  })  : _overview = overview ??
            const WarOverview(rallies: [], incomingAttacks: [], history: []),
        _preview = preview,
        super(api: ApiClient(tokenStorage: _FakeTokenStorage()));

  final WarOverview _overview;
  final RallyJoinPreview? _preview;
  int getWarOverviewCalls = 0;
  int openRallyCalls = 0;
  int joinRallyCalls = 0;
  int withdrawCalls = 0;
  int cancelCalls = 0;
  int kickCalls = 0;

  @override
  Future<WarOverview> getWarOverview() async {
    getWarOverviewCalls++;
    return _overview;
  }

  @override
  Future<RallyInfo> openRally({
    required String targetType,
    required int toX,
    required int toY,
    required int durationMinutes,
    required List<Map<String, dynamic>> troops,
    String formation = 'balanced',
    int? heroId,
  }) async {
    openRallyCalls++;
    return _sampleRally(id: 99, targetType: targetType);
  }

  @override
  Future<RallyJoinPreview> previewJoin({
    required int rallyId,
    required List<Map<String, dynamic>> troops,
  }) async {
    return _preview ??
        RallyJoinPreview(
          rallyId: rallyId,
          travelSeconds: 60,
          arrivesAt: testNow.add(const Duration(seconds: 60)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: false,
          palaceGapBlocked: false,
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 0,
        );
  }

  @override
  Future<RallyInfo> joinRally({
    required int rallyId,
    required List<Map<String, dynamic>> troops,
  }) async {
    joinRallyCalls++;
    return _sampleRally(id: rallyId);
  }

  @override
  Future<RallyInfo> withdraw(int rallyId) async {
    withdrawCalls++;
    return _sampleRally(id: rallyId);
  }

  @override
  Future<RallyInfo> cancel(int rallyId) async {
    cancelCalls++;
    return _sampleRally(id: rallyId, status: 'cancelled');
  }

  @override
  Future<RallyInfo> kick(int rallyId, int participantId) async {
    kickCalls++;
    return _sampleRally(id: rallyId);
  }
}

class _FakeReinforcementRepository extends ReinforcementRepository {
  _FakeReinforcementRepository()
      : super(api: ApiClient(tokenStorage: _FakeTokenStorage()));
}

City _rallyCity({
  bool inAlliance = true,
  DateTime? shieldUntil,
  int energy = 100,
  int marchCap = 800,
  int maxMarches = 2,
  int activeMarches = 0,
  int palaceLevel = 10,
}) {
  return testCity({
    'palace_level': palaceLevel,
    if (shieldUntil != null) 'shield_until': shieldUntil.toIso8601String(),
    'emir': {
      'name': 'طارق',
      'level': 5,
      'xp': 0,
      'next_level_xp': 100,
      'energy': energy,
      'max_energy': 100,
      'gold': 500,
      'portrait': 'emir_1',
    },
    'alliance': inAlliance
        ? {
            'id': 10,
            'name': 'بنو أمية',
            'tag': 'UMA',
            'role': 'leader',
            'members_count': 4,
            'max_members': 30,
          }
        : null,
    'rules': {
      'builder_queues': 1,
      'free_finish_seconds': 180,
      'speedup_gold_per_minute': 1,
      'pve_energy_cost': 10,
      'rally_durations_minutes': [5, 10, 15],
      'rally_max_participants': 10,
      'rally_camp_energy_cost': 15,
      'pvp_max_palace_gap': 5,
    },
    'troops': [
      {'type': 'infantry', 'tier': 1, 'count': 1000, 'wounded': 0},
      {'type': 'siege', 'tier': 1, 'count': 50, 'wounded': 0},
    ],
    'army': {
      'upkeep_per_hour': 0,
      'batch_cap': 500,
      'hospital_cap': 500,
      'hospital_level': 1,
      'barracks_level': 2,
      'drill_ground_level': 1,
      'march_cap': marchCap,
      'defense_line_cap': 1200,
      'train_actions': [],
      'heal_actions': [],
      'types': [],
      'tiers': [],
    },
    'max_marches': maxMarches,
    'marches': [
      for (var i = 0; i < activeMarches; i++)
        {
          'id': 100 + i,
          'purpose': 'attack',
          'status': 'marching',
          'from_x': 1,
          'from_y': 1,
          'to_x': 5,
          'to_y': 5,
          'troops_count': 100,
          'departs_at': testNow.toIso8601String(),
          'arrives_at': testNow.add(const Duration(minutes: 2)).toIso8601String(),
        },
    ],
  });
}

RallyInfo _sampleRally({
  int id = 1,
  String targetType = 'city',
  String status = 'gathering',
  String? winner,
  String? cancelReason,
  bool hasReportMail = false,
  DateTime? launchesAt,
  DateTime? arrivesAt,
  int maxTroops = 2000,
  int currentTroops = 500,
  int participantsCount = 1,
  int maxParticipants = 10,
  bool isLeader = false,
  bool isParticipant = false,
  bool canJoin = true,
  bool canWithdraw = false,
  bool canCancel = false,
}) {
  return RallyInfo(
    id: id,
    allianceId: 10,
    leaderCityId: 2,
    leaderName: 'القائد',
    leaderX: 2,
    leaderY: 2,
    targetType: targetType,
    targetCityId: targetType == 'city' ? 50 : null,
    targetX: 10,
    targetY: 12,
    targetLabel: targetType == 'big_raider_camp' ? 'معسكر غزاة كبير' : 'طليطلة',
    targetLevel: targetType == 'big_raider_camp' ? 3 : null,
    formation: 'balanced',
    durationMinutes: 5,
    status: status,
    cancelReason: cancelReason,
    winner: winner,
    hasReportMail: hasReportMail,
    maxTroops: maxTroops,
    currentTroops: currentTroops,
    participantsCount: participantsCount,
    maxParticipants: maxParticipants,
    launchesAt: launchesAt ?? testNow.add(const Duration(minutes: 5)),
    arrivesAt: arrivesAt,
    isLeader: isLeader,
    isParticipant: isParticipant,
    canJoin: canJoin,
    canWithdraw: canWithdraw,
    canCancel: canCancel,
    participants: [
      RallyParticipantInfo(
        id: 10,
        cityId: 2,
        cityName: 'القائد',
        isLeader: true,
        status: 'at_leader',
        troopsCount: 500,
        arrivesAtLeader: testNow,
        canKick: false,
      ),
    ],
  );
}

void main() {
  group('Batch 20b: Error codes, models & assets', () {
    test('all 15 rally & defense error codes exist in both ar and en', () {
      const requiredCodes = [
        'too_far_for_rally',
        'target_palace_too_low',
        'march_cap_exceeded',
        'rally_full',
        'rally_capacity_exceeded',
        'rally_already_launched',
        'rally_not_gathering',
        'already_joined',
        'not_same_alliance',
        'not_rally_leader',
        'not_rally_participant',
        'leader_must_cancel',
        'invalid_rally_duration',
        'rally_only_target',
        'rally_march_cannot_recall',
      ];

      const arStrings = AppStrings(Locale('ar'));
      const enStrings = AppStrings(Locale('en'));
      final arUnknown = arStrings.error('__definitely_missing_code__');
      final enUnknown = enStrings.error('__definitely_missing_code__');

      for (final code in requiredCodes) {
        final arMsg = arStrings.error(code);
        final enMsg = enStrings.error(code);
        expect(arMsg, isNot(arUnknown), reason: 'Missing Arabic err_$code');
        expect(enMsg, isNot(enUnknown), reason: 'Missing English err_$code');
        expect(arMsg.trim(), isNotEmpty, reason: 'Empty Arabic err_$code');
        expect(enMsg.trim(), isNotEmpty, reason: 'Empty English err_$code');
      }
    });

    test('City.fromJson parses rally rules, marchCap, defenseLineCap, and rallyId', () {
      final city = _rallyCity(marchCap: 1400);
      expect(city.rules.rallyDurationsMinutes, [5, 10, 15]);
      expect(city.rules.rallyMaxParticipants, 10);
      expect(city.rules.rallyCampEnergyCost, 15);
      expect(city.rules.pvpMaxPalaceGap, 5);
      expect(city.army.drillGroundLevel, 1);
      expect(city.army.marchCap, 1400);
      expect(city.army.defenseLineCap, 1200);
    });

    test('Big Raider Camp reuses existing enemy_caliphs_guard map asset', () {
      expect(
        GameArt.mapEnemy('rebel_fortresses'),
        'assets/map/enemy_caliphs_guard.webp',
      );
    });
  });

  group('Batch 20b: OpenRallySheet shield warning', () {
    testWidgets('PvP city rally warns when shielded; camp rally skips warning',
        (tester) async {
      phone(tester);
      final city = _rallyCity(
        shieldUntil: testNow.add(const Duration(hours: 2)),
      );
      final cubit = mockCity(city);
      when(() => cubit.load()).thenAnswer((_) async {});
      final clock = ServerClock()..sync(testNow);
      final repo = _FakeRallyRepository();

      // 1) PvP city target -> must show shield warning dialog.
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: clock),
            RepositoryProvider<RallyRepository>.value(value: repo),
          ],
          child: arabicApp(
            const Scaffold(
              body: OpenRallySheet(
                targetType: 'city',
                toX: 10,
                toY: 12,
                targetTitle: 'طليطلة',
              ),
            ),
            cubit: cubit,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Increase troops via slider (tap near right/left end to select > 0)
      final slider = find.byType(Slider).first;
      await tester.drag(slider, const Offset(80, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_rally_submit_btn')));
      await tester.pumpAndSettle();

      expect(find.text(ar.rallyShieldWarningTitle), findsOneWidget);
      expect(repo.openRallyCalls, 0);

      // Cancel warning -> still 0 calls.
      await tester.tap(find.text(ar.cancel));
      await tester.pumpAndSettle();
      expect(repo.openRallyCalls, 0);

      // 2) Big Raider Camp target -> must NOT show shield warning dialog.
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: clock),
            RepositoryProvider<RallyRepository>.value(value: repo),
          ],
          child: arabicApp(
            Scaffold(
              body: OpenRallySheet(
                targetType: 'big_raider_camp',
                toX: 10,
                toY: 12,
                targetTitle: ar.bigRaiderCampName,
                targetLevel: 3,
              ),
            ),
            cubit: cubit,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final campSlider = find.byType(Slider).first;
      await tester.drag(campSlider, const Offset(80, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_rally_submit_btn')));
      await tester.pumpAndSettle();

      expect(find.text(ar.rallyShieldWarningTitle), findsNothing);
      expect(repo.openRallyCalls, 1);
    });
  });

  group('Batch 20b: JoinRallySheet preview & pre-disable reasons', () {
    Future<void> pumpJoinSheet(
      WidgetTester tester, {
      required City city,
      required RallyInfo rally,
      required RallyJoinPreview preview,
    }) async {
      phone(tester);
      final cubit = mockCity(city);
      when(() => cubit.load()).thenAnswer((_) async {});
      final clock = ServerClock()..sync(testNow);
      final repo = _FakeRallyRepository(preview: preview);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: clock),
            RepositoryProvider<RallyRepository>.value(value: repo),
          ],
          child: arabicApp(
            Scaffold(body: JoinRallySheet(rally: rally)),
            cubit: cubit,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('disables Join with reason when too_far', (tester) async {
      await pumpJoinSheet(
        tester,
        city: _rallyCity(),
        rally: _sampleRally(),
        preview: RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 600,
          arrivesAt: testNow.add(const Duration(minutes: 10)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: true,
          palaceGapBlocked: false,
          blockReason: 'too_far_for_rally',
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 0,
        ),
      );

      expect(find.byKey(const Key('join_rally_block_reason')), findsOneWidget);
      expect(find.text(ar.error('too_far_for_rally')), findsOneWidget);
    });

    testWidgets('disables Join with reason when palace_gap_blocked', (tester) async {
      await pumpJoinSheet(
        tester,
        city: _rallyCity(),
        rally: _sampleRally(),
        preview: RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 60,
          arrivesAt: testNow.add(const Duration(seconds: 60)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: false,
          palaceGapBlocked: true,
          blockReason: 'target_palace_too_low',
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 0,
        ),
      );

      expect(find.text(ar.error('target_palace_too_low')), findsOneWidget);
    });

    testWidgets('disables Join with reason when rally_full', (tester) async {
      await pumpJoinSheet(
        tester,
        city: _rallyCity(),
        rally: _sampleRally(participantsCount: 10, maxParticipants: 10),
        preview: RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 60,
          arrivesAt: testNow.add(const Duration(seconds: 60)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: false,
          palaceGapBlocked: false,
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 10,
          maxParticipants: 10,
          energyCost: 0,
        ),
      );

      expect(find.text(ar.error('rally_full')), findsOneWidget);
    });

    testWidgets('disables Join with reason when not_enough_energy on camp',
        (tester) async {
      await pumpJoinSheet(
        tester,
        city: _rallyCity(energy: 5),
        rally: _sampleRally(targetType: 'big_raider_camp'),
        preview: RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 60,
          arrivesAt: testNow.add(const Duration(seconds: 60)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: false,
          palaceGapBlocked: false,
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 15,
        ),
      );

      expect(find.text(ar.error('not_enough_energy')), findsOneWidget);
    });

    testWidgets('disables Join with reason when march_slots_full',
        (tester) async {
      await pumpJoinSheet(
        tester,
        city: _rallyCity(maxMarches: 1, activeMarches: 1),
        rally: _sampleRally(),
        preview: RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 60,
          arrivesAt: testNow.add(const Duration(seconds: 60)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: false,
          palaceGapBlocked: false,
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 0,
        ),
      );

      expect(find.text(ar.error('march_slots_full')), findsOneWidget);
    });

    testWidgets('disables Join with reason when march_cap_exceeded',
        (tester) async {
      await pumpJoinSheet(
        tester,
        city: _rallyCity(marchCap: 800),
        rally: _sampleRally(maxTroops: 2000, currentTroops: 500),
        preview: RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 60,
          arrivesAt: testNow.add(const Duration(seconds: 60)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: false,
          palaceGapBlocked: false,
          marchCap: 200,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 0,
        ),
      );
      expect(find.text(ar.error('march_cap_exceeded')), findsOneWidget);
    });

    testWidgets('disables Join with reason when rally_capacity_exceeded',
        (tester) async {
      await pumpJoinSheet(
        tester,
        city: _rallyCity(marchCap: 800),
        rally: _sampleRally(maxTroops: 2000, currentTroops: 500),
        preview: RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 60,
          arrivesAt: testNow.add(const Duration(seconds: 60)),
          launchesAt: testNow.add(const Duration(minutes: 5)),
          tooFar: false,
          palaceGapBlocked: false,
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 1900,
          rallyRemainingCapacity: 100,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 0,
        ),
      );
      expect(find.text(ar.error('rally_capacity_exceeded')), findsOneWidget);
    });
  });

  group('Batch 20b: WarScreen (no alliance, 3 tabs, single refresh, history report)',
      () {
    testWidgets('shows no-alliance message and Join Alliance button',
        (tester) async {
      phone(tester, const Size(320, 568));
      final city = _rallyCity(inAlliance: false);
      final cubit = mockCity(city);
      final clock = ServerClock()..sync(testNow);
      final repo = _FakeRallyRepository();
      final warCubit = WarCubit(repo);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: clock),
            RepositoryProvider<RallyRepository>.value(value: repo),
            RepositoryProvider<ReinforcementRepository>.value(
              value: _FakeReinforcementRepository(),
            ),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<CityCubit>.value(value: cubit),
              BlocProvider<WarCubit>.value(value: warCubit),
            ],
            child: arabicApp(const WarScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(ar.warNoAllianceMessage), findsOneWidget);
      expect(find.byKey(const Key('war_join_alliance_btn')), findsOneWidget);
      expect(repo.getWarOverviewCalls, 0);
      await warCubit.close();
    });

    testWidgets(
        'renders 3 tabs on 320x568 RTL, refreshes ONCE on expiry, and gates View Report by hasReportMail',
        (tester) async {
      phone(tester, const Size(320, 568));
      final city = _rallyCity(inAlliance: true);
      final cubit = mockCity(city);
      final clock = ServerClock()..sync(testNow);
      final overview = WarOverview(
        rallies: [
          _sampleRally(
            id: 11,
            launchesAt: testNow.add(const Duration(seconds: 2)),
            canJoin: true,
          ),
        ],
        incomingAttacks: [
          IncomingAttackInfo(
            kind: 'solo',
            marchId: 77,
            attackerName: 'الغزاة',
            targetCityId: 2,
            targetCityName: 'إشبيلية',
            targetX: 4,
            targetY: 5,
            arrivesAt: testNow.add(const Duration(minutes: 3)),
            canReinforce: true,
          ),
        ],
        history: [
          _sampleRally(
            id: 21,
            status: 'resolved',
            winner: 'attacker',
            hasReportMail: true,
            canJoin: false,
          ),
          _sampleRally(
            id: 22,
            status: 'cancelled',
            cancelReason: 'leader_cancelled',
            hasReportMail: false,
            canJoin: false,
          ),
        ],
      );
      final repo = _FakeRallyRepository(overview: overview);
      final warCubit = WarCubit(repo)..load();

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: clock),
            RepositoryProvider<RallyRepository>.value(value: repo),
            RepositoryProvider<ReinforcementRepository>.value(
              value: _FakeReinforcementRepository(),
            ),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<CityCubit>.value(value: cubit),
              BlocProvider<WarCubit>.value(value: warCubit),
            ],
            child: arabicApp(const WarScreen()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(repo.getWarOverviewCalls, 1);

      // Advance clock past launch time and tick timer several seconds -> only ONE extra refresh.
      clock.sync(testNow.add(const Duration(seconds: 5)));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(repo.getWarOverviewCalls, 2);

      // Defense tab shows incoming attack & Reinforce button.
      await tester.tap(find.text(ar.warTabDefense));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.textContaining('إشبيلية'), findsOneWidget);
      expect(find.text(ar.reinforceSendButton), findsOneWidget);

      // At 0:00 the attack is over: its card goes even though the server's list still has it.
      clock.sync(testNow.add(const Duration(minutes: 3, seconds: 1)));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.textContaining('إشبيلية'), findsNothing);
      expect(find.text(ar.warEmptyDefense), findsOneWidget);

      // History tab: winner + translated cancel_reason + View Report ONLY for id=21.
      await tester.tap(find.text(ar.warTabHistory));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(ar.rallyWinnerLabel('attacker')), findsOneWidget);
      expect(
        find.text(ar.rallyCancelReasonLabel('leader_cancelled')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('war_history_report_btn_21')), findsOneWidget);
      expect(find.byKey(const ValueKey('war_history_report_btn_22')), findsNothing);

      expect(tester.takeException(), isNull);
      await warCubit.close();
    });
  });

  group('Batch 20b: Structured chat rally notice & fallback', () {
    test('rally_open notice formats localized text without raw big_raider_camp',
        () {
      final msg = AllianceChatMessage.fromJson({
        'id': 501,
        'sender_user_id': 1,
        'sender_name': 'طارق',
        'sender_role': 'leader',
        'body': 'fallback raw text',
        'type': 'rally_open',
        'meta': {
          'rally_id': 88,
          'target_type': 'big_raider_camp',
          'target_level': 4,
          'target_x': 12,
          'target_y': 19,
          'duration_minutes': 10,
        },
        'created_at': testNow.toIso8601String(),
      });

      expect(msg.isRallyNotice, isTrue);
      final arText = ar.rallyChatNoticeText(msg.meta!);
      final enText = const AppStrings(Locale('en')).rallyChatNoticeText(msg.meta!);

      expect(arText, contains('معسكر غزاة كبير'));
      expect(arText, isNot(contains('big_raider_camp')));
      expect(enText, contains('Big Raider Camp'));
      expect(enText, isNot(contains('big_raider_camp')));
    });

    test('unknown or legacy chat message type falls back to plain body', () {
      final legacy = AllianceChatMessage.fromJson({
        'id': 502,
        'sender_user_id': 1,
        'sender_name': 'طارق',
        'sender_role': 'member',
        'body': 'السلام عليكم',
        'created_at': testNow.toIso8601String(),
      });
      final futureType = AllianceChatMessage.fromJson({
        'id': 503,
        'sender_user_id': 1,
        'sender_name': 'طارق',
        'sender_role': 'member',
        'body': 'رسالة نوع مستقبلي',
        'type': 'future_notice_v99',
        'created_at': testNow.toIso8601String(),
      });

      expect(legacy.isRallyNotice, isFalse);
      expect(legacy.body, 'السلام عليكم');
      expect(futureType.isRallyNotice, isFalse);
      expect(futureType.body, 'رسالة نوع مستقبلي');
    });
  });

  group('Batch 20b: Mail battle report defense_line & rally_participant', () {
    testWidgets('shows defense_line and rally_participant details in battle mail',
        (tester) async {
      phone(tester);
      final city = _rallyCity();
      final cubit = mockCity(city);
      final mail = MailItem.fromJson({
        'id': 301,
        'category': 'battle',
        'subject_key': 'mail_battle_defeat',
        'is_read': true,
        'has_attachments': false,
        'claimed_at': null,
        'created_at': testNow.toIso8601String(),
        'expires_at': testNow.add(const Duration(days: 14)).toIso8601String(),
        'data': {
          'outcome': 'defeat',
          'role': 'defender',
          'mode': 'pvp',
          'attacker_name': 'الغزاة',
          'defender_name': 'قرطبة',
          'attacker': {'initial': 1500, 'remaining': 900, 'lost': 600},
          'defender': {'initial': 1200, 'remaining': 400, 'lost': 800},
          'defense_line': {
            'fighting_total': 1200,
            'reserve_total': 600,
          },
          'rally_participant': {
            'initial': 500,
            'lost': 120,
            'wounded': 80,
          },
        },
      });
      when(() => cubit.fetchMail()).thenAnswer(
        (_) async => MailboxData(
          mails: [mail],
          unread: const MailUnreadCounts(total: 0, battle: 0, scout: 0, system: 0),
          unclaimedCount: 0,
        ),
      );
      when(() => cubit.markMailRead(any())).thenAnswer((_) async => null);

      await tester.pumpWidget(
        arabicApp(const MailScreen(), cubit: cubit),
      );
      await tester.pumpAndSettle();

      // Tap the battle mail card to open BattleReportScreen
      await tester.tap(find.byType(PictureCard).first);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('mail_defense_line_fighting')),
        200,
      );
      expect(find.byKey(const ValueKey('mail_defense_line_fighting')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('mail_defense_line_reserve')),
          findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining(ar.rallyParticipantReportTitle),
        200,
      );
      expect(find.textContaining(ar.rallyParticipantReportTitle), findsOneWidget);
    });
  });
}
