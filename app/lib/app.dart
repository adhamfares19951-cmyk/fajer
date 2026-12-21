import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'core/api/api_client.dart';
import 'core/auth/token_storage.dart';
import 'core/clock/server_clock.dart';
import 'core/l10n/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/bloc/auth_cubit.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/city/data/city_repository.dart';
import 'router.dart';

class FajrApp extends StatefulWidget {
  const FajrApp({super.key, TokenStorage? tokenStorage})
      : _tokenStorage = tokenStorage;

  final TokenStorage? _tokenStorage;

  @override
  State<FajrApp> createState() => _FajrAppState();
}

class _FajrAppState extends State<FajrApp> {
  late final ServerClock _clock;
  late final ApiClient _api;
  late final AuthRepository _authRepository;
  late final CityRepository _cityRepository;
  late final AuthCubit _authCubit;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    final tokens = widget._tokenStorage ?? SecureTokenStorage();
    _clock = ServerClock();
    _api = ApiClient(tokenStorage: tokens);
    _authRepository = AuthRepository(api: _api, tokenStorage: tokens);
    _cityRepository = CityRepository(api: _api, clock: _clock);
    _authCubit = AuthCubit(_authRepository)..restore();
    _router = buildRouter(_authCubit);
  }

  @override
  void dispose() {
    _router.dispose();
    _authCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: _clock),
        RepositoryProvider.value(value: _authRepository),
        RepositoryProvider.value(value: _cityRepository),
      ],
      child: BlocProvider.value(
        value: _authCubit,
        child: MaterialApp.router(
          onGenerateTitle: (context) => AppStrings.of(context).appTitle,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark(),
          locale: const Locale('ar'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: _router,
        ),
      ),
    );
  }
}
