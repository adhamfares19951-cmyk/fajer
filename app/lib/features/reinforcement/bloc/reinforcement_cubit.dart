import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/request_id.dart';
import '../data/reinforcement_models.dart';
import '../data/reinforcement_repository.dart';

class ReinforcementState extends Equatable {
  const ReinforcementState({
    this.loading = false,
    this.overview,
    this.error,
    this.acting = false,
    this.actionError,
  });

  final bool loading;
  final ReinforcementOverview? overview;
  final ApiException? error;
  final bool acting;
  final ApiException? actionError;

  ReinforcementState copyWith({
    bool? loading,
    ReinforcementOverview? overview,
    ApiException? error,
    bool clearError = false,
    bool? acting,
    ApiException? actionError,
    bool clearActionError = false,
  }) =>
      ReinforcementState(
        loading: loading ?? this.loading,
        overview: overview ?? this.overview,
        error: clearError ? null : (error ?? this.error),
        acting: acting ?? this.acting,
        actionError:
            clearActionError ? null : (actionError ?? this.actionError),
      );

  @override
  List<Object?> get props => [loading, overview, error, acting, actionError];
}

class ReinforcementCubit extends Cubit<ReinforcementState> {
  ReinforcementCubit(this._repo) : super(const ReinforcementState());

  final ReinforcementRepository _repo;

  Future<void> load() async {
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final overview = await _repo.fetchOverview();
      if (!isClosed) {
        emit(state.copyWith(
            loading: false, overview: overview, clearError: true));
      }
    } on ApiException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(loading: false, error: e));
      }
    }
  }

  Future<bool> withdraw(int marchId) async {
    emit(state.copyWith(acting: true, clearActionError: true));
    try {
      final overview = await _repo.withdraw(marchId);
      if (!isClosed) {
        emit(state.copyWith(acting: false, overview: overview));
      }
      return true;
    } on ApiException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(acting: false, actionError: e));
      }
      return false;
    }
  }

  Future<bool> sendBack(int marchId) async {
    emit(state.copyWith(acting: true, clearActionError: true));
    try {
      final overview = await _repo.sendBack(marchId);
      if (!isClosed) {
        emit(state.copyWith(acting: false, overview: overview));
      }
      return true;
    } on ApiException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(acting: false, actionError: e));
      }
      return false;
    }
  }

  void clearActionError() => emit(state.copyWith(clearActionError: true));
}

class SendReinforcementState extends Equatable {
  const SendReinforcementState({
    this.loading = false,
    this.target,
    this.error,
    this.sending = false,
    this.actionError,
  });

  final bool loading;
  final ReinforcementTargetInfo? target;
  final ApiException? error;
  final bool sending;
  final ApiException? actionError;

  SendReinforcementState copyWith({
    bool? loading,
    ReinforcementTargetInfo? target,
    ApiException? error,
    bool clearError = false,
    bool? sending,
    ApiException? actionError,
    bool clearActionError = false,
  }) =>
      SendReinforcementState(
        loading: loading ?? this.loading,
        target: target ?? this.target,
        error: clearError ? null : (error ?? this.error),
        sending: sending ?? this.sending,
        actionError:
            clearActionError ? null : (actionError ?? this.actionError),
      );

  @override
  List<Object?> get props => [loading, target, error, sending, actionError];
}

class SendReinforcementCubit extends Cubit<SendReinforcementState> {
  SendReinforcementCubit(this._repo) : super(const SendReinforcementState());

  final ReinforcementRepository _repo;
  final RetryRequestId _request = RetryRequestId();

  Future<void> loadTarget(int cityId) async {
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final target = await _repo.fetchTargetCapacity(cityId);
      if (!isClosed) {
        emit(state.copyWith(loading: false, target: target, clearError: true));
      }
    } on ApiException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(loading: false, error: e));
      }
    }
  }

  Future<bool> send({
    required int targetCityId,
    required List<Map<String, dynamic>> troops,
  }) async {
    emit(state.copyWith(sending: true, clearActionError: true));
    try {
      await _repo.sendReinforcement(
        targetCityId: targetCityId,
        troops: troops,
        requestId: _request.forTarget('$targetCityId'),
      );
      _request.clear();
      if (!isClosed) {
        emit(state.copyWith(sending: false));
      }
      return true;
    } on ApiException catch (e) {
      if (!e.isNetwork) _request.clear();
      if (!isClosed) {
        emit(state.copyWith(sending: false, actionError: e));
      }
      return false;
    }
  }

  void clearActionError() => emit(state.copyWith(clearActionError: true));
}

class AllianceProfileState extends Equatable {
  const AllianceProfileState({
    this.loading = false,
    this.profile,
    this.error,
    this.joining = false,
    this.actionError,
    this.joinResult,
  });

  final bool loading;
  final AlliancePublicProfile? profile;
  final ApiException? error;
  final bool joining;
  final ApiException? actionError;
  final String? joinResult;

  AllianceProfileState copyWith({
    bool? loading,
    AlliancePublicProfile? profile,
    ApiException? error,
    bool clearError = false,
    bool? joining,
    ApiException? actionError,
    bool clearActionError = false,
    String? joinResult,
  }) =>
      AllianceProfileState(
        loading: loading ?? this.loading,
        profile: profile ?? this.profile,
        error: clearError ? null : (error ?? this.error),
        joining: joining ?? this.joining,
        actionError:
            clearActionError ? null : (actionError ?? this.actionError),
        joinResult: joinResult ?? this.joinResult,
      );

  @override
  List<Object?> get props =>
      [loading, profile, error, joining, actionError, joinResult];
}

class AllianceProfileCubit extends Cubit<AllianceProfileState> {
  AllianceProfileCubit(this._repo) : super(const AllianceProfileState());

  final ReinforcementRepository _repo;

  Future<void> load(int allianceId) async {
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final profile = await _repo.fetchPublicAlliance(allianceId);
      if (!isClosed) {
        emit(
            state.copyWith(loading: false, profile: profile, clearError: true));
      }
    } on ApiException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(loading: false, error: e));
      }
    }
  }

  Future<String?> join(int allianceId) async {
    emit(state.copyWith(joining: true, clearActionError: true));
    try {
      final status = await _repo.joinAlliance(allianceId);
      if (!isClosed) {
        emit(state.copyWith(joining: false, joinResult: status));
      }
      return status;
    } on ApiException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(joining: false, actionError: e));
      }
      return null;
    }
  }

  void clearActionError() => emit(state.copyWith(clearActionError: true));
}
