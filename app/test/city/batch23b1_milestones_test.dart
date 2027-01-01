import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/view/palace_milestones_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  final answer = {
    'palace_level': 5,
    'milestones': [
      {
        'level': 2,
        'reached': true,
        'opens': [
          {'kind': 'building', 'key': 'warehouse', 'value': 2},
          {'kind': 'building', 'key': 'hero_hall', 'value': 2},
        ],
      },
      {
        'level': 5,
        'reached': true,
        'opens': [
          {'kind': 'plot', 'key': '5', 'value': 5},
        ],
      },
      {
        'level': 6,
        'reached': false,
        'opens': [
          {'kind': 'building', 'key': 'wall', 'value': 6},
          {'kind': 'building', 'key': 'forge', 'value': 6},
        ],
      },
      {
        'level': 8,
        'reached': false,
        'opens': [
          {'kind': 'requires', 'key': 'any_camp', 'value': 7},
        ],
      },
      {
        'level': 10,
        'reached': false,
        'opens': [
          {'kind': 'builder', 'key': 'queues', 'value': 2},
        ],
      },
    ],
  };

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets(
        'palace stations show what is reached and what is next (${locale.languageCode})',
        (tester) async {
      phone(tester, const Size(360, 640));
      final s = AppStrings(locale);
      final cubit = mockCity(testCity());
      when(() => cubit.fetchPalaceMilestones()).thenAnswer((_) async => answer);

      await tester.pumpWidget(arabicApp(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(0.65),
          ),
          child: PalaceMilestonesScreen(),
        ),
        cubit: cubit,
        locale: locale,
      ));
      await tester.pumpAndSettle();

      expect(find.text(s.palaceMilestones), findsOneWidget);
      expect(find.text(s.milestoneReached), findsNWidgets(2));
      // Palace 5, so the next station is 6: one level to go.
      expect(find.byKey(const ValueKey('milestone_levels_left')), findsOneWidget);
      expect(find.text(s.milestoneLevelsLeft(1)), findsOneWidget);
      expect(find.byKey(const ValueKey('milestone_6')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('milestone_10')),
        250,
      );
      expect(find.textContaining(s.milestoneKindBuilder), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
