import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'core/api/api_client.dart';
import 'core/audio/game_audio.dart';
import 'core/auth/token_storage.dart';
import 'core/clock/server_clock.dart';
import 'core/l10n/app_strings.dart';
import 'core/l10n/locale_cubit.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/bloc/auth_cubit.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/city/data/city_repository.dart';
import 'features/onboarding/data/story_storage.dart';
import 'features/rally/data/rally_repository.dart';
import 'features/reinforcement/data/reinforcement_repository.dart';
import 'router.dart';

class FajrApp extends StatefulWidget {
  const FajrApp({
    super.key,
    TokenStorage? tokenStorage,
    LocaleStorage? localeStorage,
    StoryStorage? storyStorage,
    GameAudio? audio,
  })  : _tokenStorage = tokenStorage,
        _localeStorage = localeStorage,
        _storyStorage = storyStorage,
        _audio = audio;

  final TokenStorage? _tokenStorage;
  final LocaleStorage? _localeStorage;
  final StoryStorage? _storyStorage;
  final GameAudio? _audio;

  @override
  State<FajrApp> createState() => _FajrAppState();
}

class _FajrAppState extends State<FajrApp> {
  late final ServerClock _clock;
  late final ApiClient _api;
  late final AuthRepository _authRepository;
  late final CityRepository _cityRepository;
  late final RallyRepository _rallyRepository;
  late final ReinforcementRepository _reinforcementRepository;
  late final AuthCubit _authCubit;
  late final LocaleCubit _localeCubit;
  late final StoryStorage _storyStorage;
  late final GoRouter _router;
  late final GameAudio _audio;
  bool _ownsAudio = false;

  @override
  void initState() {
    super.initState();
    if (widget._audio != null) {
      _audio = widget._audio!;
    } else {
      _audio = GameAudio();
      _ownsAudio = true;
    }
    GameAudio.setInstance(_audio);
    _audio.init();
    final tokens = widget._tokenStorage ?? SecureTokenStorage();
    _clock = ServerClock();
    _api = ApiClient(tokenStorage: tokens);
    _authRepository = AuthRepository(api: _api, tokenStorage: tokens);
    _cityRepository = CityRepository(api: _api, clock: _clock);
    _rallyRepository = RallyRepository(api: _api);
    _reinforcementRepository = ReinforcementRepository(api: _api);
    _authCubit = AuthCubit(_authRepository)..restore();
    _localeCubit =
        LocaleCubit(widget._localeStorage ?? const DeviceLocaleStorage())
          ..restore();
    _storyStorage = widget._storyStorage ?? const DeviceStoryStorage();
    _router = buildRouter(_authCubit);
  }

  @override
  void dispose() {
    _router.dispose();
    _authCubit.close();
    _localeCubit.close();
    if (_ownsAudio) {
      _audio.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: _clock),
        RepositoryProvider.value(value: _authRepository),
        RepositoryProvider.value(value: _cityRepository),
        RepositoryProvider.value(value: _rallyRepository),
        RepositoryProvider.value(value: _reinforcementRepository),
        RepositoryProvider<StoryStorage>.value(value: _storyStorage),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: _authCubit),
          BlocProvider.value(value: _localeCubit),
        ],
        child: BlocBuilder<LocaleCubit, Locale>(
          builder: (context, locale) {
            _api.language = locale.languageCode;
            return MaterialApp.router(
              onGenerateTitle: (context) => AppStrings.of(context).appTitle,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.dark(),
              locale: locale,
              supportedLocales: AppStrings.supportedLocales,
              localizationsDelegates: const [
                AppStrings.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              routerConfig: _router,
            );
          },
        ),
      ),
    );
  }
}
