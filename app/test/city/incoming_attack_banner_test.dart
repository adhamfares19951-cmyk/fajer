import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_badges.dart';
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

Map<String, dynamic> _soloAttackJson({
  required int targetCityId,
  required DateTime arrivesAt,
  int marchId = 50,
  String attackerName = 'غازي',
  String targetCityName = 'غرناطة',
}) =>
    {
      'kind': 'solo',
      'march_id': marchId,
      'attacker_city_id': 90,
      'attacker_name': attackerName,
      'target_city_id': targetCityId,
      'target_city_name': targetCityName,
      'target_x': 120,
      'target_y': 120,
      'arrives_at': arrivesAt.toIso8601String(),
      'can_reinforce': false,
    };

Map<String, dynamic> _rallyAttackJson({
  required int targetCityId,
  required DateTime launchesAt,
  DateTime? arrivesAt,
  int rallyId = 70,
  String status = 'gathering',
  String attackerName = 'قائد العدو',
  String attackerTag = 'ENM',
  String targetCityName = 'غرناطة',
}) =>
    {
      'kind': 'rally',
      'rally_id': rallyId,
      'status': status,
      'attacker_name': attackerName,
      'attacker_alliance_tag': attackerTag,
      'target_city_id': targetCityId,
      'target_city_name': targetCityName,
      'target_x': 120,
      'target_y': 120,
      'launches_at': launchesAt.toIso8601String(),
      'arrives_at': arrivesAt?.toIso8601String(),
      'can_reinforce': false,
    };

CityHud _buildHud(City city, DateTime now) => CityHud(
      state: CityState(city: city, now: now),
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
    );

