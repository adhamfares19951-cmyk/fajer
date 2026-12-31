import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../bloc/auth_cubit.dart';
import 'auth_form.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _city = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _city.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthCubit>().register(
          name: _name.text.trim(),
          email: _email.text.trim(),
          password: _password.text,
          cityName: _city.text,
        );
  }

  void _toLogin() {
    context.read<AuthCubit>().clearError();
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return PopScope(
      // The two pages replace each other, so without this back would close the game.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _toLogin();
      },
      child: _form(s),
    );
  }

  Widget _form(AppStrings s) {
    return AuthFrame(
      formKey: _formKey,
      submitLabel: s.register,
      onSubmit: _submit,
      switchLabel: s.haveAccount,
      onSwitch: _toLogin,
      fields: [
        AuthField(
          controller: _name,
          label: s.playerName,
          serverField: 'name',
          validator: (v) {
            final length = v?.trim().length ?? 0;
            return (length < 3 || length > 20) ? s.nameLength : null;
          },
        ),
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
          validator: (v) =>
              (v == null || v.length < 8) ? s.passwordShort : null,
        ),
        AuthField(
          controller: _city,
          label: s.cityName,
          serverField: 'city_name',
        ),
      ],
    );
  }
}
