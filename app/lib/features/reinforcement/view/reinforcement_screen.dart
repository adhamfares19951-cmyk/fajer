import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../../city/bloc/city_cubit.dart';
import '../../city/view/army_sheet.dart';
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

/// Embassy screen for managing ally reinforcements (Screen 18): garrisoned, incoming, outgoing.
class ReinforcementScreen extends StatefulWidget {
  const ReinforcementScreen({super.key});

  @override
  State<ReinforcementScreen> createState() => _ReinforcementScreenState();
}

class _ReinforcementScreenState extends State<ReinforcementScreen> {
  int _tabIndex = 0;
  String? _bannerError;

  Future<void> _withdraw(BuildContext context, ReinforcementMarch march) async {
    final s = AppStrings.of(context);
    final sure = await confirmAction(
      context,
      title: s.reinforceWithdraw,
      message: s.reinforceWithdrawConfirm,
      confirmLabel: s.reinforceWithdraw,
    );
    if (!sure || !context.mounted) return;
    setState(() => _bannerError = null);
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
    setState(() => _bannerError = null);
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

  Widget _pinnedErrorBar() {
    final msg = _bannerError;
    if (msg == null || msg.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Container(
        key: const ValueKey('reinforce_error_banner'),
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

    return BlocConsumer<ReinforcementCubit, ReinforcementState>(
      listenWhen: (a, b) =>
          b.actionError != null && b.actionError != a.actionError,
      listener: (context, state) {
        final err = state.actionError;
        if (err != null) {
          setState(
              () => _bannerError = s.error(err.code, network: err.isNetwork));
          context.read<ReinforcementCubit>().clearActionError();
        }
      },
      builder: (context, state) {
        final overview = state.overview;
        final fmt = NumberFormat.decimalPattern('en');

        return Kit2Screen(
          title: s.reinforceTitle,
          trailing: Kit2RoundButton(
            label: s.retry,
            size: 38,
            onTap: state.loading
                ? null
                : () {
                    setState(() => _bannerError = null);
                    context.read<ReinforcementCubit>().load();
                  },
            child:
                const Icon(Icons.refresh, size: 18, color: Kit2Colors.title),
          ),
          tabs: Kit2Tabs<int>(
            current: _tabIndex,
            items: [
              (
                value: 0,
                label: s.reinforceTabGarrisoned,
                count: overview?.garrisoned.length ?? 0,
              ),
              (
                value: 1,
                label: s.reinforceTabIncoming,
                count: overview?.incoming.length ?? 0,
              ),
              (
                value: 2,
                label: s.reinforceTabOutgoing,
                count: overview?.outgoing.length ?? 0,
              ),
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
                                key: const ValueKey('reinforce_retry_btn'),
                                label: s.retry,
                                icon: Icons.refresh,
                                onTap: () =>
                                    context.read<ReinforcementCubit>().load(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        if (overview != null)
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 92),
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: GameAssetImage(
                                    assetPath: GameArt.reportBanner('defense'),
                                    fit: BoxFit.cover,
                                    decodeWidth:
                                        MediaQuery.sizeOf(context).width,
                                    fallback: const ColoredBox(
                                        color: Color(0xFF1B2A42)),
                                  ),
                                ),
                                const Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0x440B1526),
                                          Color(0xEB0B1526),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsetsDirectional.fromSTEB(
                                          14, 18, 14, 10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${s.building('embassy')} (${s.level} ${overview.embassyLevel})',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Kit2Colors.title,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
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
                                      Kit2Bar(
                                        height: 8,
                                        parts: [
                                          (
                                            overview.capacity > 0
                                                ? (overview.usedCapacity /
                                                        overview.capacity)
                                                    .clamp(0.0, 1.0)
                                                : 0.0,
                                            Kit2Colors.line,
                                          ),
                                        ],
                                      ),
                                      if (overview.embassyLevel == 0) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          s.reinforceBuildEmbassyHint,
                                          style: const TextStyle(
                                            color: Color(0xFFFFB085),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        _pinnedErrorBar(),
                        Expanded(
                          child: switch (_tabIndex) {
                            0 => _ReinforcementList(
                                items: overview?.garrisoned ?? const [],
                                emptyText: s.reinforceEmptyGarrisoned,
                                busy: state.acting,
                                actionLabel: s.reinforceSendBack,
                                actionVariant: GameButtonVariant.red,
                                onAction: (m) => _sendBack(context, m),
                              ),
                            1 => _ReinforcementList(
                                items: overview?.incoming ?? const [],
                                emptyText: s.reinforceEmptyIncoming,
                                busy: state.acting,
                              ),
                            _ => _ReinforcementList(
                                items: overview?.outgoing ?? const [],
                                emptyText: s.reinforceEmptyOutgoing,
                                busy: state.acting,
                                actionLabel: s.reinforceWithdraw,
                                actionVariant: GameButtonVariant.gold,
                                canAct: (m) => !m.isReturning,
                                onAction: (m) => _withdraw(context, m),
                              ),
                          },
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
      return Kit2Empty(emptyText);
    }

    return ListView.separated(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final m = items[index];
        final cityLabel = m.direction == 'outgoing'
            ? (m.targetCityName ?? AppStrings.coords(m.toX, m.toY))
            : (m.fromCityName ?? AppStrings.coords(m.fromX, m.fromY));
        final avatarCityId =
            m.direction == 'outgoing' ? m.targetCityId : m.fromCityId;
        final showAction =
            actionLabel != null && onAction != null && (canAct?.call(m) ?? true);

        return Kit2Card(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: GameAssetImage(
                        assetPath: GameArt.playerAvatar(avatarCityId),
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        decodeWidth: 88,
                        fallback: Icon(
                          m.isReturning
                              ? Icons.keyboard_return
                              : (m.isGarrisoned
                                  ? Icons.shield
                                  : Icons.directions_run),
                          color: Kit2Colors.title,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          cityLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Kit2Colors.title,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${s.totalTroops}: ${fmt.format(m.troopsCount)} · ${s.marchStatus(m.status)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppTheme.ivory, fontSize: 12),
                        ),
                        if (m.woundedCount > 0)
                          Text(
                            '${s.woundedLabel}: ${fmt.format(m.woundedCount)}',
                            style: const TextStyle(
                              color: Kit2Colors.wounded,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (showAction) ...[
                    const SizedBox(width: 8),
                    GameButton(
                      key: ValueKey('reinforce_action_${m.id}'),
                      label: actionLabel!,
                      variant: actionVariant,
                      height: 36,
                      busy: busy,
                      onTap: busy ? null : () => onAction!(m),
                    ),
                  ],
                ],
              ),
              if (m.troops.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final stack in m.troops)
                      SizedBox(
                        width: 58,
                        height: 58,
                        child: ItemTile(
                          picture: GameArt.troopTier(stack.type, stack.tier),
                          name: s.troop(stack.type),
                          rarity: GameArt.gradeRarity(stack.tier),
                          cornerBadge: '${stack.tier}',
                          cornerBadgeSemantic: '${s.tier} ${stack.tier}',
                          bottom: fmt.format(stack.count),
                          fallbackIcon: troopIcon(stack.type),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
