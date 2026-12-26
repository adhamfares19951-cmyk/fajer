import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../city/bloc/city_cubit.dart';
import '../../city/view/player_profile_dialog.dart';
import '../bloc/reinforcement_cubit.dart';
import '../data/reinforcement_models.dart';
import '../data/reinforcement_repository.dart';

IconData _allianceEmblemIcon(String emblem) => switch (emblem) {
      'falcon' => Icons.flutter_dash,
      'castle' => Icons.castle,
      'sword' => Icons.military_tech,
      'palm' => Icons.park,
      'star' => Icons.auto_awesome,
      _ => Icons.nightlight_round,
    };

/// Opens a public alliance profile card (from Rankings).
Future<void> showAllianceProfileDialog(
  BuildContext context, {
  required int allianceId,
  required String allianceName,
  ReinforcementRepository? repository,
}) {
  final cityCubit = context.read<CityCubit>();
  final repo = repository ?? context.read<ReinforcementRepository>();

  return showDialog<void>(
    context: context,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: cityCubit),
        BlocProvider(
          create: (_) => AllianceProfileCubit(repo)..load(allianceId),
        ),
      ],
      child: AllianceProfileDialog(
        allianceId: allianceId,
        allianceName: allianceName,
      ),
    ),
  );
}

class AllianceProfileDialog extends StatelessWidget {
  const AllianceProfileDialog({
    super.key,
    required this.allianceId,
    required this.allianceName,
  });

  final int allianceId;
  final String allianceName;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final fmt = NumberFormat.decimalPattern('en');

    return BlocConsumer<AllianceProfileCubit, AllianceProfileState>(
      listenWhen: (a, b) =>
          b.actionError != null && b.actionError != a.actionError,
      listener: (context, state) {
        final err = state.actionError;
        if (err != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(s.error(err.code, network: err.isNetwork)),
              backgroundColor: const Color(0xFFB33A2E),
            ));
          context.read<AllianceProfileCubit>().clearActionError();
        }
      },
      builder: (context, state) {
        final profile = state.profile;
        final error = state.error;

        return GameDialog(
          title: profile != null
              ? '[${profile.tag}] ${profile.name}'
              : allianceName,
          actions: [
            if (error != null && profile == null)
              GameButton(
                key: const ValueKey('alliance_profile_retry_btn'),
                label: s.retry,
                icon: Icons.refresh,
                onTap: () =>
                    context.read<AllianceProfileCubit>().load(allianceId),
              ),
            if (profile != null && profile.canJoin)
              GameButton(
                key: const ValueKey('alliance_profile_join_btn'),
                label: profile.isOpen ? s.joinNow : s.requestJoin,
                variant: GameButtonVariant.green,
                busy: state.joining,
                onTap: state.joining
                    ? null
                    : () async {
                        final cubit = context.read<AllianceProfileCubit>();
                        final cityCubit = context.read<CityCubit>();
                        final status = await cubit.join(allianceId);
                        if (!context.mounted || status == null) return;
                        await cityCubit.load();
                        await cubit.load(allianceId);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(
                            content: Text(status == 'requested'
                                ? s.requestSent
                                : s.allianceJoinedSuccess),
                          ));
                      },
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                s.get('close'),
                style: const TextStyle(color: AppTheme.sand),
              ),
            ),
          ],
          child: state.loading && profile == null
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.gold),
                  ),
                )
              : error != null && profile == null
                  ? Text(
                      s.error(error.code, network: error.isNetwork),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppTheme.ivory,
                        fontSize: 13.5,
                      ),
                    )
                  : profile == null
                      ? const SizedBox.shrink()
                      : _AllianceProfileBody(profile: profile, fmt: fmt),
        );
      },
    );
  }
}

class _AllianceProfileBody extends StatelessWidget {
  const _AllianceProfileBody({required this.profile, required this.fmt});

  final AlliancePublicProfile profile;
  final NumberFormat fmt;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFF223347),
                  child: Icon(
                    _allianceEmblemIcon(profile.emblem),
                    color: AppTheme.gold,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s.power}: ${fmt.format(profile.power)}',
                        style: const TextStyle(
                          color: Color(0xFFF3CF7A),
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        '${AppStrings.ltr('${profile.membersCount}/${profile.maxMembers}')} ${s.rankingsMembers} · ${profile.isOpen ? s.joinOpen : s.joinApproval}',
                        style: const TextStyle(
                          color: AppTheme.sand,
                          fontSize: 12,
                        ),
                      ),
                      if (profile.leaderName.isNotEmpty)
                        Text(
                          '${s.allianceLeaderLabel}: ${profile.leaderName}',
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (profile.description != null &&
                profile.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                profile.description!,
                style: const TextStyle(color: AppTheme.sand, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              s.tabMembers,
              style: const TextStyle(
                color: AppTheme.gold,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 6),
            for (final m in profile.members)
              InkWell(
                onTap: () => showPlayerProfile(
                  context,
                  cityId: m.cityId,
                  cityName: m.cityName,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1D2E40),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'R${m.rank}',
                          style: const TextStyle(
                            color: AppTheme.gold,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          m.cityName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        fmt.format(m.power),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: AppTheme.sand,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
