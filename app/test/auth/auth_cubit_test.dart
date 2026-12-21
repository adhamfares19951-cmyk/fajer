import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/auth/data/auth_repository.dart';
import 'package:fajr_andalus/features/auth/data/user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAuthRepository repository;
  const user = User(id: 1, name: 'ثائر', email: 'thaer@example.com', gold: 500, vipLevel: 0);

  setUp(() => repository = _MockAuthRepository());

  blocTest<AuthCubit, AuthState>(
    'restore without a token → unauthenticated',
    build: () {
      when(() => repository.hasToken()).thenAnswer((_) async => false);
      return AuthCubit(repository);
    },
    act: (cubit) => cubit.restore(),
    expect: () => [const AuthState(status: AuthStatus.unauthenticated)],
  );

  blocTest<AuthCubit, AuthState>(
    'restore with a valid token → authenticated',
    build: () {
      when(() => repository.hasToken()).thenAnswer((_) async => true);
      when(() => repository.me()).thenAnswer((_) async => user);
      return AuthCubit(repository);
    },
    act: (cubit) => cubit.restore(),
    expect: () => [const AuthState(status: AuthStatus.authenticated, user: user)],
  );

  blocTest<AuthCubit, AuthState>(
    'restore with an expired token forgets it',
    build: () {
      when(() => repository.hasToken()).thenAnswer((_) async => true);
      when(() => repository.me()).thenThrow(const ApiException(message: 'Unauthenticated.', statusCode: 401));
      when(() => repository.forgetToken()).thenAnswer((_) async {});
      return AuthCubit(repository);
    },
    act: (cubit) => cubit.restore(),
    expect: () => [const AuthState(status: AuthStatus.unauthenticated)],
    verify: (_) => verify(() => repository.forgetToken()).called(1),
  );

  blocTest<AuthCubit, AuthState>(
    'login success → busy then authenticated',
    build: () {
      when(() => repository.login(email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => user);
      return AuthCubit(repository);
    },
    act: (cubit) => cubit.login(email: 'thaer@example.com', password: 'secret-pass-1'),
    expect: () => [
      const AuthState(busy: true),
      const AuthState(status: AuthStatus.authenticated, user: user),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'login failure keeps the form and shows the error',
    build: () {
      when(() => repository.login(email: any(named: 'email'), password: any(named: 'password')))
          .thenThrow(const ApiException(message: 'bad', statusCode: 422, fieldErrors: {'email': 'خطأ'}));
      return AuthCubit(repository);
    },
    act: (cubit) => cubit.login(email: 'thaer@example.com', password: 'wrong'),
    expect: () => [
      const AuthState(busy: true),
      isA<AuthState>()
          .having((s) => s.busy, 'busy', false)
          .having((s) => s.error?.fieldErrors['email'], 'email error', 'خطأ'),
    ],
  );
}
