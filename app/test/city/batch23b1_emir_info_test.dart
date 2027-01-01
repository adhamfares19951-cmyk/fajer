import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/view/emir_info_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  const played = {
    'record': {
      'attack_wins': 4,
      'attack_losses': 1,
      'defense_wins': 3,
      'defense_losses': 2,
      'pve_wins': 10,
      'pve_losses': 0,
    },
  };
  const fresh = {
    'record': {
      'attack_wins': 0,
      'attack_losses': 0,
      'defense_wins': 0,
      'defense_losses': 0,
      'pve_wins': 0,
      'pve_losses': 0,
    },
  };

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets('emir info shows the four sections (${locale.languageCode})',
        (tester) async {
      phone(tester, const Size(360, 640));
      final s = AppStrings(locale);
      final cubit = mockCity(testCity());
      when(() => cubit.fetchCityRecord()).thenAnswer((_) async => played);

      await tester.pumpWidget(arabicApp(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(0.65),
          ),
          child: EmirInfoScreen(),
        ),
        cubit: cubit,
        locale: locale,
      ));
      await tester.pumpAndSettle();

      expect(find.text(s.emirInfo), findsOneWidget);
      expect(find.text(s.emirInfoPower), findsOneWidget);
      expect(find.text(s.emirInfoRecord), findsOneWidget);
      expect(find.text(s.emirInfoEconomy), findsOneWidget);
      expect(find.byKey(const ValueKey('emir_bonus_button')), findsOneWidget);
      expect(find.byKey(const ValueKey('emir_power_button')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text(s.recordPveWins),
        200,
      );
      expect(find.text(s.recordPveWins), findsOneWidget);
      // 17 wins of 20 battles.
      expect(find.textContaining('85.0%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no battles yet says so instead of numbers', (tester) async {
    phone(tester, const Size(360, 640));
    final s = const AppStrings(Locale('ar'));
    final cubit = mockCity(testCity());
    when(() => cubit.fetchCityRecord()).thenAnswer((_) async => fresh);

    await tester.pumpWidget(arabicApp(
      const EmirInfoScreen(),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('emir_no_battles')), findsOneWidget);
    expect(find.text(s.emirNoBattles), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed record load offers retry', (tester) async {
    phone(tester, const Size(360, 640));
    final cubit = mockCity(testCity());
    when(() => cubit.fetchCityRecord())
        .thenThrow(const ApiException(message: 'network'));

    await tester.pumpWidget(arabicApp(
      const EmirInfoScreen(),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('load_retry_button')), findsOneWidget);

    when(() => cubit.fetchCityRecord()).thenAnswer((_) async => played);
    await tester.tap(find.byKey(const ValueKey('load_retry_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('load_retry_button')), findsNothing);
    expect(find.byKey(const ValueKey('emir_win_rate')), findsOneWidget);
  });
}
