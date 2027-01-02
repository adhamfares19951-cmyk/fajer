import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../bloc/city_cubit.dart';
import 'reward_dialog.dart';

/// Night 3 / stage 6: type a gift code, then the congratulations window shows what came.
Future<void> showGiftCodeDialog(BuildContext context) async {
  final cubit = context.read<CityCubit>();

  final code = await showDialog<String>(
    context: context,
    builder: (_) => const _GiftCodeDialog(),
  );

  if (code == null || code.isEmpty || !context.mounted) return;

  try {
    final reward = await cubit.redeemGiftCode(code);
    if (!context.mounted || reward == null) return;
    await showRewardDialog(context, reward);
  } catch (e) {
    if (!context.mounted) return;
    final error = ApiException.of(e);
    final s = AppStrings.of(context);
    final message = switch (error.code) {
      'gift_code_used' => s.giftCodeUsed,
      'gift_code_invalid' => s.giftCodeInvalid,
      'too_many_attempts' => s.giftCodeTooMany,
      _ => s.giftCodeInvalid,
    };
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Owns its controller so the text field never outlives it during the closing animation.
class _GiftCodeDialog extends StatefulWidget {
  const _GiftCodeDialog();

  @override
  State<_GiftCodeDialog> createState() => _GiftCodeDialogState();
}

class _GiftCodeDialogState extends State<_GiftCodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      key: const ValueKey('gift_code_dialog'),
      title: Text(s.giftCode),
      content: TextField(
        key: const ValueKey('gift_code_field'),
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(hintText: s.giftCodeHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancelKeep),
        ),
        TextButton(
          key: const ValueKey('gift_code_redeem'),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(s.giftCodeRedeem),
        ),
      ],
    );
  }
}
