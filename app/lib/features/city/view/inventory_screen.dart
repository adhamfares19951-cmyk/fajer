import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_polish.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/reward.dart';
import 'reconnect_reload.dart';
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

class _InventoryScreenState extends State<InventoryScreen>
    with ReconnectReload {
  @override
  void reloadAfterReconnect() {
    _load();
  }

  static const _categoryOrder = [
    'resource_chest',
    'speedup',
    'shield',
    'hero_book',
  ];

  List<BagItem> _items = const [];
  bool _loading = true;
  bool _using = false;

  /// Category shown, or null for everything.
  String? _tab;
  String? _selectedKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await context.read<CityCubit>().fetchInventory();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.of(e);
        _loading = false;
      });
    }
  }

  /// Why the bag could not be loaded.
  ApiException? _error;

  List<_RunningTimerOption> _runningTimers(City? city, AppStrings s) {
    if (city == null) return const [];
    final out = <_RunningTimerOption>[];
    for (final a in city.actions) {
      out.add(_RunningTimerOption(
        actionId: a.id,
        type: a.type, // the server's own name: upgrade or demolish
        label: a.isDemolish
            ? '${s.demolishing}: ${s.building(a.buildingType)}'
            : '${s.building(a.buildingType)} · ${s.level} ${a.toLevel}',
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
    for (final a in city.army.upgradeActions) {
      out.add(_RunningTimerOption(
        actionId: a.id,
        type: a.type,
        label: '${s.bagTroopUpgrade}: ${s.troop(a.troopType)} '
            '${AppStrings.ltr('T${a.fromTier ?? 1} → T${a.toTier ?? a.tier}')} '
            '×${formatCount(a.count)}',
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
        builder: (dialogContext) => Kit2Dialog(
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
        'hero_book' => Icons.menu_book,
        _ => Icons.category_outlined,
      };

  static const _columns = 4;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final gold = context.select((CityCubit c) => c.state.city?.gold);
    // Categories this version has no tab for still show under "all".
    final items = [
      for (final category in _categoryOrder)
        ..._items.where((i) => i.category == category),
      ..._items.where((i) => !_categoryOrder.contains(i.category)),
    ].where((i) => _tab == null || i.category == _tab).toList();

    return Kit2Screen(
      title: s.bagTitle,
      trailing: gold == null ? null : Kit2GoldBalance(gold: gold),
      tabs: Kit2Tabs<String?>(
        current: _tab,
        onChanged: (t) => setState(() => _tab = t),
        items: [
          (value: null, label: s.get('bag_tab_all'), count: 0),
          for (final category in _categoryOrder)
            (value: category, label: s.get('bag_tab_$category'), count: 0),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : items.isEmpty
                  ? Kit2Empty(s.bagEmpty)
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                      itemCount: (items.length + _columns - 1) ~/ _columns,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, row) {
                        final inRow =
                            items.skip(row * _columns).take(_columns).toList();
                        final open = inRow
                            .where((i) => i.itemKey == _selectedKey)
                            .firstOrNull;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TileGrid(
                              columns: _columns,
                              children: [
                                for (final item in inRow) _tile(s, item, lang),
                              ],
                            ),
                            if (open != null) _details(context, s, open, lang),
                          ],
                        );
                      },
                    ),
    );
  }

  Widget _tile(AppStrings s, BagItem item, String lang) {
    final badge = GameArt.itemBadge(item.itemKey);
    final serverTotal = item.category == 'resource_chest'
        ? item.resources.values.fold<int>(0, (a, b) => a + b)
        : 0;
    final topText = badge != null
        ? s.itemBadge(badge)
        : serverTotal > 0
            ? s.compactAmount(serverTotal)
            : null;
    return ItemTile(
      picture: GameArt.item(item.itemKey) ?? '',
      name: _itemDisplayName(s, item, lang),
      rarity: GameArt.itemRarity(item.itemKey),
      top: topText,
      bottom: s.compactAmount(item.quantity),
      selected: item.itemKey == _selectedKey,
      fallbackIcon: _categoryIcon(item.category),
      onTap: () => setState(() =>
          _selectedKey = item.itemKey == _selectedKey ? null : item.itemKey),
    );
  }

  /// The open item, right under its row: what it does and the button to use it.
  Widget _details(
      BuildContext context, AppStrings s, BagItem item, String lang) {
    final about = switch (item.category) {
      'speedup' when item.minutes != null =>
        s.fill('bag_about_speedup', s.span(Duration(minutes: item.minutes!))),
      'shield' when item.hours != null =>
        s.fill('bag_about_shield', s.span(Duration(hours: item.hours!))),
      'resource_chest' => s.get('bag_about_chest'),
      _ => '',
    };
    final chestLines = item.category == 'resource_chest'
        ? [
            for (final e in item.resources.entries)
              if (e.value > 0)
                RewardLine(RewardKind.resource, e.value, key: e.key),
          ]
        : const <RewardLine>[];

    return Container(
      key: ValueKey('bag_inline_detail_${item.itemKey}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1B2A48),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x99D9A441)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _itemDisplayName(s, item, lang),
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (about.isNotEmpty)
                      Text(
                        about,
                        style: const TextStyle(
                            color: AppTheme.ivory, fontSize: 12.5, height: 1.5),
                      ),
                    Text(
                      s.fill('bag_owned', item.quantity),
                      style: const TextStyle(
                        color: AppTheme.sand,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 112,
                child: GameButton(
                  label: s.bagUse,
                  variant: GameButtonVariant.green,
                  height: 44,
                  busy: _using,
                  onTap: _using ? null : () => _onUseTap(context, item),
                ),
              ),
            ],
          ),
          if (chestLines.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: ValueKey('bag_preview_${item.itemKey}'),
                onPressed: () => showRewardPreview(context, Reward(chestLines)),
                style: TextButton.styleFrom(
                  foregroundColor: Kit2Colors.title,
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 8, vertical: 4),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: Text(s.bagWhatsInside),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
