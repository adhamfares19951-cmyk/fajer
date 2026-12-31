import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/auth_cubit.dart';

/// Shared Kit2 frame for the login and register screens:
/// no wooden panel, full-bleed backdrop, and keyboard-safe scrolling so fields are never covered.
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

    return Scaffold(
      backgroundColor: Kit2Colors.bottom,
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            GameArt.loadingScreen,
            fit: BoxFit.cover,
            cacheWidth: 960,
            errorBuilder: (_, __, ___) =>
                const ColoredBox(color: Kit2Colors.bottom),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x99070D14),
                  Color(0xCC070D14),
                  Color(0xEB070D14),
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 18,
                    vertical: 20,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 40)
                          .clamp(0.0, double.infinity),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Container(
                          key: const ValueKey('auth_card'),
                          padding: const EdgeInsetsDirectional.fromSTEB(
                              20, 24, 20, 18),
                          decoration: BoxDecoration(
                            color: const Color(0xEB0E1A28),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(0x88D9A441),
                              width: 1.2,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0xAA000000),
                                blurRadius: 20,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Form(
                            key: formKey,
                            // A corrected field stops being red before the next try.
                            autovalidateMode:
                                AutovalidateMode.onUserInteractionIfError,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  s.appTitle,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    color: AppTheme.gold,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 28,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  s.tagline,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: AppTheme.sand,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  height: 1,
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 24),
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.transparent,
                                        Color(0x88D9A441),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 18),
                                BlocBuilder<AuthCubit, AuthState>(
                                  buildWhen: (a, b) => a.error != b.error,
                                  builder: (context, state) {
                                    final error = state.error;
                                    if (error == null ||
                                        error.fieldErrors.isNotEmpty) {
                                      return const SizedBox.shrink();
                                    }
                                    return Container(
                                      margin: const EdgeInsetsDirectional.only(
                                          bottom: 14),
                                      padding:
                                          const EdgeInsetsDirectional.symmetric(
                                              horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: const Color(0x33D9534F),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: const Color(0x88D9534F),
                                        ),
                                      ),
                                      child: Text(
                                        s.error(error.code,
                                            network: error.isNetwork),
                                        style: TextStyle(
                                          color: theme.colorScheme.error,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                for (final field in fields) ...[
                                  field,
                                  const SizedBox(height: 12),
                                ],
                                const SizedBox(height: 6),
                                BlocBuilder<AuthCubit, AuthState>(
                                  buildWhen: (a, b) => a.busy != b.busy,
                                  builder: (context, state) => GameButton(
                                    label: submitLabel,
                                    height: 48,
                                    busy: state.busy,
                                    onTap: state.busy ? null : onSubmit,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextButton(
                                  onPressed: onSwitch,
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppTheme.gold,
                                    textStyle: const TextStyle(
                                      fontFamily: AppTheme.fontFamily,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  child: Text(switchLabel),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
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
        scrollPadding: const EdgeInsets.only(bottom: 120),
        validator: validator,
        onChanged: (_) {
          if (state.error != null) context.read<AuthCubit>().clearError();
        },
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: const Color(0xCC09131E),
          contentPadding:
              const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 13),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Kit2Colors.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Kit2Colors.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppTheme.gold, width: 1.4),
          ),
          errorText: state.error?.fieldErrors[serverField],
          errorMaxLines: 3,
        ),
      ),
    );
  }
}
