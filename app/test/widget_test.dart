import 'package:fajr_andalus/app.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('without a saved token the app opens on the Arabic login screen', (tester) async {
    await tester.pumpWidget(FajrApp(tokenStorage: MemoryTokenStorage()));
    await tester.pumpAndSettle();

    expect(find.text('فجر الأندلس'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('تسجيل الدخول'))), TextDirection.rtl);
  });

  testWidgets('the register link opens the register form', (tester) async {
    await tester.pumpWidget(FajrApp(tokenStorage: MemoryTokenStorage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ما عندي حساب، أنشئ حساباً جديداً'));
    await tester.pumpAndSettle();

    expect(find.text('اسم الأمير'), findsOneWidget);
    expect(find.text('حساب جديد'), findsOneWidget);
  });

  testWidgets('back from the register form returns to the login screen', (tester) async {
    await tester.pumpWidget(FajrApp(tokenStorage: MemoryTokenStorage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ما عندي حساب، أنشئ حساباً جديداً'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('اسم الأمير'), findsNothing);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });
}
