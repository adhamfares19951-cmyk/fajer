import 'dart:async';

import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/data/next_step.dart';
import 'package:fajr_andalus/features/city/view/next_steps_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

const _steps = [
  NextStep(
    kind: 'claim_reward',
    place: 'quests',
    params: {'count': 2, 'source': 'starter'},
  ),
  NextStep(
    kind: 'upgrade_building',
    place: 'building',
    key: 'farm',
    params: {
      'building_type': 'farm',
      'from_level': 3,
      'to_level': 4,
      'for_palace': true,
    },
  ),
  NextStep(kind: 'start_research', place: 'research'),
];

/// Pumps an empty city screen and opens the sheet on its context.
Future<void> _openSheet(
  WidgetTester tester,
  Size size,
  Locale locale,
  CityCubit cubit, {
  void Function(CityDestination)? onGo,
}) async {
  phone(tester, size);
  await tester.pumpWidget(arabicApp(
    const Scaffold(body: SizedBox.shrink()),
    cubit: cubit,
    locale: locale,
  ));
  // The strings delegate loads asynchronously; the first frame is empty until it settles.
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold));
  unawaited(showNextStepsSheet(context, onGo: onGo ?? (_) {}));
  await tester.pumpAndSettle();
}

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'three suggestions, each with a go (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        final cubit = mockCity(testCity());
        when(() => cubit.fetchNextSteps()).thenAnswer((_) async => _steps);
        final s = AppStrings(locale);
        final went = <CityDestination>[];

        await _openSheet(tester, size, locale, cubit, onGo: went.add);

        expect(find.text(s.nextStepsTitle), findsOneWidget);
        expect(find.text(s.building('farm')), findsNothing);
        expect(
          find.byKey(const ValueKey('next_step_go_start_research')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester
            .tap(find.byKey(const ValueKey('next_step_go_start_research')));
        await tester.pumpAndSettle();

        expect(went.single, CityDestination.research);
      });
    }
  }

  testWidgets('an empty answer says there is nothing urgent', (tester) async {
    final cubit = mockCity(testCity());
    when(() => cubit.fetchNextSteps()).thenAnswer((_) async => const []);

    await _openSheet(tester, const Size(320, 568), const Locale('ar'), cubit);

    expect(
      find.text(const AppStrings(Locale('ar')).nextStepsEmpty),
      findsOneWidget,
    );
  });

  testWidgets('a failure offers a retry', (tester) async {
    final cubit = mockCity(testCity());
    when(() => cubit.fetchNextSteps()).thenThrow(
      const ApiException(
        message: 'server_error',
        code: 'server_error',
        statusCode: 500,
      ),
    );

    await _openSheet(tester, const Size(360, 640), const Locale('en'), cubit);

    expect(
      find.text(const AppStrings(Locale('en')).nextStepsFailed),
      findsOneWidget,
    );
    expect(find.text(const AppStrings(Locale('en')).retry), findsOneWidget);
  });

  test('a suggestion maps to the destination it names', () {
    expect(
      destinationForStep(
          const NextStep(kind: 'start_research', place: 'research')),
      CityDestination.research,
    );
    expect(
      destinationForStep(const NextStep(
          kind: 'upgrade_building', place: 'building', key: 'wall')),
      const CityDestination.building('wall'),
    );
    expect(
      destinationForStep(const NextStep(kind: 'claim_reward', place: 'quests')),
      CityDestination.quests,
    );
    expect(
      destinationForStep(const NextStep(
          kind: 'claim_reward', place: 'tutorial', key: 'upgrade_palace_2')),
      const CityDestination.tutorial('upgrade_palace_2'),
    );
  });
}
