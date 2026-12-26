import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_view.dart';
import 'package:fajr_andalus/features/reinforcement/bloc/reinforcement_cubit.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_models.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_repository.dart';
import 'package:fajr_andalus/features/reinforcement/view/alliance_profile_dialog.dart';
import 'package:fajr_andalus/features/reinforcement/view/reinforcement_screen.dart';
import 'package:fajr_andalus/features/reinforcement/view/send_reinforcement_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class MockReinforcementRepository extends Mock
    implements ReinforcementRepository {}

void main() {
  const ar = AppStrings(Locale('ar'));

  ReinforcementOverview sampleOverview() => ReinforcementOverview(
        embassyLevel: 2,
        capacity: 400,
        incomingCount: 50,
        garrisonedCount: 120,
        usedCapacity: 170,
        garrisoned: [
          ReinforcementMarch(
            id: 11,
            direction: 'garrisoned',
            status: 'garrisoned',
            fromCityId: 2,
            fromCityName: 'إشبيلية',
            targetCityId: 1,
            fromX: 10,
            fromY: 10,
            toX: 1,
            toY: 1,
            troopsCount: 120,
            woundedCount: 5,
            troops: const [
              ReinforcementTroopStack(
                type: 'infantry',
                tier: 1,
                count: 120,
                wounded: 5,
              ),
            ],
            departsAt: DateTime.utc(2026, 12, 23, 9, 50),
            arrivesAt: DateTime.utc(2026, 12, 23, 9, 55),
          ),
        ],
        incoming: [
          ReinforcementMarch(
            id: 12,
            direction: 'incoming',
            status: 'marching',
            fromCityId: 3,
            fromCityName: 'غرناطة',
            targetCityId: 1,
            fromX: 15,
            fromY: 15,
            toX: 1,
            toY: 1,
            troopsCount: 50,
            woundedCount: 0,
            troops: const [
              ReinforcementTroopStack(type: 'archer', tier: 1, count: 50),
            ],
            departsAt: DateTime.utc(2026, 12, 23, 9, 58),
            arrivesAt: DateTime.utc(2026, 12, 23, 10, 5),
          ),
        ],
        outgoing: [
          ReinforcementMarch(
            id: 13,
            direction: 'outgoing',
            status: 'garrisoned',
            fromCityId: 1,
            targetCityId: 4,
            targetCityName: 'طليطلة',
            fromX: 1,
            fromY: 1,
            toX: 20,
            toY: 20,
            troopsCount: 80,
            woundedCount: 0,
            troops: const [
              ReinforcementTroopStack(type: 'cavalry', tier: 1, count: 80),
            ],
            departsAt: DateTime.utc(2026, 12, 23, 9, 40),
            arrivesAt: DateTime.utc(2026, 12, 23, 9, 45),
          ),
        ],
      );

  test('MarchInfo garrisoned does not trigger due-timer loop', () {
    final march = MarchInfo.fromJson({
      'id': 77,
      'purpose': 'reinforce',
      'status': 'garrisoned',
      'target_city_id': 9,
      'from_x': 1,
      'from_y': 1,
      'to_x': 5,
      'to_y': 5,
      'troops_count': 100,
      'departs_at': '2026-12-23T09:00:00+00:00',
      'arrives_at': '2026-12-23T09:05:00+00:00',
      'returns_at': null,
      'can_recall': false,
      'can_withdraw': true,
    });

    expect(march.isGarrisoned, isTrue);
    expect(march.canWithdraw, isTrue);
    expect(march.isDueAt(DateTime.utc(2026, 12, 23, 10)), isFalse);
    expect(march.leftAt(DateTime.utc(2026, 12, 23, 10)), Duration.zero);
  });

  testWidgets('ReinforcementScreen shows error with retry and then lists garrisoned/incoming/outgoing', (tester) async {
    phone(tester);
    final cityCubit = mockCity(testCity());
    when(() => cityCubit.load()).thenAnswer((_) async {});

    final repo = MockReinforcementRepository();
    var attempts = 0;
    when(() => repo.fetchOverview()).thenAnswer((_) async {
      attempts++;
      if (attempts == 1) {
        throw const ApiException(message: 'network');
      }
      return sampleOverview();
    });
    when(() => repo.sendBack(11)).thenAnswer((_) async => sampleOverview());

    final cubit = ReinforcementCubit(repo)..load();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      arabicApp(
        BlocProvider.value(
          value: cubit,
          child: const ReinforcementScreen(),
        ),
        cubit: cityCubit,
      ),
    );
    await tester.pumpAndSettle();

    // Error state shows retry button.
    expect(find.byKey(const ValueKey('reinforce_retry_btn')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reinforce_retry_btn')));
    await tester.pumpAndSettle();

    // Title uses «تعزيز حليف» and Embassy capacity is shown.
    expect(find.text(ar.reinforceTitle), findsOneWidget);
    expect(find.text('إشبيلية'), findsOneWidget);
    expect(find.text(AppStrings.ltr('170 / 400')), findsOneWidget);

    // Switch to Incoming tab.
    await tester.tap(find.text(ar.reinforceTabIncoming));
    await tester.pumpAndSettle();
    expect(find.text('غرناطة'), findsOneWidget);

    // Switch to Outgoing tab.
    await tester.tap(find.text(ar.reinforceTabOutgoing));
    await tester.pumpAndSettle();
    expect(find.text('طليطلة'), findsOneWidget);
  });

  testWidgets('SendReinforcementSheet excludes siege troops and shows retry on error', (tester) async {
    phone(tester);
    final city = testCity({
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 120, 'wounded': 0},
        {'type': 'siege', 'tier': 1, 'count': 40, 'wounded': 0},
      ],
    });
    final cityCubit = mockCity(city);
    when(() => cityCubit.load()).thenAnswer((_) async {});

    final repo = MockReinforcementRepository();
    var calls = 0;
    when(() => repo.fetchTargetCapacity(5)).thenAnswer((_) async {
      calls++;
      if (calls == 1) {
        throw const ApiException(
            statusCode: 500, code: 'server_error', message: 'boom');
      }
      return const ReinforcementTargetInfo(
        cityId: 5,
        cityName: 'بلنسية',
        x: 12,
        y: 12,
        embassyLevel: 2,
        capacity: 400,
        used: 100,
        remaining: 300,
      );
    });

    final sendCubit = SendReinforcementCubit(repo)..loadTarget(5);
    addTearDown(sendCubit.close);

    await tester.pumpWidget(
      arabicApp(
        Scaffold(
          body: BlocProvider.value(
            value: sendCubit,
            child: const SendReinforcementSheet(
              targetCityId: 5,
              targetCityName: 'بلنسية',
            ),
          ),
        ),
        cubit: cityCubit,
      ),
    );
    await tester.pumpAndSettle();

    // Error state shows retry button.
    expect(
        find.byKey(const ValueKey('send_reinforce_retry_btn')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('send_reinforce_retry_btn')));
    await tester.pumpAndSettle();

    // Shows Embassy capacity and infantry, NEVER siege!
    expect(find.text(AppStrings.ltr('100 / 400')), findsOneWidget);
    expect(find.textContaining(ar.troop('infantry')), findsOneWidget);
    expect(find.textContaining(ar.troop('siege')), findsNothing);
    expect(find.text(ar.reinforceTroopsOnlyNote), findsOneWidget);
  });

  testWidgets('RankingsScreen alliance tap opens AllianceProfileDialog with retry and join', (tester) async {
    phone(tester);
    final cityCubit = mockCity(testCity());
    when(() => cityCubit.load()).thenAnswer((_) async {});

    when(() => cityCubit.fetchRankings(type: 'cities')).thenAnswer(
      (_) async => const RankingBoard(
        type: 'cities',
        limit: 100,
        entries: [
          RankingEntry(rank: 1, id: 10, name: 'قرطبة الكبرى', power: 15000),
        ],
      ),
    );
    when(() => cityCubit.fetchRankings(type: 'alliances')).thenAnswer(
      (_) async => const RankingBoard(
        type: 'alliances',
        limit: 100,
        entries: [
          RankingEntry(
            rank: 1,
            id: 5,
            name: 'صقور الأندلس',
            tag: 'FAL',
            power: 45000,
            membersCount: 2,
          ),
        ],
      ),
    );

    final repo = MockReinforcementRepository();
    var calls = 0;
    when(() => repo.fetchPublicAlliance(5)).thenAnswer((_) async {
      calls++;
      if (calls == 1) {
        throw const ApiException(message: 'network');
      }
      return const AlliancePublicProfile(
        id: 5,
        name: 'صقور الأندلس',
        tag: 'FAL',
        emblem: 'falcon',
        joinMode: 'open',
        description: 'حلف الفرسان',
        power: 45000,
        membersCount: 2,
        maxMembers: 50,
        leaderCityId: 10,
        leaderName: 'طارق',
        isMine: false,
        viewerInAlliance: false,
        requested: false,
        canJoin: true,
        members: [
          AlliancePublicMember(
            cityId: 10,
            cityName: 'طارق',
            power: 30000,
            palaceLevel: 12,
            rank: 5,
          ),
          AlliancePublicMember(
            cityId: 11,
            cityName: 'موسى',
            power: 15000,
            palaceLevel: 9,
            rank: 4,
          ),
        ],
      );
    });
    when(() => repo.joinAlliance(5)).thenAnswer((_) async => 'joined');

    await tester.pumpWidget(
      arabicApp(
        RankingsScreen(reinforcementRepository: repo),
        cubit: cityCubit,
      ),
    );
    await tester.pumpAndSettle();

    // Switch to Alliances tab and tap the alliance row.
    await tester.tap(find.text(ar.rankingsAlliances));
    await tester.pumpAndSettle();
    await tester.tap(find.text('[FAL] صقور الأندلس'));
    await tester.pumpAndSettle();

    // Error state shows retry button inside AllianceProfileDialog.
    expect(find.byType(AllianceProfileDialog), findsOneWidget);
    expect(find.byKey(const ValueKey('alliance_profile_retry_btn')),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('alliance_profile_retry_btn')));
    await tester.pumpAndSettle();

    // Displays alliance details, members, and Join button.
    expect(find.text('حلف الفرسان'), findsOneWidget);
    expect(find.text('طارق'), findsOneWidget);
    expect(find.text('موسى'), findsOneWidget);
    expect(find.byKey(const ValueKey('alliance_profile_join_btn')),
        findsOneWidget);
  });

  testWidgets('WorldMapScreen hides Attack button on ally city and shows Reinforce Ally', (tester) async {
    phone(tester);
    final city = testCity({'x': 200, 'y': 200});
    final cubit = mockCity(city);
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => {
              'map_size': 500,
              'radius': 6,
              'region': 'plains',
              'tiles': [
                {
                  'id': 50,
                  'x': 200,
                  'y': 200,
                  'type': 'city',
                  'level': 6,
                  'remaining': null,
                  'data': <String, dynamic>{},
                  'city': {
                    'id': 9,
                    'name': 'مدينة الحليف',
                    'palace_level': 6,
                    'power': 5000,
                    'is_mine': false,
                    'is_ally': true,
                    'alliance_tag': 'FAL',
                    'shielded': false,
                  },
                },
              ],
            });

    await tester.pumpWidget(arabicApp(const WorldMapScreen(), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Tap the center of WorldMapView where tile (200, 200) sits.
    await tester.tap(find.byType(WorldMapView));
    await tester.pump();

    expect(find.bySemanticsLabel(ar.reinforceTitle), findsOneWidget);
    expect(find.bySemanticsLabel(ar.get('map_attack')), findsNothing);
  });
}
