import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/config.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/l10n/locale_cubit.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../auth/bloc/auth_cubit.dart';
import '../bloc/city_cubit.dart';
import '../data/player_settings.dart';
import 'delete_account.dart';
import 'gift_code_dialog.dart';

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

/// Settings (UI-6 #36): 3x3 icon grid where each icon opens its section sheet.
/// Gift code and account linking are omitted because the server has no endpoints.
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
    } catch (_) {
      // Language, audio, help and account still work without the server.
    }
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _loading = false;
    });
  }

  Future<void> _save(
    Future<PlayerSettings> Function(CityCubit) change, {
    VoidCallback? onUpdated,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    onUpdated?.call();
    try {
      final settings = await change(context.read<CityCubit>());
      if (mounted) {
        setState(() => _settings = settings);
        onUpdated?.call();
      }
    } on ApiException catch (e) {
      if (mounted) {
        _say(AppStrings.of(context).error(e.code, network: e.isNetwork));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        onUpdated?.call();
      }
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _openSheet(
    BuildContext context, {
    required String title,
    required Widget Function(BuildContext sheetCtx, StateSetter sheetSetState)
        builder,
  }) {
    final city = context.read<CityCubit>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // The city lives inside the city route; a sheet opens above it.
      builder: (sheetCtx) => BlocProvider.value(
        value: city,
        child: StatefulBuilder(
          builder: (innerCtx, sheetSetState) => Kit2Sheet(
            title: title,
            child: builder(innerCtx, sheetSetState),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cityState = context.watch<CityCubit>().state;
    final tut = cityState.city?.tutorial;
    final hasResumeGuide =
        ((tut?['skipped'] as bool?) ?? false) &&
            !((tut?['completed'] as bool?) ?? false);

    return BlocListener<CityCubit, CityState>(
      listenWhen: (a, b) =>
          b.actionError != null && b.actionError != a.actionError,
      listener: (context, state) => _say(s.error(state.actionError!.code,
          network: state.actionError!.isNetwork)),
      child: Kit2Screen(
        title: s.settingsTitle,
        body: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          children: [
            TileGrid(
              columns: 3,
              gap: 10,
              children: [
                _SettingsGridTile(
                  icon: Icons.language,
                  label: s.settingsLanguage,
                  onTap: () => _openSheet(
                    context,
                    title: s.settingsLanguage,
                    builder: (ctx, _) => _languages(ctx),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.volume_up_outlined,
                  label: s.settingsMusic,
                  onTap: () => _openSheet(
                    context,
                    title: s.settingsAudioMotion,
                    builder: (_, __) => _audioControls(s),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.motion_photos_off_outlined,
                  label: s.settingsReducedMotion,
                  onTap: () => _openSheet(
                    context,
                    title: s.settingsReducedMotion,
                    builder: (_, __) => _motionControls(s),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.notifications_outlined,
                  label: s.settingsNotifications,
                  onTap: () => _openSheet(
                    context,
                    title: s.settingsNotifications,
                    builder: (_, setSheet) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _notifications(s, setSheet),
                    ),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.block,
                  label: s.settingsBlocked,
                  onTap: () => _openSheet(
                    context,
                    title: s.settingsBlocked,
                    builder: (_, setSheet) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _blocked(s, setSheet),
                    ),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.mark_chat_read_outlined,
                  label: s.settingsMessages,
                  onTap: () => _openSheet(
                    context,
                    title: s.settingsMessages,
                    builder: (_, __) => const _MessagePolicyPicker(),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.help_outline,
                  label: s.settingsHelp,
                  badge: hasResumeGuide,
                  onTap: () => _openSheet(
                    context,
                    title: s.settingsHelp,
                    builder: (ctx, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _resumeTutorialTile(ctx, s),
                        for (final topic in _helpTopics) _helpTile(ctx, s, topic),
                      ],
                    ),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.card_giftcard,
                  label: s.giftCode,
                  onTap: () => showGiftCodeDialog(context),
                ),
                _SettingsGridTile(
                  icon: Icons.logout,
                  label: s.logout,
                  onTap: () => _logout(context, s),
                ),
                _SettingsGridTile(
                  icon: Icons.privacy_tip_outlined,
                  label: s.privacyPolicy,
                  onTap: () => _openSheet(
                    context,
                    title: s.privacyPolicy,
                    builder: (_, __) => _privacySection(s),
                  ),
                ),
                _SettingsGridTile(
                  icon: Icons.delete_forever,
                  label: s.deleteAccount,
                  danger: true,
                  onTap: () => deleteAccountFlow(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context, AppStrings s) async {
    final auth = context.read<AuthCubit>();
    final navigator = Navigator.of(context);
    final sure = await confirmAction(
      context,
      title: s.logout,
      message: s.logoutConfirm,
      confirmLabel: s.logout,
    );
    if (!sure) return;
    navigator.popUntil((route) => route.isFirst);
    await auth.logout();
  }

  Widget _languages(BuildContext context) {
    final locales = context.read<LocaleCubit>();
    final current = context.watch<LocaleCubit>().state.languageCode;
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

  Widget _audioControls(AppStrings s) {
    final audio = GameAudio.instance;
    return ListenableBuilder(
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
        ],
      ),
    );
  }

  Widget _motionControls(AppStrings s) {
    final audio = GameAudio.instance;
    return ListenableBuilder(
      listenable: audio,
      builder: (_, __) => Material(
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
    );
  }

  List<Widget> _notifications(AppStrings s, StateSetter setSheet) {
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
                : (on) => _save(
                      (c) => c.setNotification(e.key, on),
                      onUpdated: () => setSheet(() {}),
                    ),
          ),
        ),
    ];
  }

  List<Widget> _blocked(AppStrings s, StateSetter setSheet) {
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
                    : () => _save(
                          (c) => c.unblockPlayer(player.cityId),
                          onUpdated: () => setSheet(() {}),
                        ),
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

  Widget _helpTile(BuildContext context, AppStrings s, String topic) => Theme(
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

  Widget _privacySection(AppStrings s) {
    final url = AppConfig.privacyPolicyUrl('');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectableText(
          url,
          textDirection: TextDirection.ltr,
          style: const TextStyle(color: AppTheme.sand, fontSize: 12),
        ),
        const SizedBox(height: 8),
        GameButton(
          label: s.copyLink,
          icon: Icons.copy,
          variant: GameButtonVariant.gold,
          height: 40,
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (mounted) _say(s.linkCopied);
          },
        ),
      ],
    );
  }

  Widget _pending(AppStrings s) => _loading
      ? const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppTheme.gold),
            ),
          ),
        )
      : Row(
          children: [
            Expanded(
              child: Text(
                s.error('network', network: true),
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: _load,
              style: TextButton.styleFrom(
                foregroundColor: Kit2Colors.title,
                textStyle: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(s.retry),
            ),
          ],
        );

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(color: AppTheme.sand, fontSize: 12),
        ),
      );
}

/// Who may send this player a private message. The choice is saved as soon as it is pressed.
class _MessagePolicyPicker extends StatefulWidget {
  const _MessagePolicyPicker();

  @override
  State<_MessagePolicyPicker> createState() => _MessagePolicyPickerState();
}

class _MessagePolicyPickerState extends State<_MessagePolicyPicker> {
  static const _policies = ['everyone', 'friends_alliance', 'nobody'];

  String? _policy;
  bool _busy = true;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _run((cubit) => cubit.fetchMessagePolicy());
  }

  Future<void> _run(Future<String> Function(CityCubit) call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final policy = await call(context.read<CityCubit>());
      if (mounted) setState(() => _policy = policy);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.of(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_policy == null && _busy)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child:
                Center(child: CircularProgressIndicator(color: AppTheme.gold)),
          ),
        if (_policy != null)
          for (final policy in _policies)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GameButton(
                key: ValueKey('message_policy_$policy'),
                label: s.messagePolicy(policy),
                icon: policy == _policy ? Icons.check : null,
                variant: policy == _policy
                    ? GameButtonVariant.green
                    : GameButtonVariant.gold,
                height: 42,
                onTap: _busy || policy == _policy
                    ? null
                    : () => _run((cubit) => cubit.saveMessagePolicy(policy)),
              ),
            ),
        if (_error case final e?) ...[
          Text(
            s.error(e.code, network: e.isNetwork),
            key: const ValueKey('message_policy_error'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFE05246), fontSize: 12),
          ),
          if (_policy == null)
            TextButton(
              onPressed: () => _run((cubit) => cubit.fetchMessagePolicy()),
              child: Text(s.retry),
            ),
        ],
      ],
    );
  }
}

class _SettingsGridTile extends StatelessWidget {
  const _SettingsGridTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.badge = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final border = danger ? const Color(0x99E05246) : const Color(0x66D9A441);
    final iconColor = danger ? const Color(0xFFFF8A80) : Kit2Colors.title;

    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: danger
                  ? const [Color(0xFF2E1418), Color(0xFF1A0D10)]
                  : const [Color(0xFF1A2942), Color(0xFF0E1A2C)],
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: 1.2),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0A1220),
                      border: Border.all(color: border),
                    ),
                    child: Icon(icon, size: 22, color: iconColor),
                  ),
                  const SizedBox(height: 8),
                  TwoLineName(label, fontSize: 12),
                ],
              ),
              if (badge)
                const PositionedDirectional(
                  top: -4,
                  end: 0,
                  child: CircleAvatar(
                    radius: 5,
                    backgroundColor: Color(0xFFE05246),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
