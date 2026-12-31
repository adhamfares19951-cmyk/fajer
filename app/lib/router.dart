import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'core/clock/server_clock.dart';
import 'core/l10n/app_strings.dart';
import 'features/auth/bloc/auth_cubit.dart';
import 'features/auth/view/login_page.dart';
import 'features/auth/view/register_page.dart';
import 'features/city/bloc/city_cubit.dart';
import 'features/city/data/city_repository.dart';
import 'features/city/view/city_page.dart';
import 'features/onboarding/view/loading_screen.dart';

/// Routes follow the auth state: unknown → splash, signed out → login, signed in → city.
GoRouter buildRouter(AuthCubit auth) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: _StreamListenable(auth.stream),
    redirect: (context, state) {
      final status = auth.state.status;
      final location = state.matchedLocation;
      final onAuthPage = location == '/login' || location == '/register';

      switch (status) {
        case AuthStatus.unknown:
          return location == '/splash' ? null : '/splash';
        case AuthStatus.unauthenticated:
          return onAuthPage ? null : '/login';
        case AuthStatus.authenticated:
          return (onAuthPage || location == '/splash') ? '/city' : null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const _SplashPage()),
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterPage()),
      GoRoute(
        path: '/city',
        builder: (context, __) => BlocProvider(
          create: (_) => CityCubit(
            repository: context.read<CityRepository>(),
            clock: context.read<ServerClock>(),
          )..load(),
          child: const CityPage(),
        ),
      ),
    ],
  );
}

class _SplashPage extends StatelessWidget {
  const _SplashPage();

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthCubit>();
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        final error = state.error;
        return GameLoadingScreen(
          error: error == null
              ? null
              : AppStrings.of(context)
                  .error(error.code, network: error.isNetwork),
          onRetry: auth.restore,
        );
      },
    );
  }
}

/// Lets go_router re-check redirects whenever the auth cubit emits.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<dynamic> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
