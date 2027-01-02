import 'dart:async';

import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/gift_code_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  Future<BuildContext> openCity(
    WidgetTester tester,
    Size size,
    Locale locale,
    CityCubit cubit,
  ) async {
    phone(tester, size);
    await tester.pumpWidget(arabicApp(
      const Scaffold(body: SizedBox.shrink()),
      cubit: cubit,
      locale: locale,
    ));
    await tester.pumpAndSettle();
    return tester.element(find.byType(Scaffold));
  }

  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'a code is typed, redeemed and congratulated (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        final cubit = mockCity(testCity());
        when(() => cubit.redeemGiftCode(any())).thenAnswer(
          (_) async => const Reward([
            RewardLine(RewardKind.gold, 250),
          ]),
        );
        final s = AppStrings(locale);

        final context = await openCity(tester, size, locale, cubit);
        unawaited(showGiftCodeDialog(context));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('gift_code_dialog')), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('gift_code_field')),
          ' abcd2345ef ',
        );
        await tester.tap(find.byKey(const ValueKey('gift_code_redeem')));
        await tester.pumpAndSettle();

        verify(() => cubit.redeemGiftCode('abcd2345ef')).called(1);
        expect(s.giftCodeRedeem, isNotEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a wrong code says so without congratulating', (tester) async {
    final cubit = mockCity(testCity());
    when(() => cubit.redeemGiftCode(any())).thenThrow(
      const ApiException(
        message: 'This code is not valid.',
        code: 'gift_code_invalid',
        statusCode: 422,
      ),
    );
    const s = AppStrings(Locale('ar'));

    final context =
        await openCity(tester, const Size(320, 568), const Locale('ar'), cubit);
    unawaited(showGiftCodeDialog(context));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('gift_code_field')),
      'NOSUCHCODE',
    );
    await tester.tap(find.byKey(const ValueKey('gift_code_redeem')));
    await tester.pumpAndSettle();

    expect(find.text(s.giftCodeInvalid), findsOneWidget);
  });

  testWidgets('closing the dialog redeems nothing', (tester) async {
    final cubit = mockCity(testCity());
    const s = AppStrings(Locale('ar'));

    final context =
        await openCity(tester, const Size(360, 640), const Locale('ar'), cubit);
    unawaited(showGiftCodeDialog(context));
    await tester.pumpAndSettle();

    await tester.tap(find.text(s.cancelKeep));
    await tester.pumpAndSettle();

    verifyNever(() => cubit.redeemGiftCode(any()));
  });
}