void main() {
  setUpAll(_loadCairo);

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
      'allied player: banner reads from city without polling war/overview and opens Defense tab on tap',
      (tester) async {
    phone(tester);
    final clock = ServerClock()..sync(testNow);
    final arrivesAt = testNow.add(const Duration(minutes: 2, seconds: 15));
    final city = testCity({
      'id': 7,
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
      'incoming_attacks': [
        _soloAttackJson(targetCityId: 7, arrivesAt: arrivesAt),
      ],
    });
    final cubit = mockCity(city);
    final rallyRepo = _MockRallyRepo();
    final reinfRepo = _MockReinfRepo();

    when(rallyRepo.getWarOverview).thenAnswer(
      (_) async => WarOverview(
        rallies: const [],
        incomingAttacks: [
          IncomingAttackInfo.fromJson(
            _soloAttackJson(targetCityId: 7, arrivesAt: arrivesAt),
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
      child: Scaffold(body: _buildHud(city, testNow)),
    ));
    await tester.pump();

    final banner = find.byKey(const ValueKey('incoming_attack_banner'));
    expect(banner, findsOneWidget);
    expect(find.textContaining('02:15'), findsOneWidget);
    // Banner did NOT poll war/overview on its own.
    verifyNever(rallyRepo.getWarOverview);

    // Tapping opens WarScreen directly on Defense tab.
    await tester.tap(banner);
    await tester.pumpAndSettle();
    expect(find.byType(WarScreen), findsOneWidget);
    expect(find.textContaining('غازي'), findsWidgets);
  });

  testWidgets(
      'solo player without alliance: shows red banner and opens simple details sheet at 360x640 1.3x AR & EN',
      (tester) async {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      phone(tester, const Size(360, 640));
      final clock = ServerClock()..sync(testNow);
      final city = testCity({
        'id': 7,
        'alliance': null,
        'incoming_attacks': [
          _soloAttackJson(
            targetCityId: 7,
            arrivesAt: testNow.add(const Duration(minutes: 4, seconds: 10)),
            attackerName: 'المغير',
          ),
          _rallyAttackJson(
            targetCityId: 7,
            launchesAt: testNow.add(const Duration(minutes: 3, seconds: 5)),
            attackerName: 'قائد الحشد',
            attackerTag: 'RLY',
          ),
        ],
      });
      final cubit = mockCity(city);
      final rallyRepo = _MockRallyRepo();
      final reinfRepo = _MockReinfRepo();

      await tester.pumpWidget(wrap(
        cubit: cubit,
        rallyRepo: rallyRepo,
        reinfRepo: reinfRepo,
        clock: clock,
        locale: locale,
        textScale: 1.3,
        child: Scaffold(body: _buildHud(city, testNow)),
      ));
      await tester.pump();

      final banner = find.byKey(const ValueKey('incoming_attack_banner'));
      expect(banner, findsOneWidget);
      // Soonest attack is the enemy rally (~03:05).
      expect(find.textContaining('03:05'), findsOneWidget);
      verifyNever(rallyRepo.getWarOverview);

      // Tapping opens the simple details sheet, NOT WarScreen / "Join alliance".
      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('incoming_attacks_sheet')), findsOneWidget);
      expect(find.byType(WarScreen), findsNothing);
      expect(find.byKey(const ValueKey('war_no_alliance_msg')), findsNothing);
      expect(find.textContaining('المغير'), findsOneWidget);
      expect(find.textContaining('[RLY] قائد الحشد'), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'No overflow at 360x640 1.3x in ${locale.languageCode}',
      );

      await tester.tap(find.byKey(const ValueKey('incoming_attacks_sheet_close')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
      'attack on another alliance member does NOT show my banner, but shows red badge on War Hall button',
      (tester) async {
    phone(tester, const Size(360, 640));
    final clock = ServerClock()..sync(testNow);
    final city = testCity({
      'id': 7,
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 3},
      // Server sends only my city's incoming_attacks (empty), plus ally attack badge.
      'incoming_attacks': [
        _soloAttackJson(
          targetCityId: 99,
          arrivesAt: testNow.add(const Duration(minutes: 2)),
        ),
      ],
      'badges': {'alliance_incoming_attacks': 2},
    });
    final badges = CityBadges.of(city, testNow, (_) => false);
    expect(badges.warAttacks, 2);
    expect(badges.alliance, 2);

    final cubit = mockCity(city);
    final rallyRepo = _MockRallyRepo();
    final reinfRepo = _MockReinfRepo();

    await tester.pumpWidget(wrap(
      cubit: cubit,
      rallyRepo: rallyRepo,
      reinfRepo: reinfRepo,
      clock: clock,
      child: const WorldMapScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // My red banner stays hidden because targetCityId (99) != my city (7).
    expect(find.byKey(const ValueKey('incoming_attack_banner')), findsNothing);
    // War Hall button on the map shows red badge "2" from existing city.badges.
    final warBadge = find.byKey(const ValueKey('map_war_badge'));
    expect(warBadge, findsOneWidget);
    expect(
      find.descendant(of: warBadge, matching: find.text('2')),
      findsOneWidget,
    );
  });

  testWidgets(
      'cancelled, recalled, or arrived attacks disappear from the banner and trigger due refresh',
      (tester) async {
    phone(tester);
    final clock = ServerClock()..sync(testNow);
    final arrivesAt = testNow.add(const Duration(seconds: 40));
    final withAttack = testCity({
      'id': 7,
      'incoming_attacks': [
        _soloAttackJson(targetCityId: 7, arrivesAt: arrivesAt),
      ],
    });
    final afterCancel = testCity({
      'id': 7,
      'incoming_attacks': const [],
    });

    // Arrived attack marks city as having a due timer so CityCubit refreshes.
    expect(withAttack.hasDueTimer(testNow), isFalse);
    expect(withAttack.hasDueTimer(arrivesAt), isTrue);

    final cubit = MockCityCubit();
    whenListen(
      cubit,
      Stream<CityState>.fromIterable([
        CityState(city: afterCancel, now: testNow.add(const Duration(seconds: 5))),
      ]),
      initialState: CityState(city: withAttack, now: testNow),
    );
    final rallyRepo = _MockRallyRepo();
    final reinfRepo = _MockReinfRepo();

    // Active before cancel.
    await tester.pumpWidget(wrap(
      cubit: cubit,
      rallyRepo: rallyRepo,
      reinfRepo: reinfRepo,
      clock: clock,
      child: Scaffold(
        body: IncomingAttackBanner(city: withAttack, now: testNow),
      ),
    ));
    await tester.pump();
    expect(find.byKey(const ValueKey('incoming_attack_banner')), findsOneWidget);

    // Disappears when arrived (now >= arrivesAt).
    await tester.pumpWidget(wrap(
      cubit: cubit,
      rallyRepo: rallyRepo,
      reinfRepo: reinfRepo,
      clock: clock,
      child: Scaffold(
        body: IncomingAttackBanner(city: withAttack, now: arrivesAt),
      ),
    ));
    await tester.pump();
    expect(find.byKey(const ValueKey('incoming_attack_banner')), findsNothing);

    // Disappears when recalled/cancelled (removed from city.incomingAttacks).
    await tester.pumpWidget(wrap(
      cubit: cubit,
      rallyRepo: rallyRepo,
      reinfRepo: reinfRepo,
      clock: clock,
      child: Scaffold(
        body: IncomingAttackBanner(city: afterCancel, now: testNow),
      ),
    ));
    await tester.pump();
    expect(find.byKey(const ValueKey('incoming_attack_banner')), findsNothing);
  });

  testWidgets(
      'WorldMapScreen shows enemy rally red banner cleanly at 360x640 1.3x AR & EN',
      (tester) async {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      phone(tester, const Size(360, 640));
      final clock = ServerClock()..sync(testNow);
      final city = testCity({
        'id': 7,
        'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
        'incoming_attacks': [
          _rallyAttackJson(
            targetCityId: 7,
            status: 'marching',
            launchesAt: testNow.subtract(const Duration(minutes: 2)),
            arrivesAt: testNow.add(const Duration(minutes: 3, seconds: 5)),
          ),
        ],
      });
      final cubit = mockCity(city);
      final rallyRepo = _MockRallyRepo();
      final reinfRepo = _MockReinfRepo();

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
        reason: 'Map must show red incoming rally banner in ${locale.languageCode}',
      );
      expect(find.textContaining('03:05'), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'No overflow at 360x640 1.3x in ${locale.languageCode}',
      );
    }
  });
}
