import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/city_cubit.dart';

/// For a screen with a list of its own: an answer lost on the way may have changed
/// it, so it is asked for again as soon as the connection is back.
mixin ReconnectReload<T extends StatefulWidget> on State<T> {
  StreamSubscription<CityState>? _reconnects;

  void reloadAfterReconnect();

  @override
  void initState() {
    super.initState();
    final cubit = context.read<CityCubit>();
    var seen = cubit.state.syncs;
    _reconnects = cubit.stream.listen((state) {
      if (state.syncs == seen) return;
      seen = state.syncs;
      if (mounted) reloadAfterReconnect();
    });
  }

  @override
  void dispose() {
    _reconnects?.cancel();
    super.dispose();
  }
}
