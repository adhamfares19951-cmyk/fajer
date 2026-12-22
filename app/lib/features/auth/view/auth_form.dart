import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/auth_cubit.dart';

/// Shared frame for the login and register screens: title, error banner, fields, button, switch link.
class AuthFrame extends StatelessWidget {
  const AuthFrame({
    super.key,
    required this.formKey,
    required this.fields,
    required this.submitLabel,
    required this.onSubmit,
    required this.switchLabel,
    required this.onSwitch,
  });

  final GlobalKey<FormState> formKey;
  final List<Widget> fields;
  final String submitLabel;
  final VoidCallback onSubmit;
  final String switchLabel;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);

    return GameScreenScaffold(
      bgKey: 'login',
      scrimOpacity: 0.34,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GamePanel(
              padding: const EdgeInsetsDirectional.all(22),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.appTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: AppTheme.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.tagline,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: AppTheme.sand),
                    ),
                    const SizedBox(height: 32),
                    BlocBuilder<AuthCubit, AuthState>(
                      buildWhen: (a, b) => a.error != b.error,
                      builder: (context, state) {
                        final error = state.error;
                        if (error == null || error.fieldErrors.isNotEmpty) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsetsDirectional.only(bottom: 16),
                          child: Text(
                            s.error(error.code, network: error.isNetwork),
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        );
                      },
                    ),
                    for (final field in fields) ...[
                      field,
                      const SizedBox(height: 14)
                    ],
                    const SizedBox(height: 8),
                    BlocBuilder<AuthCubit, AuthState>(
                      buildWhen: (a, b) => a.busy != b.busy,
                      builder: (context, state) => FilledButton(
                        onPressed: state.busy ? null : onSubmit,
                        child: state.busy
                            ? const SizedBox.square(
                                dimension: 22,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2.5),
                              )
                            : Text(submitLabel),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(onPressed: onSwitch, child: Text(switchLabel)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Text field that also shows the server's validation error for [serverField].
class AuthField extends StatelessWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    required this.serverField,
    this.validator,
    this.obscure = false,
    this.keyboardType,
    this.textDirection,
  });

  final TextEditingController controller;
  final String label;
  final String serverField;
  final String? Function(String?)? validator;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      buildWhen: (a, b) => a.error != b.error,
      builder: (context, state) => TextFormField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        textDirection: textDirection,
        validator: validator,
        onChanged: (_) {
          if (state.error != null) context.read<AuthCubit>().clearError();
        },
        decoration: InputDecoration(
          labelText: label,
          errorText: state.error?.fieldErrors[serverField],
          errorMaxLines: 3,
        ),
      ),
    );
  }
}
