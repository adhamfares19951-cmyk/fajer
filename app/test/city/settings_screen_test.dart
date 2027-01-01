import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/app.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:fajr_andalus/core/l10n/locale_cubit.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/view/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class _BrokenStorage implements LocaleStorage {
  @override
  Future<String?> read() => throw Exception('no storage');

  @override
  Future<void> write(String languageCode) => throw Exception('no storage');
}

void main() {
  const settings = PlayerSettings(
    notifications: {'timers': true, 'attacks': false},
    blocked: [BlockedPlayer(cityId: 9, cityName: 'طليطلة')],
  );

  late MockCityCubit cubit;
  late LocaleCubit locale;
  late MemoryLocaleStorage storage;
  late _MockAuthCubit auth;

  Future<void> pump(WidgetTester tester, {City? city}) async {
    phone(tester, const Size(400, 2000));
    cubit = mockCity(city ?? testCity());
    when(() => cubit.fetchSettings()).thenAnswer((_) async => settings);
    storage = MemoryLocaleStorage();
    locale = LocaleCubit(storage);
    addTearDown(locale.close);
    auth = _MockAuthCubit();
    when(() => auth.logout()).thenAnswer((_) async {});
    whenListen(auth, const Stream<AuthState>.empty(),
        initialState: const AuthState());
    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider<LocaleCubit>.value(value: locale),
        BlocProvider<AuthCubit>.value(value: auth),
      ],
      child: BlocBuilder<LocaleCubit, Locale>(
        builder: (_, l) =>
            arabicApp(const SettingsScreen(), cubit: cubit, locale: l),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('picking English changes the screen and is remembered',
      (tester) async {
    await pump(tester);
    expect(find.text('الإعدادات'), findsOneWidget);
    await tester.tap(find.text(ar.settingsLanguage));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(storage.languageCode, 'en');
  });

  testWidgets('signing out asks first and sits away from delete account',
      (tester) async {
    await pump(tester);
    // Reading order, right to left: sign out, then privacy, then delete account.
    double place(String label) {
      final at = tester.getCenter(find.text(label));
      return at.dy * 10000 - at.dx;
    }

    expect(place(ar.logout), lessThan(place(ar.privacyPolicy)));
    expect(place(ar.privacyPolicy), lessThan(place(ar.deleteAccount)));

    await tester.tap(find.text(ar.logout));
    await tester.pumpAndSettle();
    expect(find.text(ar.logoutConfirm), findsOneWidget);
    await tester.tap(find.text(ar.cancel));
    await tester.pumpAndSettle();
    verifyNever(() => auth.logout());

    await tester.tap(find.text(ar.logout));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.logout).last);
    await tester.pumpAndSettle();
    verify(() => auth.logout()).called(1);
  });

  testWidgets('help opens and brings a skipped guide back', (tester) async {
    await pump(
      tester,
      city: testCity({
        'tutorial': {'skipped': true, 'completed': false},
      }),
    );
    when(() => cubit.resumeTutorial()).thenAnswer((_) async => true);
    await tester.tap(find.text(ar.settingsHelp));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(ar.helpTitle('city')), findsOneWidget);
    await tester.tap(find.text(ar.tutResume));
    await tester.pump();
    verify(() => cubit.resumeTutorial()).called(1);
  });

  testWidgets('a notification switch and an unblock reach the server',
      (tester) async {
    await pump(tester);
    when(() => cubit.setNotification('attacks', true)).thenAnswer((_) async =>
        const PlayerSettings(notifications: {'timers': true, 'attacks': true}));
    when(() => cubit.unblockPlayer(9)).thenAnswer(
        (_) async => const PlayerSettings(notifications: {'timers': true}));

    await tester.tap(find.text(ar.settingsNotifications));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.notificationName('attacks')));
    await tester.pumpAndSettle();
    verify(() => cubit.setNotification('attacks', true)).called(1);
    expect(
      tester
          .widgetList<Switch>(find.byType(Switch))
          .map((w) => w.value)
          .toList(),
      [true, true],
    );
  });

  testWidgets('the block list lists the player and frees him', (tester) async {
    await pump(tester);
    when(() => cubit.unblockPlayer(9)).thenAnswer(
        (_) async => const PlayerSettings(notifications: {'timers': true}));
    await tester.tap(find.text(ar.settingsBlocked));
    await tester.pumpAndSettle();
    expect(find.text('طليطلة'), findsOneWidget);
    await tester.tap(find.text(ar.unblockPlayer));
    await tester.pumpAndSettle();
    expect(find.text('طليطلة'), findsNothing);
    expect(find.text(ar.settingsNoBlocked), findsOneWidget);
  });

  testWidgets('privacy link and delete account are there', (tester) async {
    await pump(tester);
    await tester.tap(find.text(ar.privacyPolicy));
    await tester.pumpAndSettle();
    expect(find.text(ar.copyLink), findsOneWidget);
    Navigator.of(tester.element(find.text(ar.copyLink))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.deleteAccount));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    // Without a password it says so instead of closing in silence.
    await tester.tap(find.text(ar.confirmDelete));
    await tester.pumpAndSettle();
    expect(find.text(ar.required), findsOneWidget);
    await tester.tap(find.text(ar.cancel));
    await tester.pumpAndSettle();
    verifyNever(() => cubit.deleteAccount(any()));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the saved language is used from the first screen',
      (tester) async {
    await tester.pumpWidget(FajrApp(
      tokenStorage: MemoryTokenStorage(),
      localeStorage: MemoryLocaleStorage('en'),
    ));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(TextField).first);
    expect(Localizations.localeOf(context).languageCode, 'en');
    expect(Directionality.of(context), TextDirection.ltr);
  });

  test('broken storage leaves the game in Arabic and still switches', () async {
    final cubit = LocaleCubit(_BrokenStorage());
    await cubit.restore();
    expect(cubit.state.languageCode, 'ar');
    await cubit.choose('en');
    expect(cubit.state.languageCode, 'en');
    await cubit.choose('fr');
    expect(cubit.state.languageCode, 'en');
    await cubit.close();
  });
}
