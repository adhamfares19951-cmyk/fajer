import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

Map<String, dynamic> _data({bool week = true}) => {
      'week_start': '2026-12-21',
      'recorded_from': '2026-12-21',
      'week': [
        {'city_id': 2, 'name': 'قرطبة', 'amount': 300},
        {'city_id': 1, 'name': 'إشبيلية', 'amount': 120},
      ],
      'total': [
        {'city_id': 1, 'name': 'إشبيلية', 'amount': 900},
        {'city_id': 2, 'name': 'قرطبة', 'amount': 400},
      ],
      'me': {'week': 120, 'total': 900},
    };

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'both tabs list the members and pin my row and the total (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        final cubit = mockCity(testCity());
        when(() => cubit.fetchAllianceDonations())
            .thenAnswer((_) async => _data());
        final s = AppStrings(locale);
        var week = true;

        phone(tester, size);
        await tester.pumpWidget(arabicApp(
          Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => DonationsPanel(
                weekTab: week,
                onTab: (value) => setState(() => week = value),
              ),
            ),
          ),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pumpAndSettle();

        expect(find.text('قرطبة'), findsOneWidget);
        expect(find.byKey(const ValueKey('donations_pinned_me')), findsOneWidget);
        expect(find.byKey(const ValueKey('donations_pinned_total')), findsOneWidget);
        expect(find.text(s.allianceDonationsSince('2026-12-21')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('donations_tab_total')));
        await tester.pumpAndSettle();

        expect(find.text('إشبيلية'), findsOneWidget);
      });
    }
  }

  testWidgets('an empty ranking says so', (tester) async {
    final cubit = mockCity(testCity());
    when(() => cubit.fetchAllianceDonations()).thenAnswer(
      (_) async => <String, dynamic>{
        'week_start': '2026-12-21',
        'recorded_from': null,
        'week': const [],
        'total': const [],
        'me': const {'week': 0, 'total': 0},
      },
    );
    const s = AppStrings(Locale('ar'));

    phone(tester, const Size(320, 568));
    await tester.pumpWidget(arabicApp(
      const Scaffold(body: DonationsPanel(weekTab: true, onTab: _ignore)),
      cubit: cubit,
      locale: const Locale('ar'),
    ));
    await tester.pumpAndSettle();

    expect(find.text(s.allianceDonationsNone), findsOneWidget);
  });
}

void _ignore(bool _) {}
