import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/l10n/locale_cubit.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../bloc/city_cubit.dart';
import '../data/player_settings.dart';
import 'delete_account.dart';

const _helpTopics = ['city', 'army', 'heroes', 'gear', 'map'];

Future<void> showSettingsScreen(BuildContext context) {
  final cubit = context.read<CityCubit>()..clearActionError();
  return Navigator.of(context).push(
    gamePageRoute<void>(
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const SettingsScreen()),
    ),
  );
}

/// Language, notifications, blocked players, help, privacy and account.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  PlayerSettings? _settings;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    PlayerSettings? settings;
    try {
      settings = await context.read<CityCubit>().fetchSettings();
    } on ApiException {
      // Language, help and account still work without the server.
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _loading = false;
    });
  }

  Future<void> _save(Future<PlayerSettings> Function(CityCubit) change) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final settings = await change(context.read<CityCubit>());
      if (mounted) setState(() => _settings = settings);
    } on ApiException catch (e) {
      if (mounted) {
        _say(AppStrings.of(context).error(e.code, network: e.isNetwork));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocListener<CityCubit, CityState>(
      listenWhen: (a, b) =>
          b.actionError != null && b.actionError != a.actionError,
      listener: (context, state) => _say(s.error(state.actionError!.code,
          network: state.actionError!.isNetwork)),
      child: GameScreenScaffold(
        bgKey: 'emir',
        scrimOpacity: 0.5,
        useSafeArea: false,
        appBar: AppBar(
          backgroundColor: AppTheme.panel,
          foregroundColor: AppTheme.ivory,
          titleSpacing: 0,
          centerTitle: true,
          title: GameTitleRibbon(title: s.settingsTitle),
        ),
        body: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 14, 28),
          children: [
            _section(s.settingsLanguage, Icons.language, [_languages(context)]),
            _section(
                s.settingsAudioMotion, Icons.volume_up_outlined, _audioMotion(s)),
            _section(s.settingsNotifications, Icons.notifications_outlined,
                _notifications(s)),
            _section(s.settingsBlocked, Icons.block, _blocked(s)),
            _section(s.settingsHelp, Icons.help_outline, [
              _resumeTutorialTile(context, s),
              for (final topic in _helpTopics) _helpTile(s, topic),
            ]),
            _section(
                s.settingsAccount, Icons.lock_person_outlined, _account(s)),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GamePanel.card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, size: 20, color: AppTheme.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: AppTheme.gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      );

  Widget _languages(BuildContext context) {
    final locales = context.read<LocaleCubit>();
    final current = context.watch<LocaleCubit>().state.languageCode;
    // Each language is written in itself, so it is found from the other one.
    return Row(
      children: [
        for (final (code, name) in const [
          ('ar', 'العربية'),
          ('en', 'English'),
        ]) ...[
          Expanded(
            child: GameButton(
              label: name,
              icon: code == current ? Icons.check : null,
              variant: code == current
                  ? GameButtonVariant.green
                  : GameButtonVariant.gold,
              onTap: () => locales.choose(code),
            ),
          ),
          if (code == 'ar') const SizedBox(width: 10),
        ],
      ],
    );
  }

  List<Widget> _audioMotion(AppStrings s) {
    final audio = GameAudio.instance;
    return [
      ListenableBuilder(
        listenable: audio,
        builder: (_, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: const Color(0xFF63BD69),
                title: Text(
                  s.settingsMusic,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                ),
                value: audio.musicEnabled,
                onChanged: (on) => audio.setMusicEnabled(on),
              ),
            ),
            if (audio.musicEnabled)
              Slider(
                value: audio.musicVolume,
                activeColor: AppTheme.gold,
                inactiveColor: const Color(0x44D9A441),
                onChanged: (v) => audio.setMusicVolume(v),
              ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: const Color(0xFF63BD69),
                title: Text(
                  s.settingsSfx,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                ),
                value: audio.sfxEnabled,
                onChanged: (on) => audio.setSfxEnabled(on),
              ),
            ),
            if (audio.sfxEnabled)
              Slider(
                value: audio.sfxVolume,
                activeColor: AppTheme.gold,
                inactiveColor: const Color(0x44D9A441),
                onChanged: (v) => audio.setSfxVolume(v),
              ),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeThumbColor: const Color(0xFF63BD69),
                title: Text(
                  s.settingsReducedMotion,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                ),
                subtitle: Text(
                  s.settingsReducedMotionNote,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                ),
                value: audio.reducedMotion,
                onChanged: (on) => audio.setReducedMotion(on),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _notifications(AppStrings s) {
    final settings = _settings;
    if (settings == null) return [_pending(s)];
    return [
      _note(s.settingsNotificationsNote),
      for (final e in settings.notifications.entries)
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeThumbColor: const Color(0xFF63BD69),
            title: Text(
              s.notificationName(e.key),
              style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
            ),
            value: e.value,
            onChanged: _saving
                ? null
                : (on) => _save((c) => c.setNotification(e.key, on)),
          ),
        ),
    ];
  }

  List<Widget> _blocked(AppStrings s) {
    final settings = _settings;
    if (settings == null) return [_pending(s)];
    return [
      _note(s.settingsBlockedNote),
      if (settings.blocked.isEmpty)
        Text(
          s.settingsNoBlocked,
          style: const TextStyle(color: AppTheme.ivory),
        ),
      for (final player in settings.blocked)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  player.cityName,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              GameButton(
                label: s.unblockPlayer,
                height: 38,
                onTap: _saving
                    ? null
                    : () => _save((c) => c.unblockPlayer(player.cityId)),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _resumeTutorialTile(BuildContext context, AppStrings s) {
    final cityState = context.watch<CityCubit>().state;
    final tut = cityState.city?.tutorial;
    final skipped = (tut?['skipped'] as bool?) ?? false;
    final completed = (tut?['completed'] as bool?) ?? false;
    if (!skipped || completed) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GameButton(
        label: s.tutResume,
        icon: Icons.explore,
        variant: GameButtonVariant.green,
        onTap: cityState.busy
            ? null
            : () async {
                await context.read<CityCubit>().resumeTutorial();
                if (context.mounted) {
                  _say(s.tutResumed);
                }
              },
      ),
    );
  }

  Widget _helpTile(AppStrings s, String topic) => Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 10),
            iconColor: AppTheme.gold,
            collapsedIconColor: AppTheme.sand,
            title: Text(
              s.helpTitle(topic),
              style: const TextStyle(
                color: AppTheme.ivory,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  s.helpBody(topic),
                  style: const TextStyle(
                    color: AppTheme.sand,
                    height: 1.6,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  List<Widget> _account(AppStrings s) {
    final url = AppConfig.privacyPolicyUrl('');
    return [
      Text(
        s.privacyPolicy,
        style: const TextStyle(
          color: AppTheme.ivory,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 4),
      SelectableText(
        url,
        textDirection: TextDirection.ltr,
        style: const TextStyle(color: AppTheme.sand, fontSize: 12),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (mounted) _say(s.linkCopied);
          },
          style: TextButton.styleFrom(foregroundColor: AppTheme.gold),
          icon: const Icon(Icons.copy, size: 16),
          label: Text(s.copyLink),
        ),
      ),
      const SizedBox(height: 8),
      GameButton(
        label: s.logout,
        icon: Icons.logout,
        onTap: () {
          final auth = context.read<AuthCubit>();
          Navigator.of(context).popUntil((route) => route.isFirst);
          auth.logout();
        },
      ),
      const SizedBox(height: 14),
      _note(s.deleteAccountWarn),
      GameButton(
        label: s.deleteAccount,
        icon: Icons.delete_forever,
        variant: GameButtonVariant.red,
        onTap: () => deleteAccountFlow(context),
      ),
    ];
  }

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style:
              const TextStyle(color: AppTheme.sand, fontSize: 12, height: 1.5),
        ),
      );

  /// Shown while the server's part is loading, or when it did not answer.
  Widget _pending(AppStrings s) => _loading
      ? const Center(
          child: Padding(
            padding: EdgeInsets.all(8),
            child: CircularProgressIndicator(color: AppTheme.gold),
          ),
        )
      : Row(
          children: [
            Expanded(
              child: Text(
                s.settingsLoadError,
                style: const TextStyle(color: AppTheme.sand),
              ),
            ),
            GameButton(label: s.retry, height: 38, onTap: _load),
          ],
        );
}
