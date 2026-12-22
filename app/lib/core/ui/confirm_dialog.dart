import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'game_ui_kit.dart';

/// Asks before an action that can't be undone. True only when the red button is tapped:
/// cancel, the back button and a tap outside all mean no.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => GameDialog(
      title: title,
      actions: [
        ConfirmButtons(
          confirmLabel: confirmLabel,
          onConfirm: () => Navigator.of(ctx).pop(true),
        ),
      ],
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: AppTheme.ivory,
          fontSize: 14,
          height: 1.6,
        ),
      ),
    ),
  );
  return ok ?? false;
}

/// Red confirm next to a plain cancel that closes the dialog.
class ConfirmButtons extends StatelessWidget {
  const ConfirmButtons({
    super.key,
    required this.confirmLabel,
    required this.onConfirm,
  });

  final String confirmLabel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: GameButton(
              label: confirmLabel,
              variant: GameButtonVariant.red,
              onTap: onConfirm,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GameButton(
              label: AppStrings.of(context).cancel,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      );
}
