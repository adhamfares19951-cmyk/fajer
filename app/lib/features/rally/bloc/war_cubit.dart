import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../data/rally_models.dart';
import '../data/rally_repository.dart';

class RallyUiError extends Equatable {
  const RallyUiError({this.code, this.isNetwork = false});

  factory RallyUiError.from(Object e) => e is ApiException
      ? RallyUiError(code: e.code, isNetwork: e.isNetwork)
      : const RallyUiError(isNetwork: true);

  final String? code;
  final bool isNetwork;

  @override
  List<Object?> get props => [code, isNetwork];
}

class WarState extends Equatable {
  const WarState({
    this.loading = false,
    this.busy = false,
    this.overview,
    this.error,
    this.actionError,
  });

  final bool loading;
  final bool busy;
  final WarOverview? overview;
  final RallyUiError? error;
  final RallyUiError? actionError;

  WarState copyWith({
    bool? loading,
    bool? busy,
    WarOverview? overview,
    RallyUiError? error,
    bool clearError = false,
    RallyUiError? actionError,
    bool clearActionError = false,
  }) =>
      WarState(
        loading: loading ?? this.loading,
        busy: busy ?? this.busy,
        overview: overview ?? this.overview,
        error: clearError ? null : (error ?? this.error),
        actionError:
            clearActionError ? null : (actionError ?? this.actionError),
      );

  @override
  List<Object?> get props => [loading, busy, overview, error, actionError];
}

class WarCubit extends Cubit<WarState> {
  WarCubit(this._repo) : super(const WarState());

  final RallyRepository _repo;

  Future<void> load() async {
    if (isClosed) return;
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final overview = await _repo.getWarOverview();
      if (isClosed) return;
      emit(state.copyWith(loading: false, overview: overview));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, error: RallyUiError.from(e)));
    }
  }

  Future<bool> withdraw(int rallyId) async {
    if (state.busy || isClosed) return false;
    emit(state.copyWith(busy: true, clearActionError: true));
    try {
      await _repo.withdraw(rallyId);
      final overview = await _repo.getWarOverview();
      if (isClosed) return true;
      emit(state.copyWith(busy: false, overview: overview));
      return true;
    } catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(busy: false, actionError: RallyUiError.from(e)));
      return false;
    }
  }

  Future<bool> kick(int rallyId, int participantId) async {
    if (state.busy || isClosed) return false;
    emit(state.copyWith(busy: true, clearActionError: true));
    try {
      await _repo.kick(rallyId, participantId);
      final overview = await _repo.getWarOverview();
      if (isClosed) return true;
      emit(state.copyWith(busy: false, overview: overview));
      return true;
    } catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(busy: false, actionError: RallyUiError.from(e)));
      return false;
    }
  }

  Future<bool> cancel(int rallyId) async {
    if (state.busy || isClosed) return false;
    emit(state.copyWith(busy: true, clearActionError: true));
    try {
      await _repo.cancel(rallyId);
      final overview = await _repo.getWarOverview();
      if (isClosed) return true;
      emit(state.copyWith(busy: false, overview: overview));
      return true;
    } catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(busy: false, actionError: RallyUiError.from(e)));
      return false;
    }
  }

  void clearActionError() {
    if (!isClosed) emit(state.copyWith(clearActionError: true));
  }
}
