import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../data/auth_repository.dart';
import '../data/user.dart';

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.busy = false,
    this.error,
  });

  final AuthStatus status;
  final User? user;

  /// A login/register request is running.
  final bool busy;

  /// Last failure, shown on the form.
  final ApiException? error;

  AuthState copyWith({
    AuthStatus? status,
    User? user,
    bool? busy,
    ApiException? error,
    bool clearError = false,
  }) =>
      AuthState(
        status: status ?? this.status,
        user: user ?? this.user,
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
      );

  @override
  List<Object?> get props => [status, user, busy, error];
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repository) : super(const AuthState());

  final AuthRepository _repository;

  /// On app start: a saved token is checked against /me.
  Future<void> restore() async {
    if (state.error != null) emit(const AuthState());
    if (!await _repository.hasToken()) {
      emit(const AuthState(status: AuthStatus.unauthenticated));
      return;
    }

    try {
      final user = await _repository.me();
      emit(AuthState(status: AuthStatus.authenticated, user: user));
    } on ApiException catch (e) {
      if (!e.isUnauthorized) {
        // No connection: the player is still signed in, so the start screen offers a retry.
        emit(AuthState(error: e));
        return;
      }
      await _repository.forgetToken();
      emit(const AuthState(status: AuthStatus.unauthenticated));
    }
  }

  Future<void> login({required String email, required String password}) =>
      _run(() => _repository.login(email: email, password: password));

  Future<void> register({
    required String name,
    required String email,
    required String password,
    String? cityName,
  }) =>
      _run(() async {
        final retry = _lostRegistration == email;
        _lostRegistration = null;
        try {
          return await _repository.register(
            name: name,
            email: email,
            password: password,
            cityName: cityName,
          );
        } on ApiException catch (e) {
          if (e.isNetwork) _lostRegistration = email;
          // The first try did reach the server, only its answer was lost: the account is there.
          if (retry && e.fieldErrors.containsKey('email')) {
            return _repository.login(email: email, password: password);
          }
          rethrow;
        }
      });

  /// Email of a registration that got no answer.
  String? _lostRegistration;

  Future<void> logout() async {
    try {
      await _repository.logout();
    } on ApiException {
      // The token is cleared anyway.
    }
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }

  void clearError() => emit(state.copyWith(clearError: true));

  Future<void> _run(Future<User> Function() action) async {
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final user = await action();
      emit(AuthState(status: AuthStatus.authenticated, user: user));
    } on ApiException catch (e) {
      emit(state.copyWith(busy: false, error: e));
    }
  }
}
