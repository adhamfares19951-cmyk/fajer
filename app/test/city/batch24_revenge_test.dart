import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/social.dart';
import 'package:fajr_andalus/features/city/view/revenge_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'revenge lists the attackers and blocks the shielded one (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        phone(tester, size);
        final s = AppStrings(locale);
        final cubit = _MockCityCubit();
        whenListen(cubit, const Stream<CityState>.empty(),
            initialState: CityState(city: testCity(), now: testNow));
        when(() => cubit.fetchRevenge()).thenAnswer((_) async => [
              const RevengeTarget(
                cityId: 7,
                name: 'قلعة الشمال',
                x: 12,
                y: 30,
                attacks: 2,
                allianceTag: 'FJR',
                loot: {'wheat': 150},
              ),
              const RevengeTarget(
                cityId: 8,
                name: 'برج الجنوب',
                x: 4,
                y: 9,
                attacks: 1,
                canAttack: false,
                blockedReason: 'shielded',
              ),
            ]);

        await tester.pumpWidget(arabicApp(
          BlocProvider<CityCubit>.value(
            value: cubit,
            child: const RevengeScreen(),
          ),
          locale: locale,
        ));
        await tester.pumpAndSettle();

        expect(find.text(s.revengeTitle), findsOneWidget);
        expect(find.byKey(const ValueKey('revenge_row_7')), findsOneWidget);
        expect(find.byKey(const ValueKey('revenge_row_8')), findsOneWidget);
        expect(find.byKey(const ValueKey('revenge_blocked_8')), findsOneWidget);
        expect(find.text(s.revengeShielded), findsOneWidget);

        final mapButton = tester.widget<TextButton>(
          find.byKey(const ValueKey('revenge_map_8')),
        );
        expect(mapButton.onPressed, isNull);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('no attackers shows the empty line', (tester) async {
    phone(tester, const Size(360, 640));
    final s = const AppStrings(Locale('ar'));
    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: CityState(city: testCity(), now: testNow));
    when(() => cubit.fetchRevenge()).thenAnswer((_) async => const []);

    await tester.pumpWidget(arabicApp(
      BlocProvider<CityCubit>.value(
        value: cubit,
        child: const RevengeScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('revenge_empty')), findsOneWidget);
    expect(find.text(s.revengeEmpty), findsOneWidget);
  });
}
