import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../bloc/auth_cubit.dart';
import 'auth_form.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthCubit>().login(
          email: _email.text.trim(),
          password: _password.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return AuthFrame(
      formKey: _formKey,
      submitLabel: s.login,
      onSubmit: _submit,
      switchLabel: s.noAccount,
      onSwitch: () {
        context.read<AuthCubit>().clearError();
        context.go('/register');
      },
      fields: [
        AuthField(
          controller: _email,
          label: s.email,
          serverField: 'email',
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          validator: (v) =>
              (v == null || !v.contains('@')) ? s.invalidEmail : null,
        ),
        AuthField(
          controller: _password,
          label: s.password,
          serverField: 'password',
          obscure: true,
          validator: (v) => (v == null || v.isEmpty) ? s.required : null,
        ),
      ],
    );
  }
}
