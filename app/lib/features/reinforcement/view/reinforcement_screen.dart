import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../city/bloc/city_cubit.dart';
import '../bloc/reinforcement_cubit.dart';
import '../data/reinforcement_models.dart';
import '../data/reinforcement_repository.dart';

Future<void> showReinforcementScreen(
  BuildContext context, {
  ReinforcementRepository? repository,
}) {
  final cityCubit = context.read<CityCubit>();
  final repo = repository ?? context.read<ReinforcementRepository>();
  return Navigator.of(context).push(
    gamePageRoute<void>(
      builder: (_) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: cityCubit),
          BlocProvider(create: (_) => ReinforcementCubit(repo)..load()),
        ],
        child: const ReinforcementScreen(),
      ),
    ),
  );
}

/// Embassy screen for managing ally reinforcements (تعزيز حليف): garrisoned, incoming, outgoing.
class ReinforcementScreen extends StatefulWidget {
  const ReinforcementScreen({super.key});

  @override
  State<ReinforcementScreen> createState() => _ReinforcementScreenState();
}

class _ReinforcementScreenState extends State<ReinforcementScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _withdraw(BuildContext context, ReinforcementMarch march) async {
    final s = AppStrings.of(context);
    final sure = await confirmAction(
      context,
      title: s.reinforceWithdraw,
      message: s.reinforceWithdrawConfirm,
      confirmLabel: s.reinforceWithdraw,
    );
    if (!sure || !context.mounted) return;
    final ok = await context.read<ReinforcementCubit>().withdraw(march.id);
    if (!context.mounted) return;
    if (ok) {
      await context.read<CityCubit>().load();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.reinforceWithdrawn)));
    }
  }

  Future<void> _sendBack(BuildContext context, ReinforcementMarch march) async {
    final s = AppStrings.of(context);
    final sure = await confirmAction(
      context,
      title: s.reinforceSendBack,
      message: s.reinforceSendBackConfirm,
      confirmLabel: s.reinforceSendBack,
    );
    if (!sure || !context.mounted) return;
    final ok = await context.read<ReinforcementCubit>().sendBack(march.id);
    if (!context.mounted) return;
    if (ok) {
      await context.read<CityCubit>().load();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.reinforceSentBack)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocConsumer<ReinforcementCubit, ReinforcementState>(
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
          context.read<ReinforcementCubit>().clearActionError();
        }
      },
      builder: (context, state) {
        final overview = state.overview;
        final fmt = NumberFormat.decimalPattern('en');

        return GameScreenScaffold(
          bgKey: 'alliance',
          scrimOpacity: 0.45,
          useSafeArea: false,
          appBar: AppBar(
            backgroundColor: AppTheme.panel,
            foregroundColor: AppTheme.ivory,
            titleSpacing: 0,
            centerTitle: true,
            title: GameTitleRibbon(title: s.reinforceTitle),
            actions: [
              IconButton(
                tooltip: s.retry,
                icon: const Icon(Icons.refresh),
                onPressed: state.loading
                    ? null
                    : () => context.read<ReinforcementCubit>().load(),
              ),
            ],
            bottom: TabBar(
              controller: _tabs,
              indicatorColor: AppTheme.gold,
              labelColor: AppTheme.gold,
              unselectedLabelColor: AppTheme.sand,
              tabs: [
                Tab(text: s.reinforceTabGarrisoned),
                Tab(text: s.reinforceTabIncoming),
                Tab(text: s.reinforceTabOutgoing),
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
                              key: const ValueKey('reinforce_retry_btn'),
                              label: s.retry,
                              icon: Icons.refresh,
                              onTap: () =>
                                  context.read<ReinforcementCubit>().load(),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        if (overview != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsetsDirectional.fromSTEB(
                                14, 10, 14, 10),
                            color: const Color(0xCC11202F),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '${s.building('embassy')} (${s.level} ${overview.embassyLevel})',
                                      style: const TextStyle(
                                        color: AppTheme.gold,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      AppStrings.ltr(
                                        '${fmt.format(overview.usedCapacity)} / ${fmt.format(overview.capacity)}',
                                      ),
                                      style: const TextStyle(
                                        color: AppTheme.ivory,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    minHeight: 7,
                                    value: overview.capacity > 0
                                        ? (overview.usedCapacity /
                                                overview.capacity)
                                            .clamp(0.0, 1.0)
                                        : 0.0,
                                    backgroundColor: const Color(0xFF1F3245),
                                    valueColor: const AlwaysStoppedAnimation(
                                      AppTheme.gold,
                                    ),
                                  ),
                                ),
                                if (overview.embassyLevel == 0) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    s.reinforceBuildEmbassyHint,
                                    style: const TextStyle(
                                      color: Color(0xFFFFB085),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        Expanded(
                          child: TabBarView(
                            controller: _tabs,
                            children: [
                              _ReinforcementList(
                                items: overview?.garrisoned ?? const [],
                                emptyText: s.reinforceEmptyGarrisoned,
                                busy: state.acting,
                                actionLabel: s.reinforceSendBack,
                                actionVariant: GameButtonVariant.red,
                                onAction: (m) => _sendBack(context, m),
                              ),
                              _ReinforcementList(
                                items: overview?.incoming ?? const [],
                                emptyText: s.reinforceEmptyIncoming,
                                busy: state.acting,
                              ),
                              _ReinforcementList(
                                items: overview?.outgoing ?? const [],
                                emptyText: s.reinforceEmptyOutgoing,
                                busy: state.acting,
                                actionLabel: s.reinforceWithdraw,
                                actionVariant: GameButtonVariant.gold,
                                canAct: (m) => !m.isReturning,
                                onAction: (m) => _withdraw(context, m),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
        );
      },
    );
  }
}

class _ReinforcementList extends StatelessWidget {
  const _ReinforcementList({
    required this.items,
    required this.emptyText,
    required this.busy,
    this.actionLabel,
    this.actionVariant = GameButtonVariant.gold,
    this.canAct,
    this.onAction,
  });

  final List<ReinforcementMarch> items;
  final String emptyText;
  final bool busy;
  final String? actionLabel;
  final GameButtonVariant actionVariant;
  final bool Function(ReinforcementMarch)? canAct;
  final void Function(ReinforcementMarch)? onAction;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final fmt = NumberFormat.decimalPattern('en');

    if (items.isEmpty) {
      return Center(
        child: GamePanel.card(
          margin: const EdgeInsets.all(20),
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand, fontSize: 14),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 16),
      itemCount: items.length,
      itemBuilder: (_, index) {
        final m = items[index];
        final cityLabel = m.direction == 'outgoing'
            ? (m.targetCityName ?? '(${m.toX},${m.toY})')
            : (m.fromCityName ?? '(${m.fromX},${m.fromY})');
        final showAction =
            actionLabel != null && onAction != null && (canAct?.call(m) ?? true);

        return GameListCard(
          margin: const EdgeInsets.only(bottom: 10),
          leading: CircleAvatar(
            backgroundColor: const Color(0xFF1F3347),
            child: Icon(
              m.isReturning
                  ? Icons.keyboard_return
                  : (m.isGarrisoned ? Icons.shield : Icons.directions_run),
              color: m.isReturning
                  ? const Color(0xFF6BC47D)
                  : AppTheme.gold,
              size: 20,
            ),
          ),
          title: Text(
            cityLabel,
            style: const TextStyle(
              color: AppTheme.ivory,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.totalTroops}: ${fmt.format(m.troopsCount)} · ${s.marchStatus(m.status)}',
                style: const TextStyle(color: AppTheme.sand, fontSize: 12),
              ),
              if (m.woundedCount > 0)
                Text(
                  '${s.woundedLabel}: ${fmt.format(m.woundedCount)}',
                  style: const TextStyle(
                    color: Color(0xFFFFB085),
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
          trailing: showAction
              ? GameButton(
                  key: ValueKey('reinforce_action_${m.id}'),
                  label: actionLabel!,
                  variant: actionVariant,
                  height: 36,
                  busy: busy,
                  onTap: busy ? null : () => onAction!(m),
                )
              : null,
        );
      },
    );
  }
}
