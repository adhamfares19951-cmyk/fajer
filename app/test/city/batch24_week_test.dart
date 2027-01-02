import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

Map<String, dynamic> _week() => {
      'timezone': 'Asia/Riyadh',
      'days': [
        {
          'date': '2026-12-23',
          'weekday': 3,
          'today': true,
          'race_key': 'cordoba_knights',
          'race_quest': 'hero_action',
          'events': [
            {'key': 'ramadan', 'state': 'running'},
          ],
        },
        for (var i = 24; i <= 29; i++)
          {
            'date': '2026-12-$i',
            'weekday': (i - 21) % 7 + 1,
            'today': false,
            'race_key': 'day_of_march',
            'race_quest': 'map_march',
            'events': const [],
          },
      ],
    };

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'seven days, today lit, and a tip for tomorrow (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        final cubit = mockCity(testCity());
        when(() => cubit.fetchEventWeek()).thenAnswer((_) async => _week());
        final s = AppStrings(locale);

        phone(tester, size);
        await tester.pumpWidget(arabicApp(
          const Scaffold(body: EventWeekPanel()),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('week_tip')), findsOneWidget);
        expect(find.byKey(const ValueKey('week_day_2026-12-23')), findsOneWidget);
        expect(find.byKey(const ValueKey('week_day_2026-12-29')), findsOneWidget);
        expect(find.text(s.weekToday), findsOneWidget);
        expect(
          find.text(s.weekEventLine('running', 'ramadan')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a failure offers a retry', (tester) async {
    final cubit = mockCity(testCity());
    when(() => cubit.fetchEventWeek()).thenThrow(Exception('boom'));
    const s = AppStrings(Locale('ar'));

    phone(tester, const Size(320, 568));
    await tester.pumpWidget(arabicApp(
      const Scaffold(body: EventWeekPanel()),
      cubit: cubit,
      locale: const Locale('ar'),
    ));
    await tester.pumpAndSettle();

    expect(find.text(s.retry), findsOneWidget);
  });
}
