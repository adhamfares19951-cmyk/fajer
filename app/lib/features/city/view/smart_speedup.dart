import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/ui/game_kit2.dart';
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ApiException.of(e).message)),
    );
    return;
  }

  if (!context.mounted) return;

  final itemKey = preview['item_key'] as String?;
  if (itemKey == null) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('smart_speedup_none'),
        content: Text(s.smartSpeedupNone),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(s.cancelKeep),
          ),
        ],
      ),
    );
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
