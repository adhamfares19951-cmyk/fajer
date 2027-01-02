import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/emir_portrait.dart';
import '../bloc/city_cubit.dart';
import '../data/player_profile.dart';
import 'block_player.dart';

enum _ProfileAction { block, unblock, report }

/// Shows a player's public card. True when the player was blocked from it.
///
/// [notify] replaces the snack bar on screens where one would cover something.
Future<bool> showPlayerProfile(
  BuildContext context, {
  required int cityId,
  required String cityName,
  PlayerNotice? notify,
}) async {
  final cubit = context.read<CityCubit>();
  final action = await showDialog<_ProfileAction>(
    context: context,
    builder: (_) => _PlayerProfileDialog(
      cubit: cubit,
      cityId: cityId,
      cityName: cityName,
    ),
  );
  if (action == null || !context.mounted) return false;

  final say = notify ?? snackBarNotice(context);
  final s = AppStrings.of(context);
  switch (action) {
    case _ProfileAction.block:
      return blockPlayerFlow(
        context,
        cityId: cityId,
        cityName: cityName,
        notify: say,
      );
    case _ProfileAction.unblock:
      try {
        await cubit.unblockPlayer(cityId);
        say(s.fill('player_unblocked', cityName));
      } on ApiException catch (e) {
        say(s.error(e.code, network: e.isNetwork), isError: true);
      }
    case _ProfileAction.report:
      await reportPlayerFlow(
        context,
        cityId: cityId,
        cityName: cityName,
        notify: say,
      );
  }
  return false;
}

/// Asks for the reason, then reports the player who owns [cityId] for review.
Future<void> reportPlayerFlow(
  BuildContext context, {
  required int cityId,
  required String cityName,
  PlayerNotice? notify,
}) async {
  final cubit = context.read<CityCubit>();
  final s = AppStrings.of(context);
  final say = notify ?? snackBarNotice(context);
  final reason = await _pickReportReason(context, cityName);
  if (reason == null) return;
  try {
    await cubit.reportPlayer(cityId: cityId, reason: reason);
    say(s.get('alliance_chat_reported'));
  } on ApiException catch (e) {
    say(s.error(e.code, network: e.isNetwork), isError: true);
  }
}

/// Reasons the server accepts that make sense for a player.
const _reportReasons = ['offensive_name', 'harassment', 'impersonation', 'other'];

Future<String?> _pickReportReason(BuildContext context, String name) {
  final s = AppStrings.of(context);
  return showDialog<String>(
    context: context,
    builder: (ctx) => Kit2Dialog(
      title: s.get('report_player'),
      actions: [
        for (final reason in _reportReasons)
          GameButton(
            key: ValueKey('report_reason_$reason'),
            label: s.get('report_reason_$reason'),
            onTap: () => Navigator.of(ctx).pop(reason),
          ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(s.cancel, style: const TextStyle(color: AppTheme.sand)),
        ),
      ],
      child: Text(
        s.fill('report_player_why', name),
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
      ),
    ),
  );
}

class _PlayerProfileDialog extends StatefulWidget {
  const _PlayerProfileDialog({
    required this.cubit,
    required this.cityId,
    required this.cityName,
  });

  final CityCubit cubit;
  final int cityId;
  final String cityName;

  @override
  State<_PlayerProfileDialog> createState() => _PlayerProfileDialogState();
}

class _PlayerProfileDialogState extends State<_PlayerProfileDialog> {
  PlayerProfile? _player;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final player = await widget.cubit.fetchPlayerProfile(widget.cityId);
      if (mounted) setState(() => _player = player);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final player = _player;
    final error = _error;
    void choose(_ProfileAction action) => Navigator.of(context).pop(action);

    return Kit2Dialog(
      title: player?.name ?? widget.cityName,
      actions: [
        if (error != null) GameButton(label: s.retry, onTap: _retry),
        if (player != null && !player.isMine) ...[
          GameButton(
            key: const ValueKey('profile_report_btn'),
            label: s.get('report_player'),
            icon: Icons.flag_outlined,
            onTap: () => choose(_ProfileAction.report),
          ),
          if (player.isBlocked)
            GameButton(
              key: const ValueKey('profile_unblock_btn'),
              label: s.unblockPlayer,
              icon: Icons.lock_open,
              variant: GameButtonVariant.green,
              onTap: () => choose(_ProfileAction.unblock),
            )
          else
            GameButton(
              key: const ValueKey('profile_block_btn'),
              label: s.blockPlayer,
              icon: Icons.block,
              variant: GameButtonVariant.red,
              onTap: () => choose(_ProfileAction.block),
            ),
        ],
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.get('close'),
              style: const TextStyle(color: AppTheme.sand)),
        ),
      ],
      child: player != null
          ? _facts(s, player)
          : error != null
              ? Text(
                  s.error(error.code, network: error.isNetwork),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 14),
                )
              : const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.gold),
                  ),
                ),
    );
  }

  Widget _facts(AppStrings s, PlayerProfile player) {
    final title = player.titleKey;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.gold,
          ),
          child: const ClipOval(child: EmirPortrait.face()),
        ),
        if (title != null) ...[
          const SizedBox(height: 6),
          Text(
            // The bonus in brackets belongs to the owner's own titles screen.
            s.titleName(title).split(' (').first,
            style: const TextStyle(
              color: AppTheme.gold,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 10),
        _fact(s.get('profile_emir_level'), '${player.emirLevel}'),
        _fact(s.palaceLevel, '${player.palaceLevel}'),
        _fact(s.power,
            NumberFormat.decimalPattern('en').format(player.power)),
        _fact(
          s.get('alliance_title'),
          player.allianceTag == null
              ? s.get('profile_no_alliance')
              : '[${player.allianceTag}] ${player.allianceName} · R${player.allianceRank}',
        ),
        _fact(s.coordinates, AppStrings.coords(player.x, player.y)),
      ],
    );
  }

  Widget _fact(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Text(label,
                style: const TextStyle(color: AppTheme.sand, fontSize: 13)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
}
