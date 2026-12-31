import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/rally/data/rally_models.dart';
import 'package:fajr_andalus/features/rally/data/rally_repository.dart';
import 'package:fajr_andalus/features/rally/view/incoming_attack_banner.dart';
import 'package:fajr_andalus/features/rally/view/war_screen.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockRallyRepo extends Mock implements RallyRepository {}

class _MockReinfRepo extends Mock implements ReinforcementRepository {}

Future<void> _loadCairo() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

void main() {
  setUpAll(_loadCairo);

  IncomingAttackInfo makeAttack({
    required int targetCityId,
    required DateTime arrivesAt,
    int marchId = 50,
    String attackerName = 'غازي',
  }) =>
      IncomingAttackInfo(
        kind: 'solo',
        marchId: marchId,
        attackerName: attackerName,
        targetCityId: targetCityId,
        targetCityName: 'غرناطة',
        targetX: 120,
        targetY: 120,
        arrivesAt: arrivesAt,
        canReinforce: false,
      );

  Widget wrap({
    required Widget child,
    required CityCubit cubit,
    required RallyRepository rallyRepo,
    required ReinforcementRepository reinfRepo,
    required ServerClock clock,
    Locale locale = const Locale('ar'),
    double textScale = 1.0,
  }) =>
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ServerClock>.value(value: clock),
          RepositoryProvider<RallyRepository>.value(value: rallyRepo),
          RepositoryProvider<ReinforcementRepository>.value(value: reinfRepo),
        ],
        child: BlocProvider<CityCubit>.value(
          value: cubit,
          child: MaterialApp(
            locale: locale,
            theme: AppTheme.dark(),
            supportedLocales: AppStrings.supportedLocales,
            localizationsDelegates: const [
              AppStrings.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (_, c) => MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 640),
                textScaler: TextScaler.linear(textScale),
              ),
              child: c!,
            ),
            home: child,
          ),
        ),
      );

  testWidgets(
      'shows red banner on CityHud with countdown and opens WarScreen Defense tab on tap',
      (tester) async {
    phone(tester);
    final clock = ServerClock()..sync(testNow);
    final city = testCity({
      'id': 7,
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
    });
    final cubit = mockCity(city);
    final rallyRepo = _MockRallyRepo();
    final reinfRepo = _MockReinfRepo();

    final myAttack = makeAttack(
      targetCityId: 7,
      arrivesAt: testNow.add(const Duration(minutes: 2, seconds: 15)),
    );
    final allyAttack = makeAttack(
      marchId: 51,
      targetCityId: 99,
      arrivesAt: testNow.add(const Duration(seconds: 30)),
    );
    when(rallyRepo.getWarOverview).thenAnswer(
      (_) async => WarOverview(
        rallies: const [],
        incomingAttacks: [allyAttack, myAttack],
        history: const [],
      ),
    );

    await tester.pumpWidget(wrap(
      cubit: cubit,
      rallyRepo: rallyRepo,
      reinfRepo: reinfRepo,
      clock: clock,
      child: Scaffold(
        body: CityHud(
          state: CityState(city: city, now: testNow),
          sideMenuOpen: false,
          onToggleSideMenu: () {},
          onAvatar: () {},
          onBuilderTap: (_) {},
          onArmyTap: (_) {},
          onResearchTap: () {},
          onHeroesTap: () {},
          onBagTap: () {},
          onForgeTap: () {},
          onMapTap: () {},
          onAllianceTap: () {},
          onEventsTap: (_) {},
          onShopTap: () {},
          onTutorialClaim: (_) {},
          onTutorialSkip: () {},
          onSettingsTap: () {},
          onGo: (_) {},
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();

    final banner = find.byKey(const ValueKey('incoming_attack_banner'));
    expect(banner, findsOneWidget);
    // Uses MY city's attack (~02:15), not the ally's (~00:30).
    expect(find.textContaining('02:1'), findsOneWidget);
    expect(find.textContaining('00:3'), findsNothing);

    // Tapping opens WarScreen directly on Defense tab (showing attacker name).
    await tester.tap(banner);
    await tester.pumpAndSettle();
    expect(find.byType(WarScreen), findsOneWidget);
    expect(find.textContaining('غازي'), findsWidgets);
  });

  testWidgets('banner hides when attack targets another city or is expired',
      (tester) async {
    phone(tester);
    final clock = ServerClock()..sync(testNow);
    final city = testCity({
      'id': 7,
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
    });
    final cubit = mockCity(city);
    final rallyRepo = _MockRallyRepo();
    final reinfRepo = _MockReinfRepo();

    when(rallyRepo.getWarOverview).thenAnswer(
      (_) async => WarOverview(
        rallies: const [],
        incomingAttacks: [
          makeAttack(
            targetCityId: 99,
            arrivesAt: testNow.add(const Duration(minutes: 1)),
          ),
          makeAttack(
            marchId: 52,
            targetCityId: 7,
            arrivesAt: testNow.subtract(const Duration(seconds: 1)),
          ),
        ],
        history: const [],
      ),
    );

    await tester.pumpWidget(wrap(
      cubit: cubit,
      rallyRepo: rallyRepo,
      reinfRepo: reinfRepo,
      clock: clock,
      child: const Scaffold(
        body: IncomingAttackBanner(
          cityId: 7,
          inAlliance: true,
          enablePolling: false,
        ),
      ),
    ));
    await tester.pump();
    expect(find.byKey(const ValueKey('incoming_attack_banner')), findsNothing);
  });

  testWidgets(
      'WorldMapScreen shows incoming attack banner cleanly at 360x640 1.3x AR & EN',
      (tester) async {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      phone(tester);
      final clock = ServerClock()..sync(testNow);
      final city = testCity({
        'id': 7,
        'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
      });
      final cubit = mockCity(city);
      final rallyRepo = _MockRallyRepo();
      final reinfRepo = _MockReinfRepo();
      when(rallyRepo.getWarOverview).thenAnswer(
        (_) async => WarOverview(
          rallies: const [],
          incomingAttacks: [
            makeAttack(
              targetCityId: 7,
              arrivesAt: testNow.add(const Duration(minutes: 3, seconds: 5)),
            ),
            makeAttack(
              marchId: 55,
              targetCityId: 7,
              arrivesAt: testNow.add(const Duration(minutes: 5)),
            ),
          ],
          history: const [],
        ),
      );

      await tester.pumpWidget(wrap(
        cubit: cubit,
        rallyRepo: rallyRepo,
        reinfRepo: reinfRepo,
        clock: clock,
        locale: locale,
        textScale: 1.3,
        child: const WorldMapScreen(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.byKey(const ValueKey('incoming_attack_banner')),
        findsOneWidget,
        reason: 'Map must show red incoming attack banner in ${locale.languageCode}',
      );
      expect(find.textContaining('03:0'), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'No overflow at 360x640 1.3x in ${locale.languageCode}',
      );
    }
  });
}
