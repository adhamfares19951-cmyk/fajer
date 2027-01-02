import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';

/// Night 3 / stage 5: cancelling a timer always says what comes back first.
Future<bool> confirmCancelTimer(
  BuildContext context, {
  required List<String> refundLines,
  String? extraNote,
}) async {
  final s = AppStrings.of(context);

  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('cancel_timer_confirm'),
      title: Text(s.cancelConfirmTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...refundLines.map((line) => Text(line)),
          const SizedBox(height: 8),
          Text(
            extraNote ?? s.cancelNoSpeedupRefund,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(s.cancelKeep),
        ),
        TextButton(
          key: const ValueKey('cancel_timer_yes'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(s.cancelConfirmYes),
        ),
      ],
    ),
  );

  return sure == true;
}

/// Turns a server `refunded` map into "قمح ١٢٠ · خشب ٨٠" lines.
List<String> refundLinesFrom(AppStrings s, Map<dynamic, dynamic> refunded) {
  final lines = <String>[];
  refunded.forEach((resource, amount) {
    final value = (amount as num?)?.toInt() ?? 0;
    if (value > 0) {
      lines.add('${s.resource(resource)} $value');
    }
  });
  if (lines.isEmpty) return const [];
  return [s.cancelRefund(lines.join(' · '))];
}
