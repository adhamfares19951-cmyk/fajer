import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/reward.dart';
import 'reward_dialog.dart';
import 'troop_count_field.dart';

Future<void> showInventoryScreen(BuildContext context) {
  final cubit = context.read<CityCubit>()..clearActionError();
  return Navigator.of(context).push(
    gamePageRoute<void>(
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const InventoryScreen()),
    ),
  );
}

class _RunningTimerOption {
  const _RunningTimerOption({
    required this.actionId,
    required this.type,
    required this.label,
    required this.finishesAt,
  });

  final int actionId;
  final String type;
  final String label;
  final DateTime finishesAt;
}

/// Consumable item bag screen (حقيبة الأغراض) — Batch 18.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  static const _categoryOrder = ['speedup', 'resource_chest', 'shield'];

  List<BagItem> _items = const [];
  bool _loading = true;
  bool _using = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await context.read<CityCubit>().fetchInventory();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  List<_RunningTimerOption> _runningTimers(City? city, AppStrings s) {
    if (city == null) return const [];
    final out = <_RunningTimerOption>[];
    for (final a in city.actions) {
      out.add(_RunningTimerOption(
        actionId: a.id,
        type: 'building',
        label: '${s.building(a.buildingType)} · ${s.level} ${a.toLevel}',
        finishesAt: a.finishesAt,
      ));
    }
    for (final a in city.research.actions) {
      out.add(_RunningTimerOption(
        actionId: a.id,
        type: 'research',
        label: '${s.tech(a.techKey)} · ${s.level} ${a.toLevel}',
        finishesAt: a.finishesAt,
      ));
    }
    for (final a in city.army.trainActions) {
      out.add(_RunningTimerOption(
        actionId: a.id,
        type: a.type,
        label: '${s.troop(a.troopType)} T${a.tier} ×${formatCount(a.count)}',
        finishesAt: a.finishesAt,
      ));
    }
    for (final a in city.army.healActions) {
      out.add(_RunningTimerOption(
        actionId: a.id,
        type: a.type,
        label: '${s.troop(a.troopType)} T${a.tier} ×${formatCount(a.count)}',
        finishesAt: a.finishesAt,
      ));
    }
    return out;
  }

  String _itemDisplayName(AppStrings s, BagItem item, String lang) {
    final raw = item.localizedName(lang);
    return raw == item.itemKey ? s.itemName(item.itemKey) : raw;
  }

  Future<void> _onUseTap(BuildContext context, BagItem item) async {
    if (_using) return;
    final s = AppStrings.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final cubit = context.read<CityCubit>();
    final city = cubit.state.city;
    final now = cubit.state.now ?? DateTime.now().toUtc();

    Map<String, dynamic>? target;

    if (item.category == 'speedup') {
      final timers = _runningTimers(city, s);
      if (timers.isEmpty) {
        _say(s.bagNoRunningTimers);
        return;
      }
      final picked = await showDialog<_RunningTimerOption>(
        context: context,
        builder: (dialogContext) => GameDialog(
          title: s.bagPickTimer,
          actions: [
            GameButton(
              label: s.cancel,
              onTap: () => Navigator.of(dialogContext).pop(),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final t in timers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GameButton(
                    label:
                        '${t.label} (${s.formatClock(t.finishesAt.difference(now).isNegative ? Duration.zero : t.finishesAt.difference(now))})',
                    variant: GameButtonVariant.green,
                    height: 40,
                    onTap: () => Navigator.of(dialogContext).pop(t),
                  ),
                ),
            ],
          ),
        ),
      );
      if (picked == null || !mounted) return;
      target = {'action_id': picked.actionId, 'type': picked.type};
    } else if (item.category == 'resource_chest') {
      final ok = await confirmAction(
        context,
        title: _itemDisplayName(s, item, lang),
        message: s.bagConfirmChest,
        confirmLabel: s.bagUse,
      );
      if (!ok || !mounted) return;
    } else if (item.category == 'shield') {
      final ok = await confirmAction(
        context,
        title: _itemDisplayName(s, item, lang),
        message: s.bagConfirmShield,
        confirmLabel: s.bagUse,
      );
      if (!ok || !mounted) return;
    }

    setState(() => _using = true);
    final res = await cubit.useItem(itemKey: item.itemKey, target: target);
    if (!mounted) return;
    setState(() {
      _using = false;
      if (res.items != null) {
        _items = res.items!;
      }
    });

    if (res.errorCode != null) {
      _say(s.error(res.errorCode!));
      return;
    }

    if (item.category == 'resource_chest') {
      final raw = (res.usedItem?['reward'] as Map?)?['resources'] as Map?;
      final lines = <RewardLine>[
        if (raw != null)
          for (final e in raw.entries)
            RewardLine(
              RewardKind.resource,
              (e.value as num).toInt(),
              key: e.key.toString(),
            ),
      ];
      if (lines.isNotEmpty && context.mounted) {
        await showRewardDialog(context, Reward(lines));
      }
    } else if (item.category == 'speedup') {
      _say(s.bagUsedSpeedup);
    } else if (item.category == 'shield') {
      _say(s.bagUsedShield);
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  IconData _categoryIcon(String category) => switch (category) {
        'speedup' => Icons.fast_forward_rounded,
        'resource_chest' => Icons.inventory_2_outlined,
        'shield' => Icons.shield_outlined,
        _ => Icons.category_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final lang = Localizations.localeOf(context).languageCode;

    final grouped = <String, List<BagItem>>{
      for (final cat in _categoryOrder) cat: [],
    };
    for (final item in _items) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }

    return GameScreenScaffold(
      bgKey: 'emir',
      scrimOpacity: 0.5,
      useSafeArea: false,
      appBar: AppBar(
        backgroundColor: AppTheme.panel,
        foregroundColor: AppTheme.ivory,
        titleSpacing: 0,
        centerTitle: true,
        title: GameTitleRibbon(title: s.bagTitle),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _items.isEmpty
              ? Center(
                  child: GamePanel.card(
                    margin: const EdgeInsets.all(20),
                    child: Text(
                      s.bagEmpty,
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 15),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 14, 28),
                  children: [
                    for (final entry in grouped.entries)
                      if (entry.value.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GamePanel.card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Icon(_categoryIcon(entry.key),
                                        size: 20, color: AppTheme.gold),
                                    const SizedBox(width: 8),
                                    Text(
                                      s.bagCategory(entry.key),
                                      style: const TextStyle(
                                        color: AppTheme.gold,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                for (final item in entry.value)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        ItemArtIcon(
                                          itemKey: item.itemKey,
                                          size: 46,
                                          fallbackIcon:
                                              _categoryIcon(item.category),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _itemDisplayName(s, item, lang),
                                                style: const TextStyle(
                                                  color: AppTheme.ivory,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                AppStrings.ltr(
                                                    '×${s.exactAmount(item.quantity)}'),
                                                style: const TextStyle(
                                                  color: Color(0xFFF3CF7A),
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        GameButton(
                                          label: s.bagUse,
                                          variant: GameButtonVariant.green,
                                          height: 36,
                                          busy: _using,
                                          onTap: _using
                                              ? null
                                              : () => _onUseTap(context, item),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
    );
  }
}
