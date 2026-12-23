import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../bloc/city_cubit.dart';

/// Asks, then blocks the player who owns [cityId]. True when it went through.
Future<bool> blockPlayerFlow(
  BuildContext context, {
  required int cityId,
  required String cityName,
}) async {
  final s = AppStrings.of(context);
  final cubit = context.read<CityCubit>();
  final messenger = ScaffoldMessenger.of(context);

  final sure = await confirmAction(
    context,
    title: s.blockPlayer,
    message: s.blockPlayerAsk(cityName),
    confirmLabel: s.blockPlayer,
  );
  if (!sure) return false;

  var blocked = false;
  String message;
  try {
    await cubit.blockPlayer(cityId);
    blocked = true;
    message = s.playerBlocked(cityName);
  } on ApiException catch (e) {
    message = s.error(e.code, network: e.isNetwork);
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  return blocked;
}
