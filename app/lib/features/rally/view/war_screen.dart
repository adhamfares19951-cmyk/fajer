import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/clock/server_clock.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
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

/// Alliance War screen (3 tabs: Active Rallies, Defense / Incoming Attacks, History).
class WarScreen extends StatefulWidget {
  const WarScreen({super.key, this.focusRallyId});

  /// The rally a chat notice points at: shown first and highlighted, wherever it is now.
  final int? focusRallyId;

  @override
  State<WarScreen> createState() => _WarScreenState();
}

class _WarScreenState extends State<WarScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Timer? _ticker;
  final Set<String> _refreshedDeadlines = <String>{};
  bool _focusDone = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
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
      _tabs.index = 0;
    } else if (overview.history.any((r) => r.id == id)) {
      _tabs.index = 2;
    } else {
      _notice(AppStrings.of(context).rallyNoLongerAvailable);
    }
  }

  void _notice(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: const Color(0xFFB33A2E),
    ));

  bool _isFocused(RallyInfo r) => r.id == widget.focusRallyId;

  List<RallyInfo> _focusedFirst(List<RallyInfo> rallies) => [
        ...rallies.where(_isFocused),
        ...rallies.where((r) => !_isFocused(r)),
      ];

  @override
  void dispose() {
    _ticker?.cancel();
    _tabs.dispose();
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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = context.select((CityCubit c) => c.state.city);

    // Rule 9: Player without an alliance sees a clear message and Join Alliance button.
    if (city == null || city.alliance == null) {
      return GameScreenScaffold(
        bgKey: 'alliance',
        scrimOpacity: 0.45,
        useSafeArea: false,
        appBar: AppBar(
          backgroundColor: AppTheme.panel,
          foregroundColor: AppTheme.ivory,
          titleSpacing: 0,
          centerTitle: true,
          title: GameTitleRibbon(title: s.warScreenTitle),
        ),
        body: Center(
          child: GamePanel.card(
            margin: const EdgeInsets.all(20),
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
          // The list on screen is still the last good one.
          _notice(s.warRefreshFailed);
        }
      },
      builder: (context, state) {
        final overview = state.overview;

        return GameScreenScaffold(
          bgKey: 'alliance',
          scrimOpacity: 0.45,
          useSafeArea: false,
          appBar: AppBar(
            backgroundColor: AppTheme.panel,
            foregroundColor: AppTheme.ivory,
            titleSpacing: 0,
            centerTitle: true,
            title: GameTitleRibbon(title: s.warScreenTitle),
            actions: [
              IconButton(
                tooltip: s.retry,
                icon: const Icon(Icons.refresh),
                onPressed: state.loading
                    ? null
                    : () => context.read<WarCubit>().load(),
              ),
            ],
            bottom: TabBar(
              controller: _tabs,
              indicatorColor: AppTheme.gold,
              labelColor: AppTheme.gold,
              unselectedLabelColor: AppTheme.sand,
              tabs: [
                Tab(text: s.warTabRallies),
                Tab(text: s.warTabDefense),
                Tab(text: s.warTabHistory),
              ],
            ),
          ),
          body: state.loading && overview == null
              ? const Center(
                  child: CircularProgressIndicator(color: AppTheme.gold),
                )
              : state.error != null && overview == null
                  ? Center(
                      child: GamePanel.card(
                        margin: const EdgeInsets.all(20),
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
                    )
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        _buildRalliesTab(
                            _focusedFirst(overview?.rallies ?? const []), s),
                        _buildDefenseTab(
                            overview?.incomingAttacks ?? const [], s),
                        _buildHistoryTab(
                            _focusedFirst(overview?.history ?? const []), s),
                      ],
                    ),
        );
      },
    );
  }

  Widget _buildRalliesTab(List<RallyInfo> rallies, AppStrings s) {
    if (rallies.isEmpty) {
      return Center(
        child: Text(
          s.warEmptyRallies,
          style: const TextStyle(color: AppTheme.sand, fontSize: 14),
        ),
      );
    }

    final now = context.read<ServerClock>().now();
    final fmt = NumberFormat.decimalPattern('en');

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: rallies.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final r = rallies[i];
        final targetTime = r.isGathering ? r.launchesAt : r.arrivesAt;
        final left = targetTime == null
            ? Duration.zero
            : targetTime.difference(now).isNegative
                ? Duration.zero
                : targetTime.difference(now);

        return GamePanel.card(
          key: ValueKey('war_rally_card_${r.id}'),
          highlight: _isFocused(r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${r.leaderName} ${s.arrow} ${_targetDisplay(r, s)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    left.inHours < 24
                        ? AppStrings.ltr(s.formatDuration(left))
                        : s.formatDuration(left),
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    '${s.rallyStatusLabel(r.status)} · ${AppStrings.ltr('(${r.targetX}, ${r.targetY})')}',
                    style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                  ),
                  Text(
                    '${s.rallyParticipantsLabel}: ${AppStrings.ltr('${r.participantsCount}/${r.maxParticipants}')}',
                    style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                  ),
                  Text(
                    AppStrings.ltr(
                      '${fmt.format(r.currentTroops)} / ${fmt.format(r.maxTroops)}',
                    ),
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: r.maxTroops > 0
                      ? (r.currentTroops / r.maxTroops).clamp(0.0, 1.0)
                      : 0.0,
                  backgroundColor: const Color(0xFF1F3245),
                  valueColor: const AlwaysStoppedAnimation(AppTheme.gold),
                ),
              ),
              const SizedBox(height: 8),
              if (r.needsMorePlayers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    s.rallyMinParticipants(r.minParticipants),
                    key: ValueKey('war_min_participants_${r.id}'),
                    style: const TextStyle(
                      color: Color(0xFFFFB59E),
                      fontSize: 12,
                    ),
                  ),
                ),
              for (final p in r.participants)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${p.isLeader ? '★ ' : ''}${p.cityName} (${AppStrings.ltr(fmt.format(p.troopsCount))})',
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
                            foregroundColor: const Color(0xFFFF8E80),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                          ),
                          child: Text(
                            s.rallyKickButton,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (r.canJoin)
                    GameButton(
                      key: ValueKey('war_join_btn_${r.id}'),
                      label: s.rallyJoinButton,
                      variant: GameButtonVariant.green,
                      onTap: () => _onJoin(r),
                    ),
                  if (r.canWithdraw)
                    GameButton(
                      key: ValueKey('war_withdraw_btn_${r.id}'),
                      label: s.rallyWithdrawButton,
                      variant: GameButtonVariant.red,
                      onTap: () => _onWithdraw(r),
                    ),
                  if (r.canCancel)
                    GameButton(
                      key: ValueKey('war_cancel_btn_${r.id}'),
                      label: s.rallyCancelButton,
                      variant: GameButtonVariant.red,
                      onTap: () => _onCancel(r),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDefenseTab(List<IncomingAttackInfo> incoming, AppStrings s) {
    if (incoming.isEmpty) {
      return Center(
        child: Text(
          s.warEmptyDefense,
          style: const TextStyle(color: AppTheme.sand, fontSize: 14),
        ),
      );
    }

    final now = context.read<ServerClock>().now();
    return ListView.separated(
      padding: const EdgeInsets.all(12),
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

        return GamePanel.card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${inc.isRally ? s.warIncomingRally : s.warIncomingSolo}: ${inc.attackerName}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFFF8E80),
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    left.inHours < 24
                        ? AppStrings.ltr(s.formatDuration(left))
                        : s.formatDuration(left),
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${s.warTargetLabel}: ${inc.targetCityName} ${AppStrings.ltr('(${inc.targetX}, ${inc.targetY})')}',
                style: const TextStyle(color: AppTheme.sand, fontSize: 12.5),
              ),
              if (inc.canReinforce) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: GameButton(
                    key: ValueKey('war_reinforce_btn_${inc.targetCityId}'),
                    label: s.reinforceSendButton,
                    variant: GameButtonVariant.gold,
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
        );
      },
    );
  }

  Widget _buildHistoryTab(List<RallyInfo> history, AppStrings s) {
    if (history.isEmpty) {
      return Center(
        child: Text(
          s.warEmptyHistory,
          style: const TextStyle(color: AppTheme.sand, fontSize: 14),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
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

        return GamePanel.card(
          key: ValueKey('war_rally_card_${r.id}'),
          highlight: _isFocused(r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${r.leaderName} ${s.arrow} ${_targetDisplay(r, s)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.gold,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    outcomeText,
                    style: TextStyle(
                      color: r.winner == 'attacker'
                          ? const Color(0xFF7BD389)
                          : const Color(0xFFFFB085),
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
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
                    onTap: () => showMailScreen(
                      context,
                      battleReportId: r.battleReportId,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
