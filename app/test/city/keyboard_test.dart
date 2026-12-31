import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/auth/data/auth_repository.dart';
import 'package:fajr_andalus/features/auth/view/login_page.dart';
import 'package:fajr_andalus/features/auth/view/register_page.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/delete_account.dart';
import 'package:fajr_andalus/features/city/view/map_tools.dart';
import 'package:fajr_andalus/features/city/view/troop_count_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

const _screen = Size(360, 640);
const _keyboard = 290.0;

Future<void> _loadCairo() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

/// The smallest phone we care about, with the biggest font, as in the app.
Future<void> _pump(WidgetTester tester, Widget home,
    {CityCubit? cubit}) async {
  phone(tester, _screen);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    locale: const Locale('ar'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const [
      AppStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.3)),
      child: child!,
    ),
    home: BlocProvider<AuthCubit>(
      create: (_) => AuthCubit(_MockAuthRepository()),
      child: BlocProvider<CityCubit>.value(
        value: cubit ?? mockCity(testCity()),
        child: home,
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 400));
}

/// A screen with one button that opens [open].
Widget _opener(void Function(BuildContext) open) => Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
              onPressed: () => open(context), child: const Text('open')),
        ),
      ),
    );

/// Touches [field], raises the keyboard and wants the field above it.
Future<void> _typeIn(WidgetTester tester, Finder field) async {
  await tester.ensureVisible(field);
  await tester.tap(field);
  await tester.pump(const Duration(milliseconds: 300));
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  final rect = tester.getRect(field);
  expect(rect.bottom, lessThanOrEqualTo(_screen.height - _keyboard + .5),
      reason: 'the keyboard covers $field');
  expect(rect.top, greaterThanOrEqualTo(0));
  expect(tester.takeException(), isNull);
}

/// The button can be brought above the keyboard and touched there.
Future<void> _canReach(WidgetTester tester, Finder button) async {
  await tester.ensureVisible(button);
  await tester.pump(const Duration(milliseconds: 300));
  expect(tester.getCenter(button).dy, lessThan(_screen.height - _keyboard));
  expect(button.hitTestable(), findsOneWidget);
}

void main() {
  setUpAll(_loadCairo);

  testWidgets('sign in: both fields and the button stay above the keyboard',
      (tester) async {
    await _pump(tester, const LoginPage());
    for (var i = 0; i < 2; i++) {
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump(const Duration(milliseconds: 300));
      await _typeIn(tester, find.byType(TextFormField).at(i));
    }
    await _canReach(tester, find.text(ar.login).last);
  });

  testWidgets('new account: every field stays above the keyboard',
      (tester) async {
    await _pump(tester, const RegisterPage());
    final count = find.byType(TextFormField).evaluate().length;
    expect(count, greaterThan(2));
    for (var i = 0; i < count; i++) {
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump(const Duration(milliseconds: 300));
      await _typeIn(tester, find.byType(TextFormField).at(i));
    }
  });

  testWidgets('soldier count', (tester) async {
    await _pump(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: TroopCountField(
              value: 5, max: 5000, onChanged: (_) {}),
        ),
      ),
    );
    await tester.tap(find.byType(TroopCountField));
    await tester.pump(const Duration(milliseconds: 400));
    await _typeIn(tester, find.byKey(const Key('troop_count_input')));
    await _canReach(tester, find.byKey(const Key('troop_count_ok')));
  });

  testWidgets('map coordinates', (tester) async {
    await _pump(
      tester,
      _opener((context) => showDialog<void>(
            context: context,
            builder: (_) => CoordJumpDialog(
                initialX: 1, initialY: 2, maxCoord: 499, onJump: (_, __) {}),
          )),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 400));
    await _typeIn(tester, find.byKey(const Key('map_coord_x')));
    await _typeIn(tester, find.byKey(const Key('map_coord_y')));
  });

  testWidgets('favourite place name', (tester) async {
    final cubit = mockCity(testCity());
    when(cubit.fetchFavorites).thenAnswer((_) async => const []);
    await _pump(
      tester,
      _opener((context) => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => BlocProvider<CityCubit>.value(
              value: cubit,
              child: MapFavoritesSheet(
                  currentX: 1, currentY: 2, onJump: (_, __) {}),
            ),
          )),
      cubit: cubit,
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 400));
    await _typeIn(tester, find.byType(TextField));
  });

  testWidgets('password for deleting the account', (tester) async {
    await _pump(tester, _opener(deleteAccountFlow));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 400));
    await _typeIn(tester, find.byType(TextField));
    await _canReach(tester, find.text(ar.confirmDelete));
  });

  testWidgets('alliance name, tag and search', (tester) async {
    final cubit = mockCity(testCity());
    when(cubit.fetchMyAlliance).thenAnswer((_) async => null);
    when(() => cubit.fetchAlliances(q: any(named: 'q')))
        .thenAnswer((_) async => {
              'rules': {
                'create_cost_dinar': 500,
                'emblems': ['crescent', 'falcon', 'sword'],
              },
              'alliances': const <Map<String, dynamic>>[],
            });
    await _pump(tester, const AllianceScreen(), cubit: cubit);
    await tester.pump(const Duration(seconds: 1));
    await _typeIn(tester, find.byType(TextField));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(ar.allianceCreate));
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 2; i++) {
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump(const Duration(milliseconds: 300));
      await _typeIn(tester, find.byType(TextField).at(i));
    }
  });
}
