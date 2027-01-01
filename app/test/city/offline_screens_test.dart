import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city_repository.dart';
import 'package:fajr_andalus/features/city/view/battle_screen.dart';
import 'package:fajr_andalus/features/city/view/bonus_breakdown_screen.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/map_tools.dart';
import 'package:fajr_andalus/features/city/view/pets_hunt_screen.dart';
import 'package:fajr_andalus/features/city/view/power_breakdown_screen.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:fajr_andalus/features/city/view/shop_vip_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockCityRepository extends Mock implements CityRepository {}

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

const _offline = ApiException(message: 'network');

void main() {
  late _MockCityCubit cubit;
  late int asked;
  late Object failure;

  setUp(() {
    asked = 0;
    failure = _offline;
    cubit = _MockCityCubit();
    when(() => cubit.state).thenReturn(CityState(
      city: testCity(),
      now: DateTime.utc(2026, 12, 23, 12),
    ));
    Future<Never> fail(Invocation _) async {
      asked++;
      throw failure;
    }

    when(() => cubit.fetchMail(
          category: any(named: 'category'),
          battleReportId: any(named: 'battleReportId'),
        )).thenAnswer(fail);
    when(() => cubit.fetchInventory()).thenAnswer(fail);
    when(() => cubit.fetchPets()).thenAnswer(fail);
    when(() => cubit.fetchBonusBreakdown()).thenAnswer(fail);
    when(() => cubit.fetchPowerBreakdown()).thenAnswer(fail);
    when(() => cubit.fetchBattleReports()).thenAnswer(fail);
    when(() => cubit.fetchFavorites()).thenAnswer(fail);
    when(() => cubit.fetchRankings(type: any(named: 'type'))).thenAnswer(fail);
    when(() => cubit.fetchEvents()).thenAnswer(fail);
    when(() => cubit.fetchShop()).thenAnswer(fail);
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer(fail);
  });

  final screens = <String, Widget>{
    'mail': const MailScreen(),
    'bag': const InventoryScreen(),
    'pets': const PetsHuntScreen(),
    'bonuses': const BonusBreakdownScreen(),
    'power': const PowerBreakdownScreen(),
    'reports': const BattleScreen(reports: true),
    'favorites': Scaffold(
      body: SingleChildScrollView(
        child: MapFavoritesSheet(currentX: 1, currentY: 1, onJump: (_, __) {}),
      ),
    ),
    'rankings': const RankingsScreen(),
    'events': const EventsHubScreen(),
    'tasks': const TasksScreen(),
    'shop': const ShopVipScreen(),
    'map': const WorldMapScreen(),
  };

  for (final MapEntry(:key, :value) in screens.entries) {
    testWidgets('$key: no connection says so and offers a retry',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(arabicApp(BlocProvider<CityCubit>.value(
        value: cubit,
        child: MediaQuery(
          data: const MediaQueryData(
              size: Size(360, 640), textScaler: TextScaler.linear(1.3)),
          child: value,
        ),
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(Kit2LoadError), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);

      final before = asked;
      final retry = find.byKey(const ValueKey('load_retry_button'));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pump(const Duration(milliseconds: 400));
      expect(asked, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('rankings: the cubit does not swallow a lost connection', () async {
    final repository = _MockCityRepository();
    when(() => repository.fetchRankings(type: any(named: 'type')))
        .thenAnswer((_) async => throw _offline);
    final real = CityCubit(repository: repository, clock: ServerClock());
    addTearDown(real.close);
    await expectLater(real.fetchRankings(), throwsA(_offline));
  });

  // The map keeps its tiles and asks again by itself.
  for (final MapEntry(:key, :value)
      in screens.entries.where((e) => e.key != 'map')) {
    testWidgets('$key: an answer that cannot be read ends the spinner',
        (tester) async {
      failure = TypeError();
      phone(tester, const Size(360, 640));
      await tester.pumpWidget(arabicApp(
        BlocProvider<CityCubit>.value(value: cubit, child: value),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(Kit2LoadError), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
