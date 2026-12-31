import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../bloc/city_cubit.dart';

/// Explains what is lost, asks for the password, deletes the account and signs out.
Future<void> deleteAccountFlow(BuildContext context) async {
  final s = AppStrings.of(context);
  final password = await showDialog<String>(
    context: context,
    builder: (_) => _DeleteAccountDialog(strings: s),
  );
  if (password == null || password.isEmpty || !context.mounted) return;

  final auth = context.read<AuthCubit>();
  final deleted = await context.read<CityCubit>().deleteAccount(password);
  if (deleted && context.mounted) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    auth.logout();
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.strings});

  final AppStrings strings;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return Kit2Dialog(
      title: s.deleteAccount,
      actions: [
        ConfirmButtons(
          confirmLabel: s.confirmDelete,
          onConfirm: () => _password.text.isEmpty
              ? setState(() => _missing = true)
              : Navigator.of(context).pop(_password.text),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s.deleteAccountWarn,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.ivory, height: 1.6),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(
              labelText: s.password,
              errorText: _missing ? s.required : null,
              filled: true,
              fillColor: const Color(0xCC09131E),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Kit2Colors.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Kit2Colors.line),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
