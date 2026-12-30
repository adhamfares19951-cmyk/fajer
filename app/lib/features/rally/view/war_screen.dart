import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/art/game_art.dart';
import '../../../core/clock/server_clock.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../../city/bloc/city_cubit.dart';
import '../../city/view/alliance_screen.dart';
import '../../city/view/mail_screen.dart';
import '../../reinforcement/data/reinforcement_repository.dart';
import '../../reinforcement/view/send_reinforcement_sheet.dart';
import '../bloc/war_cubit.dart';
import '../data/rally_models.dart';
import '../data/rally_repository.dart';
import 'join_rally_sheet.dart';

Future<void> showWarScreen(
  BuildContext context, {
  int? rallyId,
  RallyRepository? repository,
  ReinforcementRepository? reinforcementRepository,
}) {
  final cityCubit = context.read<CityCubit>();
  final clock = context.read<ServerClock>();
  final repo = repository ?? context.read<RallyRepository>();
  final reinfRepo =
      reinforcementRepository ?? context.read<ReinforcementRepository>();

  return Navigator.of(context).push(
    gamePageRoute<void>(
      builder: (_) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider.value(value: clock),
          RepositoryProvider.value(value: repo),
          RepositoryProvider.value(value: reinfRepo),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: cityCubit),
            BlocProvider(
              create: (_) {
                final cubit = WarCubit(repo);
                if (cityCubit.state.city?.alliance != null) {
                  cubit.load();
                }
                return cubit;
              },
            ),
          ],
          child: WarScreen(focusRallyId: rallyId),
        ),
      ),
    ),
  );
}

/// Alliance War Hall (Screen 15): Active Rallies, Defense / Incoming Attacks, History.
class WarScreen extends StatefulWidget {
  const WarScreen({super.key, this.focusRallyId});

  /// The rally a chat notice points at: shown first and highlighted, wherever it is now.
  final int? focusRallyId;

  @override
  State<WarScreen> createState() => _WarScreenState();
}

