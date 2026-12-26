import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../bloc/city_cubit.dart';

/// Tells the player how an action on another player went.
typedef PlayerNotice = void Function(String text, {bool isError});

PlayerNotice snackBarNotice(BuildContext context) {
  final messenger = ScaffoldMessenger.of(context);
  return (text, {isError = false}) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Asks, then blocks the player who owns [cityId]. True when it went through.
///
/// [notify] replaces the snack bar on screens where one would cover something.
Future<bool> blockPlayerFlow(
  BuildContext context, {
  required int cityId,
  required String cityName,
  PlayerNotice? notify,
}) async {
  final s = AppStrings.of(context);
  final cubit = context.read<CityCubit>();
  final say = notify ?? snackBarNotice(context);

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
  say(message, isError: !blocked);
  return blocked;
}
