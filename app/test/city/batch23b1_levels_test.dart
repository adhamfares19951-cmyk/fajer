import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/view/building_levels_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  final answer = {
    'type': 'warehouse',
    'levels': [
      for (var level = 1; level <= 25; level++)
        {
          'level': level,
          'power': 6 * level,
          'cost': {'wheat': 150 * level, 'wood': 250 * level, 'stone': 100, 'dinar': 0},
          'base_seconds': 60 * level,
          'requires_palace': level == 1 ? null : level,
          'effects': [
            {'key': 'capacity', 'value': 10000 * level},
            {'key': 'protected', 'value': 1000 * level},
          ],
        },
    ],
  };

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets(
        'every level of a building is listed, my level lit (${locale.languageCode})',
        (tester) async {
      phone(tester, const Size(360, 640));
      final s = AppStrings(locale);
      final cubit = mockCity(testCity());
      when(() => cubit.fetchBuildingLevels('warehouse'))
          .thenAnswer((_) async => answer);

      await tester.pumpWidget(arabicApp(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(0.65),
          ),
          child: BuildingLevelsScreen(type: 'warehouse', myLevel: 7),
        ),
        cubit: cubit,
        locale: locale,
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining(s.buildingLevels), findsOneWidget);
      // The list opens at the player's own level, so it is on screen right away.
      expect(find.byKey(const ValueKey('level_mine_7')), findsOneWidget);
      expect(find.text(s.levelsMyLevel), findsOneWidget);
      expect(find.textContaining(s.effectLabel('capacity')), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('level_row_25')),
        300,
      );
      expect(find.byKey(const ValueKey('level_row_25')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a failed load offers retry, then shows the ladder',
      (tester) async {
    phone(tester, const Size(360, 640));
    final s = const AppStrings(Locale('ar'));
    final cubit = mockCity(testCity());
    when(() => cubit.fetchBuildingLevels('warehouse')).thenThrow(
      const ApiException(message: 'network'),
    );

    await tester.pumpWidget(arabicApp(
      const BuildingLevelsScreen(type: 'warehouse', myLevel: 1),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('load_retry_button')), findsOneWidget);
    expect(find.text(s.retry), findsOneWidget);

    when(() => cubit.fetchBuildingLevels('warehouse'))
        .thenAnswer((_) async => answer);
    await tester.tap(find.byKey(const ValueKey('load_retry_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('load_retry_button')), findsNothing);
    expect(find.byKey(const ValueKey('level_row_1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final myLevel in const [1, 13, 25]) {
    testWidgets(
        'the ladder opens on my own level, fully on screen ($myLevel)',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      when(() => cubit.fetchBuildingLevels('warehouse'))
          .thenAnswer((_) async => answer);

      await tester.pumpWidget(arabicApp(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: BuildingLevelsScreen(type: 'warehouse', myLevel: myLevel),
        ),
        cubit: cubit,
      ));
      await tester.pumpAndSettle();

      final badge = find.byKey(ValueKey('level_mine_$myLevel'));
      expect(badge, findsOneWidget);

      final rect = tester.getRect(badge);
      expect(rect.top, greaterThanOrEqualTo(0.0));
      expect(rect.bottom, lessThanOrEqualTo(640.0));
      expect(tester.takeException(), isNull);
    });
  }
}