class _WarScreenState extends State<WarScreen> {
  int _tabIndex = 0;
  Timer? _ticker;
  final Set<String> _refreshedDeadlines = <String>{};
  bool _focusDone = false;
  String? _bannerError;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _checkExpiredCountdowns();
      setState(() {});
    });
  }

  /// Once the list arrives, goes to the tab that holds the rally the player came for.
  void _applyFocus(WarOverview? overview) {
    final id = widget.focusRallyId;
    if (id == null || _focusDone || overview == null) return;
    _focusDone = true;
    if (overview.rallies.any((r) => r.id == id)) {
      setState(() => _tabIndex = 0);
    } else if (overview.history.any((r) => r.id == id)) {
      setState(() => _tabIndex = 2);
    } else {
      _notice(AppStrings.of(context).rallyNoLongerAvailable);
    }
  }

  void _notice(String text) {
    if (!mounted) return;
    setState(() => _bannerError = text);
  }

  bool _isFocused(RallyInfo r) => r.id == widget.focusRallyId;

  List<RallyInfo> _focusedFirst(List<RallyInfo> rallies) => [
        ...rallies.where(_isFocused),
        ...rallies.where((r) => !_isFocused(r)),
      ];

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Rule 7: Refresh ONCE when any countdown reaches zero (no repeated polling loop).
  void _checkExpiredCountdowns() {
    final cubit = context.read<WarCubit>();
    final overview = cubit.state.overview;
    if (overview == null || cubit.state.loading) return;
    final now = context.read<ServerClock>().now();

    var shouldRefresh = false;
    for (final r in overview.rallies) {
      final target = r.isGathering ? r.launchesAt : r.arrivesAt;
      if (target != null && !target.isAfter(now)) {
        final key = 'rally:${r.id}:${r.status}:${target.toIso8601String()}';
        if (_refreshedDeadlines.add(key)) {
          shouldRefresh = true;
        }
      }
    }
    for (final inc in overview.incomingAttacks) {
      final target = inc.countdownTarget;
      if (target != null && !target.isAfter(now)) {
        final key =
            'inc:${inc.kind}:${inc.marchId ?? inc.rallyId}:${target.toIso8601String()}';
        if (_refreshedDeadlines.add(key)) {
          shouldRefresh = true;
        }
      }
    }

    if (shouldRefresh) {
      cubit.load();
    }
  }

  Future<void> _onCancel(RallyInfo rally) async {
    final s = AppStrings.of(context);
    final sure = await confirmAction(
      context,
      title: s.rallyCancelButton,
      message: s.rallyCancelConfirm,
      confirmLabel: s.rallyCancelButton,
    );
    if (!sure || !mounted) return;
    setState(() => _bannerError = null);
    final ok = await context.read<WarCubit>().cancel(rally.id);
    if (!mounted || !ok) return;
    await context.read<CityCubit>().load();
  }

  Future<void> _onWithdraw(RallyInfo rally) async {
    final s = AppStrings.of(context);
    final sure = await confirmAction(
      context,
      title: s.rallyWithdrawButton,
      message: s.rallyWithdrawConfirm,
      confirmLabel: s.rallyWithdrawButton,
    );
    if (!sure || !mounted) return;
    setState(() => _bannerError = null);
    final ok = await context.read<WarCubit>().withdraw(rally.id);
    if (!mounted || !ok) return;
    await context.read<CityCubit>().load();
  }

  Future<void> _onKick(RallyInfo rally, RallyParticipantInfo p) async {
    final s = AppStrings.of(context);
    final sure = await confirmAction(
      context,
      title: s.rallyKickButton,
      message: s.rallyKickConfirm(p.cityName),
      confirmLabel: s.rallyKickButton,
    );
    if (!sure || !mounted) return;
    setState(() => _bannerError = null);
    await context.read<WarCubit>().kick(rally.id, p.id);
  }

  Future<void> _onJoin(RallyInfo rally) async {
    final joined = await showJoinRallySheet(context, rally: rally);
    if (joined && mounted) {
      await context.read<WarCubit>().load();
    }
  }

  String _targetDisplay(RallyInfo r, AppStrings s) {
    if (r.isBigRaiderCamp) {
      return '${s.bigRaiderCampName} (${s.level} ${r.targetLevel ?? 1})';
    }
    return r.targetLabel;
  }

  Widget _pinnedErrorBar() {
    final msg = _bannerError;
    if (msg == null || msg.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Container(
        key: const ValueKey('war_error_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xE63D1214),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE06D6D)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline,
                color: Color(0xFFFF9A90), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(
                  color: Color(0xFFFFD0CC),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => _bannerError = null),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close, color: Color(0xFFFF9A90), size: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = context.select((CityCubit c) => c.state.city);

    // Rule 9: Player without an alliance sees a clear message and Join Alliance button.
    if (city == null || city.alliance == null) {
      return Kit2Screen(
        title: s.warScreenTitle,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Kit2Card(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.warNoAllianceMessage,
                    key: const ValueKey('war_no_alliance_msg'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  GameButton(
                    key: const ValueKey('war_join_alliance_btn'),
                    label: s.warJoinAllianceButton,
                    variant: GameButtonVariant.gold,
                    onTap: () => showAllianceScreen(context, replace: true),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return BlocConsumer<WarCubit, WarState>(
      listenWhen: (a, b) =>
          b.overview != a.overview ||
          (b.actionError != null && b.actionError != a.actionError) ||
          (b.error != null && b.error != a.error),
      listener: (context, state) {
        _applyFocus(state.overview);
        final err = state.actionError;
        if (err != null) {
          _notice(s.error(err.code, network: err.isNetwork));
          context.read<WarCubit>().clearActionError();
        } else if (state.error != null && state.overview != null) {
          _notice(s.warRefreshFailed);
        }
      },
      builder: (context, state) {
        final overview = state.overview;

        return Kit2Screen(
          title: s.warScreenTitle,
          trailing: Kit2RoundButton(
            label: s.retry,
            size: 38,
            onTap: state.loading
                ? null
                : () {
                    setState(() => _bannerError = null);
                    context.read<WarCubit>().load();
                  },
            child:
                const Icon(Icons.refresh, size: 18, color: Kit2Colors.title),
          ),
          tabs: Kit2Tabs<int>(
            current: _tabIndex,
            items: [
              (
                value: 0,
                label: s.warTabRallies,
                count: overview?.rallies.length ?? 0,
              ),
              (
                value: 1,
                label: s.warTabDefense,
                count: overview?.incomingAttacks.length ?? 0,
              ),
              (value: 2, label: s.warTabHistory, count: 0),
            ],
            onChanged: (v) => setState(() => _tabIndex = v),
          ),
          body: state.loading && overview == null
              ? const Center(
                  child: CircularProgressIndicator(color: Kit2Colors.title),
                )
              : state.error != null && overview == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Kit2Card(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                s.error(
                                  state.error!.code,
                                  network: state.error!.isNetwork,
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppTheme.ivory,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 12),
                              GameButton(
                                key: const ValueKey('war_retry_btn'),
                                label: s.retry,
                                icon: Icons.refresh,
                                onTap: () => context.read<WarCubit>().load(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        _pinnedErrorBar(),
                        Expanded(
                          child: switch (_tabIndex) {
                            0 => _buildRalliesTab(
                                _focusedFirst(overview?.rallies ?? const []),
                                s,
                              ),
                            1 => _buildDefenseTab(
                                overview?.incomingAttacks ?? const [],
                                s,
                              ),
                            _ => _buildHistoryTab(
                                _focusedFirst(overview?.history ?? const []),
                                s,
                              ),
                          },
                        ),
                      ],
                    ),
        );
      },
    );
  }

  Widget _buildRalliesTab(List<RallyInfo> rallies, AppStrings s) {
    final now = context.read<ServerClock>().now();
    final fmt = NumberFormat.decimalPattern('en');

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        Kit2Banner(
          picture: GameArt.reportBanner('rally'),
          height: 86,
        ),
        if (rallies.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Kit2Empty(s.warEmptyRallies),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Column(
              children: [
                for (final r in rallies) ...[
                  _buildRallyCard(r, s, now, fmt),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildRallyCard(
    RallyInfo r,
    AppStrings s,
    DateTime now,
    NumberFormat fmt,
  ) {
    final targetTime = r.isGathering ? r.launchesAt : r.arrivesAt;
    final left = targetTime == null
        ? Duration.zero
        : targetTime.difference(now).isNegative
            ? Duration.zero
            : targetTime.difference(now);
    final focused = _isFocused(r);
    final targetArt = r.isBigRaiderCamp
        ? GameArt.mapTile('bandit_camp')
        : GameArt.castle;

    return Container(
      key: ValueKey('war_rally_card_${r.id}'),
      decoration: focused
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Kit2Colors.title, width: 2),
            )
          : null,
      child: Kit2Card(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: Leader -> Target + Countdown
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        flex: 2,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            r.leaderName,
                            maxLines: 1,
                            style: const TextStyle(
                              color: Kit2Colors.title,
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          Icons.arrow_forward,
                          size: 14,
                          color: Kit2Colors.line,
                        ),
                      ),
                      Flexible(
                        flex: 3,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            _targetDisplay(r, s),
                            maxLines: 1,
                            style: const TextStyle(
                              color: AppTheme.ivory,
                              fontWeight: FontWeight.w900,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Kit2Badge(s.formatClock(left), color: Kit2Colors.title),
              ],
            ),
            const SizedBox(height: 10),
            // Visual row: Leader portrait | troops progress bar | Target picture
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _PortraitSquare(
                  assetPath: GameArt.playerAvatar(
                    r.leaderCityId,
                    isMe: r.isLeader,
                  ),
                  size: 52,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Kit2Bar(
                        height: 8,
                        parts: [
                          (
                            r.maxTroops > 0
                                ? (r.currentTroops / r.maxTroops)
                                    .clamp(0.0, 1.0)
                                : 0.0,
                            Kit2Colors.mine,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          AppStrings.ltr(
                            '${fmt.format(r.currentTroops)} / ${fmt.format(r.maxTroops)}',
                          ),
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          Text(
                            '${s.rallyStatusLabel(r.status)} · ${AppStrings.coords(r.targetX, r.targetY)}',
                            style: const TextStyle(
                                color: AppTheme.sand, fontSize: 11.5),
                          ),
                          Text(
                            '${s.rallyParticipantsLabel}: ${AppStrings.ltr('${r.participantsCount}/${r.maxParticipants}')}',
                            style: const TextStyle(
                                color: AppTheme.sand, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _PortraitSquare(assetPath: targetArt, size: 52),
              ],
            ),
            if (r.needsMorePlayers) ...[
              const SizedBox(height: 8),
              Text(
                s.rallyMinParticipants(r.minParticipants),
                key: ValueKey('war_min_participants_${r.id}'),
                style: const TextStyle(
                  color: Color(0xFFFFB59E),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (r.participants.isNotEmpty) ...[
              const Divider(color: Color(0x33D9A441), height: 14),
              for (final p in r.participants)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      if (p.isLeader) ...[
                        const Icon(Icons.star,
                            size: 14, color: Kit2Colors.title),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          '${p.cityName} (${AppStrings.ltr(fmt.format(p.troopsCount))})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      if (p.canKick)
                        TextButton(
                          key: ValueKey('kick_participant_${p.id}'),
                          onPressed: () => _onKick(r, p),
                          style: TextButton.styleFrom(
                            foregroundColor: Kit2Colors.theirs,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                          ),
                          child: Text(
                            s.rallyKickButton,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
            if (r.canJoin || r.canWithdraw || r.canCancel) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  if (r.canJoin)
                    Expanded(
                      child: GameButton(
                        key: ValueKey('war_join_btn_${r.id}'),
                        label: s.rallyJoinButton,
                        variant: GameButtonVariant.green,
                        height: 40,
                        onTap: () => _onJoin(r),
                      ),
                    ),
                  if (r.canWithdraw) ...[
                    if (r.canJoin) const SizedBox(width: 8),
                    Expanded(
                      child: GameButton(
                        key: ValueKey('war_withdraw_btn_${r.id}'),
                        label: s.rallyWithdrawButton,
                        variant: GameButtonVariant.red,
                        height: 40,
                        onTap: () => _onWithdraw(r),
                      ),
                    ),
                  ],
                  if (r.canCancel) ...[
                    if (r.canJoin || r.canWithdraw) const SizedBox(width: 8),
                    Expanded(
                      child: GameButton(
                        key: ValueKey('war_cancel_btn_${r.id}'),
                        label: s.rallyCancelButton,
                        variant: GameButtonVariant.red,
                        height: 40,
                        onTap: () => _onCancel(r),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDefenseTab(List<IncomingAttackInfo> incoming, AppStrings s) {
    if (incoming.isEmpty) {
      return Kit2Empty(s.warEmptyDefense);
    }

    final now = context.read<ServerClock>().now();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      itemCount: incoming.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final inc = incoming[i];
        final targetTime = inc.countdownTarget;
        final left = targetTime == null
            ? Duration.zero
            : targetTime.difference(now).isNegative
                ? Duration.zero
                : targetTime.difference(now);

        return Kit2Card(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const _PortraitSquare(
                assetPath: GameArt.castle,
                size: 50,
                borderColor: Kit2Colors.theirs,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${inc.isRally ? s.warIncomingRally : s.warIncomingSolo}: ${inc.attackerName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Kit2Colors.theirs,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Kit2Badge(s.formatClock(left),
                            color: Kit2Colors.title),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${s.warTargetLabel}: ${inc.targetCityName} ${AppStrings.coords(inc.targetX, inc.targetY)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppTheme.ivory, fontSize: 12.5),
                    ),
                    if (inc.canReinforce) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: GameButton(
                          key: ValueKey('war_reinforce_btn_${inc.targetCityId}'),
                          label: s.reinforceSendButton,
                          variant: GameButtonVariant.gold,
                          height: 36,
                          onTap: () => showSendReinforcementSheet(
                            context,
                            targetCityId: inc.targetCityId,
                            targetCityName: inc.targetCityName,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHistoryTab(List<RallyInfo> history, AppStrings s) {
    if (history.isEmpty) {
      return Kit2Empty(s.warEmptyHistory);
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      itemCount: history.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final r = history[i];
        // Rule 6: Show winner for all alliance members; show translated cancel_reason when cancelled;
        // show View Report button ONLY when hasReportMail == true.
        final outcomeText = r.status == 'cancelled'
            ? s.rallyCancelReasonLabel(r.cancelReason)
            : r.winner != null
                ? s.rallyWinnerLabel(r.winner!)
                : s.rallyCancelReasonLabel(r.cancelReason);
        final focused = _isFocused(r);

        return Container(
          key: ValueKey('war_rally_card_${r.id}'),
          decoration: focused
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Kit2Colors.title, width: 2),
                )
              : null,
          child: Kit2Card(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              r.leaderName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Kit2Colors.title,
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4),
                            child: Icon(
                              Icons.arrow_forward,
                              size: 14,
                              color: Kit2Colors.line,
                            ),
                          ),
                          Flexible(
                            flex: 2,
                            child: Text(
                              _targetDisplay(r, s),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Kit2Chip(
                      outcomeText,
                      good: r.status == 'cancelled'
                          ? false
                          : (r.winner == 'attacker' ? true : false),
                    ),
                  ],
                ),
                if (r.hasReportMail) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: GameButton(
                      key: ValueKey('war_history_report_btn_${r.id}'),
                      label: s.warViewReportButton,
                      variant: GameButtonVariant.gold,
                      height: 36,
                      onTap: () => showMailScreen(
                        context,
                        battleReportId: r.battleReportId,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PortraitSquare extends StatelessWidget {
  const _PortraitSquare({
    required this.assetPath,
    required this.size,
    this.borderColor = Kit2Colors.line,
  });

  final String assetPath;
  final double size;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF132238),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7.5),
          child: GameAssetImage(
            assetPath: assetPath,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            decodeWidth: size * 2,
            fallback: const Icon(Icons.shield, color: Kit2Colors.title),
          ),
        ),
      );
}
