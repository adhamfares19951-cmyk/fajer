import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/auth/data/auth_repository.dart';
import 'package:fajr_andalus/features/auth/data/user.dart';
import 'package:fajr_andalus/features/onboarding/view/loading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

const _user =
    User(id: 1, name: 'عمر', email: 'omar@example.com', gold: 500, vipLevel: 0);
const _offline = ApiException(message: 'network');
const _taken = ApiException(
  message: 'taken',
  statusCode: 422,
  fieldErrors: {'email': 'مستخدم'},
);

void main() {
  late _MockAuthRepository repository;

  setUp(() => repository = _MockAuthRepository());

  When<Future<User>> onRegister() => when(() => repository.register(
        name: any(named: 'name'),
        email: any(named: 'email'),
        password: any(named: 'password'),
        cityName: any(named: 'cityName'),
      ));

  When<Future<User>> onLogin() => when(() => repository.login(
      email: any(named: 'email'), password: any(named: 'password')));

  Future<void> register(AuthCubit cubit) => cubit.register(
      name: 'عمر', email: 'omar@example.com', password: 'p', cityName: 'قرطبة');

  test('no connection at start keeps the player signed in, retry enters',
      () async {
    var online = false;
    when(() => repository.hasToken()).thenAnswer((_) async => true);
    when(() => repository.me())
        .thenAnswer((_) async => online ? _user : throw _offline);
    final cubit = AuthCubit(repository);
    addTearDown(cubit.close);

    await cubit.restore();
    expect(cubit.state.status, AuthStatus.unknown);
    expect(cubit.state.error, _offline);
    verifyNever(() => repository.forgetToken());

    online = true;
    await cubit.restore();
    expect(cubit.state.status, AuthStatus.authenticated);
  });

  test('a registration whose answer was lost signs in on the next try',
      () async {
    var tries = 0;
    onRegister()
        .thenAnswer((_) async => throw tries++ == 0 ? _offline : _taken);
    onLogin().thenAnswer((_) async => _user);
    final cubit = AuthCubit(repository);
    addTearDown(cubit.close);

    await register(cubit);
    expect(cubit.state.error, _offline);
    await register(cubit);
    expect(cubit.state.status, AuthStatus.authenticated);
  });

  blocTest<AuthCubit, AuthState>(
    'an email taken by someone else stays an error',
    build: () {
      onRegister().thenThrow(_taken);
      return AuthCubit(repository);
    },
    act: register,
    verify: (cubit) {
      expect(cubit.state.error, _taken);
      verifyNever(() => repository.login(
          email: any(named: 'email'), password: any(named: 'password')));
    },
  );

  testWidgets('the start screen offers a retry, nothing overflows at 1.3',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var retries = 0;
    await tester.pumpWidget(arabicApp(MediaQuery(
      data: const MediaQueryData(
          size: Size(360, 640), textScaler: TextScaler.linear(1.3)),
      child: GameLoadingScreen(
        tipIndex: 0,
        error: 'لا يوجد اتصال بالخادم',
        onRetry: () => retries++,
      ),
    )));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('إعادة المحاولة'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });
}
