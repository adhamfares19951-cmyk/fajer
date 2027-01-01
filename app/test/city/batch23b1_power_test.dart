import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/view/power_breakdown_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  const answer = {
    'total': 1000000,
    'parts': [
      {'key': 'buildings', 'power': 250000},
      {'key': 'troops', 'power': 600000},
      {'key': 'research', 'power': 100000},
      {'key': 'heroes', 'power': 50000},
      {'key': 'emir', 'power': 0},
      {'key': 'pets', 'power': 0},
    ],
  };

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets(
        'power breakdown shows every part, the biggest first (${locale.languageCode})',
        (tester) async {
      phone(tester, const Size(360, 640));
      final s = AppStrings(locale);
      final cubit = mockCity(testCity());
      when(() => cubit.fetchPowerBreakdown()).thenAnswer((_) async => answer);

      await tester.pumpWidget(arabicApp(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(0.65),
          ),
          child: PowerBreakdownScreen(),
        ),
        cubit: cubit,
        locale: locale,
      ));
      await tester.pumpAndSettle();

      expect(find.text('1,000,000'), findsOneWidget);
      expect(find.text(s.powerPart('troops')), findsOneWidget);
      expect(find.text('600,000'), findsOneWidget);
      expect(find.textContaining('60.0%'), findsOneWidget);
      final troops =
          tester.getTopLeft(find.byKey(const ValueKey('power_part_troops')));
      final buildings =
          tester.getTopLeft(find.byKey(const ValueKey('power_part_buildings')));
      expect(troops.dy, lessThan(buildings.dy));

      await tester.scrollUntilVisible(find.text(s.powerBreakdownNote), 200);
      expect(find.text(s.powerPart('pets')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('every part has a name in both languages', () {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      final s = AppStrings(locale);
      for (final part in answer['parts']! as List) {
        final key = (part as Map)['key'] as String;
        expect(s.powerPart(key), isNot(contains('power_part')));
      }
    }
  });
}
