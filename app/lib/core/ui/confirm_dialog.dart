import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/currency_icon.dart';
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

/// The screen whose gold question is open. A screen that is gone holds nothing back.
BuildContext? _askingForGold;

/// Asks before gold leaves the wallet, with the price and what stays after it.
///
/// Every button that spends gold goes through here. While the question is open a second
/// tap on the same button does nothing, and the answer counts once.
Future<bool> confirmGoldSpend(
  BuildContext context, {
  required String what,
  required int price,
  required int balance,
}) async {
  if (_askingForGold?.mounted ?? false) return false;
  _askingForGold = context;
  var answered = false;
  try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = AppStrings.of(ctx);
        return GameDialog(
          title: s.get('spend_gold_title'),
          actions: [
            ConfirmButtons(
              confirmLabel: s.get('spend_gold_confirm'),
              variant: GameButtonVariant.green,
              onConfirm: balance < price
                  ? null
                  : () {
                      if (answered) return;
                      answered = true;
                      Navigator.of(ctx).pop(true);
                    },
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                what,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              _GoldLine(label: s.get('spend_gold_price'), amount: price),
              const SizedBox(height: 6),
              _GoldLine(
                key: const Key('gold_after'),
                label: s.get('spend_gold_after'),
                amount: balance - price,
              ),
            ],
          ),
        );
      },
    );
    return ok ?? false;
  } finally {
    _askingForGold = null;
  }
}

class _GoldLine extends StatelessWidget {
  const _GoldLine({super.key, required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: AppTheme.sand)),
          ),
          const CurrencyIcon.gold(size: 18),
          const SizedBox(width: 5),
          Text(
            AppStrings.of(context).exactAmount(amount),
            style: const TextStyle(
              color: Color(0xFFF3CF7A),
              fontWeight: FontWeight.w900,
              fontSize: 15,
            ),
          ),
        ],
      );
}

/// Red confirm next to a plain cancel that closes the dialog.
class ConfirmButtons extends StatelessWidget {
  const ConfirmButtons({
    super.key,
    required this.confirmLabel,
    required this.onConfirm,
    this.variant = GameButtonVariant.red,
  });

  final String confirmLabel;

  /// Null shows the button switched off.
  final VoidCallback? onConfirm;
  final GameButtonVariant variant;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: GameButton(
              label: confirmLabel,
              variant: variant,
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
