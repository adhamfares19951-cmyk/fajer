import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../bloc/city_cubit.dart';

/// Night 3 / stage 5: one tap, the server picks the speedup that wastes least, and the
/// player sees what it spends and what stays before it goes.
Future<void> showSmartSpeedupDialog(
  BuildContext context, {
  required int actionId,
}) async {
  final cubit = context.read<CityCubit>();
  final s = AppStrings.of(context);

  Map<String, dynamic> preview;
  try {
    preview = await cubit.smartSpeedupPreview(actionId);
  } catch (e) {
    if (!context.mounted) return;
    final error = ApiException.of(e);
    // A dialog, because this opens from a sheet that would cover a snack bar.
    await _notice(
      context,
      const ValueKey('smart_speedup_error'),
      s.error(error.code, network: error.isNetwork),
    );
    return;
  }

  if (!context.mounted) return;

  final itemKey = preview['item_key'] as String?;
  if (itemKey == null) {
    await _notice(
        context, const ValueKey('smart_speedup_none'), s.smartSpeedupNone);
    return;
  }

  final minutes = (preview['minutes'] as num?)?.toInt() ?? 0;
  final leftSeconds = (preview['remaining_after_seconds'] as num?)?.toInt() ?? 0;
  final left = (preview['quantity_after'] as num?)?.toInt() ?? 0;

  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('smart_speedup_preview'),
      title: Text(s.smartSpeedup),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.smartSpeedupSpends(s.speedupMinutes(minutes))),
          const SizedBox(height: 6),
          Text(s.smartSpeedupAfter(_clock(leftSeconds))),
          const SizedBox(height: 6),
          Text(s.smartSpeedupLeft(left)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(s.cancelKeep),
        ),
        TextButton(
          key: const ValueKey('smart_speedup_confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(s.smartSpeedupUse),
        ),
      ],
    ),
  );

  if (sure == true) {
    await cubit.smartSpeedup(actionId);
  }
}

Future<void> _notice(BuildContext context, Key key, String text) =>
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: key,
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppStrings.of(dialogContext).cancelKeep),
          ),
        ],
      ),
    );

String _clock(int seconds) {
  final total = seconds < 0 ? 0 : seconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final sec = total % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
}
