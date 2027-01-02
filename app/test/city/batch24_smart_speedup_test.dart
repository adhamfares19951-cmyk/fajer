import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/cancel_timer.dart';
import 'package:fajr_andalus/features/city/view/smart_speedup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  setUpAll(() {
    registerFallbackValue(0);
  });

  Future<void> pumpTrigger(
    WidgetTester tester,
    Size size,
    Locale locale,
    CityCubit cubit,
    Future<void> Function(BuildContext) onTap,
  ) async {
    phone(tester, size);
    await tester.pumpWidget(arabicApp(
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const ValueKey('trigger'),
              onPressed: () => onTap(context),
              child: const Text('go'),
            ),
          ),
        ),
      ),
      cubit: cubit,
      locale: locale,
    ));
    await tester.tap(find.byKey(const ValueKey('trigger')));
    await tester.pumpAndSettle();
  }

  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'the smart speedup shows what it spends, what stays, then spends it (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        final cubit = mockCity(testCity());
        when(() => cubit.smartSpeedupPreview(any())).thenAnswer(
          (_) async => <String, dynamic>{
            'item_key': 'speedup_15m',
            'minutes': 15,
            'remaining_seconds': 2400,
            'remaining_after_seconds': 1500,
            'waste_seconds': 0,
            'quantity_before': 3,
            'quantity_after': 2,
            'needs_confirm': true,
          },
        );
        when(() => cubit.smartSpeedup(any())).thenAnswer((_) async {});
        final s = AppStrings(locale);

        await pumpTrigger(tester, size, locale, cubit,
            (context) => showSmartSpeedupDialog(context, actionId: 7));

        expect(find.byKey(const ValueKey('smart_speedup_preview')), findsOneWidget);
        expect(find.text(s.smartSpeedupSpends(s.speedupMinutes(15))), findsOneWidget);
        expect(find.text(s.smartSpeedupLeft(2)), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('smart_speedup_confirm')));
        await tester.pumpAndSettle();

        verify(() => cubit.smartSpeedup(7)).called(1);
      });
    }
  }

  testWidgets('an empty bag says so instead of spending', (tester) async {
    final cubit = mockCity(testCity());
    when(() => cubit.smartSpeedupPreview(any()))
        .thenAnswer((_) async => <String, dynamic>{'item_key': null, 'reason': 'no_speedup'});
    final s = AppStrings(const Locale('ar'));

    await pumpTrigger(tester, const Size(320, 568), const Locale('ar'), cubit,
        (context) => showSmartSpeedupDialog(context, actionId: 3));

    expect(find.text(s.smartSpeedupNone), findsOneWidget);
    verifyNever(() => cubit.smartSpeedup(any()));
  });

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets('cancelling states the refund first (${locale.languageCode})',
        (tester) async {
      bool? answer;
      final cubit = mockCity(testCity());
      final s = AppStrings(locale);

      await pumpTrigger(
        tester,
        const Size(360, 640),
        locale,
        cubit,
        (context) async {
          answer = await confirmCancelTimer(
            context,
            refundLines: [s.cancelRefundFull],
          );
        },
      );

      expect(find.text(s.cancelConfirmTitle), findsOneWidget);
      expect(find.text(s.cancelRefundFull), findsOneWidget);
      expect(find.text(s.cancelNoSpeedupRefund), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cancel_timer_yes')));
      await tester.pumpAndSettle();
      expect(answer, isTrue);

      // And "keep it" leaves the timer alone.
      await tester.tap(find.byKey(const ValueKey('trigger')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.cancelKeep));
      await tester.pumpAndSettle();
      expect(answer, isFalse);
    });
  }

  test('a refunded map becomes one readable line', () {
    final s = AppStrings(const Locale('ar'));
    final lines = refundLinesFrom(s, {'wheat': 120, 'wood': 0, 'stone': 80});
    expect(lines.single, contains('120'));
    expect(lines.single, contains('80'));
    expect(refundLinesFrom(s, const {}), isEmpty);
  });
}
