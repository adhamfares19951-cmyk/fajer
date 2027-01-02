import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/exposed_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

City exposedCity({
  String? shieldUntil,
  List<Map<String, dynamic>> troops = const [],
  num wheat = 5000,
  num protected = 700,
  Map<String, dynamic>? tutorial,
}) =>
    testCity({
      'shield_until': shieldUntil,
      if (tutorial != null) 'tutorial': tutorial,
      'resources': [stock('wheat', wheat)],
      'troops': troops,
      'warehouse': {
        'level': 5,
        'capacity': 10000,
        'protected_per_resource': protected,
        'protected_ratio': 0.07,
      },
    });

void main() {
  setUp(ExposedBanner.resetDismissed);

  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'the exposed line shows with its two buttons (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        phone(tester, size);
        final s = AppStrings(locale);
        var shielded = false;
        var recalled = false;
        final city = exposedCity();

        await tester.pumpWidget(arabicApp(
          Scaffold(
            body: ExposedBanner(
              city: city,
              now: testNow,
              onShield: () => shielded = true,
              onRecall: () => recalled = true,
            ),
          ),
          locale: locale,
        ));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('city_exposed_banner')), findsOneWidget);
        expect(find.text(s.exposedLine), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('city_exposed_shield')));
        await tester.tap(find.byKey(const ValueKey('city_exposed_recall')));
        expect(shielded, isTrue);
        expect(recalled, isTrue);

        // Dismissing hides it for the day.
        await tester.tap(find.byKey(const ValueKey('city_exposed_dismiss')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('city_exposed_banner')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  test('a city still in the opening guide is not nagged', () {
    expect(
      ExposedBanner.isExposed(
        exposedCity(tutorial: {
          'active': true,
          'total_steps': 10,
          'current_step': {'key': 'upgrade_palace_2', 'target_hint': 'palace'},
        }),
        testNow,
      ),
      isFalse,
    );
  });

  test('a shielded, guarded or poor city is not exposed', () {
    final now = testNow;
    expect(ExposedBanner.isExposed(exposedCity(), now), isTrue);
    expect(
      ExposedBanner.isExposed(
        exposedCity(shieldUntil: '2027-12-31T10:00:00Z'),
        now,
      ),
      isFalse,
    );
    expect(
      ExposedBanner.isExposed(
        exposedCity(troops: [
          {'type': 'infantry', 'tier': 1, 'count': 10, 'wounded': 0}
        ]),
        now,
      ),
      isFalse,
    );
    expect(
      ExposedBanner.isExposed(exposedCity(wheat: 100), now),
      isFalse,
    );
  });
}
