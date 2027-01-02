import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/emir_portrait.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_badges.dart';
import '../data/city_destination.dart';
import '../data/gear_compare.dart';
import '../data/reward.dart';
import 'bonus_breakdown_screen.dart';
import 'quality_color.dart';
import 'requirement_line.dart';
import 'reward_dialog.dart';

enum EmirForgeTab { emir, skills, forge, inventory }

const _leftSlots = ['head', 'chest', 'weapon', 'gloves'];
const _rightSlots = ['boots', 'accessory_1', 'accessory_2', 'accessory_3'];
const _slotTypes = ['weapon', 'head', 'chest', 'gloves', 'boots', 'accessory'];
const _qualityOrder = ['grey', 'green', 'blue', 'purple', 'gold'];

IconData _slotIcon(String slot) => switch (slot) {
      'head' => Icons.workspace_premium,
      'chest' => Icons.shield,
      'weapon' => Icons.bolt,
      'gloves' => Icons.back_hand,
      'boots' => Icons.directions_run,
      _ => Icons.diamond,
    };

IconData _materialIcon(String mat) => switch (mat) {
      'map_scroll' => Icons.map,
      'hilt' => Icons.hardware,
      'fang' => Icons.change_history,
      'lantern' => Icons.light_mode,
      'manuscript' => Icons.menu_book,
      'bone' => Icons.grain,
      _ => Icons.category,
    };

/// Opens the full-screen Emir, Forge, and Inventory hub.
Future<void> showEmirForgeScreen(
  BuildContext context, {
  EmirForgeTab initialTab = EmirForgeTab.emir,
  VoidCallback? onCityInfo,
}) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: EmirForgeScreen(
          initialTab: initialTab,
          onCityInfo: onCityInfo,
        ),
      ),
    ),
  );
}

class EmirForgeScreen extends StatefulWidget {
  const EmirForgeScreen({
    super.key,
    this.initialTab = EmirForgeTab.emir,
    this.onCityInfo,
  });

  final EmirForgeTab initialTab;
  final VoidCallback? onCityInfo;

  @override
  State<EmirForgeScreen> createState() => _EmirForgeScreenState();
}

class _EmirForgeScreenState extends State<EmirForgeScreen> {
  late EmirForgeTab _tab = widget.initialTab;
  String _selectedSlotType = 'weapon';
  String _selectedQuality = 'grey';
  bool _canCraftOnly = false;
  final Map<String, int?> _selectedBaseIds = {};
  String? _selectedSkillKey;
  List<Map<String, dynamic>> _titles = const [];
  String? _selectedMaterialKey;
  String? _selectedGemKey;
  int? _selectedGearId;

  @override
  void initState() {
    super.initState();
    _loadTitles();
  }

  Future<void> _loadTitles() async {
    try {
      final data = await context.read<CityCubit>().fetchEvents();
      if (!mounted) return;
      final raw = data['titles'];
      if (raw is List) {
        setState(() {
          _titles = raw.whereType<Map<String, dynamic>>().toList();
        });
      }
    } catch (_) {
      // Titles are optional on Emir when events haven't loaded (e.g. unit tests).
    }
  }

  /// Above grey, crafting uses up a piece the player already owns, so it asks first.
  Future<void> _craftSet({
    required String setKey,
    required String? prevQuality,
    required int? baseItemId,
  }) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final slotType = _selectedSlotType;
    final quality = _selectedQuality;
    final sure = prevQuality == null ||
        await confirmAction(
          context,
          title: s.get('upgrade_gear'),
          message: s.fillAll('upgrade_gear_confirm', {
            'name': '${s.slotName(slotType)} · ${s.setName(setKey)}',
            'from': s.qualityName(prevQuality),
            'to': s.qualityName(quality),
          }),
          confirmLabel: s.craft,
        );
    if (!sure) return;
    await cubit.craftItem(
      setKey: setKey,
      slotType: slotType,
      quality: quality,
      baseItemId: baseItemId,
    );
  }

  int _inventorySegment = 0; // 0 = materials, 1 = gems, 2 = gear

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) {
          return Kit2Screen(
            title: s.emirTab,
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final screenTitle = switch (_tab) {
          EmirForgeTab.emir => s.emirTab,
          EmirForgeTab.skills => s.skillsTab,
          EmirForgeTab.forge => s.forgeTab,
          EmirForgeTab.inventory => s.inventoryTab,
        };
        final chests = CityBadges.of(
          city,
          state.now ?? DateTime.now().toUtc(),
          state.canAfford,
        ).chests;

        return Kit2Screen(
          title: screenTitle,
          trailing: Kit2GoldBalance(gold: city.gold),
          tabs: Kit2Tabs<EmirForgeTab>(
            current: _tab,
            items: [
              (value: EmirForgeTab.emir, label: s.emirTab, count: 0),
              (value: EmirForgeTab.skills, label: s.skillsTab, count: 0),
              (value: EmirForgeTab.forge, label: s.forgeTab, count: 0),
              (value: EmirForgeTab.inventory, label: s.inventoryTab, count: chests),
            ],
            onChanged: (t) {
              context.read<CityCubit>().clearActionError();
              setState(() => _tab = t);
            },
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.actionError != null)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 2),
                  child: Container(
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0x33D9534F),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x99D9534F)),
                    ),
                    child: Text(
                      s.error(
                        state.actionError!.code,
                        network: state.actionError!.isNetwork,
                      ),
                      style: const TextStyle(color: Color(0xFFFF9A90)),
                    ),
                  ),
                ),
              Expanded(
                child: switch (_tab) {
                  EmirForgeTab.emir => _buildEmirTab(context, state, city),
                  EmirForgeTab.skills => _buildSkillsTab(context, state, city),
                  EmirForgeTab.forge => _buildForgeTab(context, state, city),
                  EmirForgeTab.inventory =>
                    _buildInventoryTab(context, state, city),
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------- Tab 1: Emir & 8 Slots

  Widget _buildEmirTab(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final emir = city.emir;
    final advisor = GearAdvisor(city);
    final xpRatio =
        emir.xpNext <= 0 ? 1.0 : (emir.xp / emir.xpNext).clamp(0.0, 1.0);
    final equippedTitle = _titles
        .where((t) => t['equipped'] == true)
        .map((t) => (t['key'] as String?) ?? '')
        .firstOrNull;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Emir centered on inside_palace with 4 gear ItemTiles on each side.
          // Tall enough for the bigger portrait and for four slots on each side.
          SizedBox(
            height: 366,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GameAssetImage(
                  assetPath: GameArt.buildingInterior('palace')!,
                  fit: BoxFit.cover,
                  decodeWidth: MediaQuery.sizeOf(context).width,
                  fallback: const ColoredBox(color: Color(0xFF101C2C)),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x6608101C),
                        Color(0x3308101C),
                        Color(0xF00A1220),
                      ],
                      stops: [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 72,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final slot in _leftSlots)
                              _SlotTile(
                                slot: slot,
                                item: emir.equippedIn(slot),
                                better: advisor.hasBetterFor(slot),
                                onTap: () => _openSlotPicker(context, slot),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 148,
                                height: 196,
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFF6D98B),
                                      Color(0xFFC68E2D),
                                      Color(0xFF6B460E),
                                    ],
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x88000000),
                                      blurRadius: 16,
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(17),
                                  child: const EmirPortrait(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      city.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: Kit2Colors.title,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  if (widget.onCityInfo != null) ...[
                                    const SizedBox(width: 4),
                                    GestureDetector(
                                      onTap: widget.onCityInfo,
                                      child: const Icon(
                                        Icons.info_outline,
                                        size: 16,
                                        color: AppTheme.sand,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${s.level} ${emir.level}/${emir.maxLevel} · ${s.power} ${s.compactAmount(city.power)}',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (_titles.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () => _openTitlePicker(context),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC132238),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: equippedTitle != null
                                            ? Kit2Colors.line
                                            : const Color(0x66D9A441),
                                      ),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.workspace_premium,
                                              size: 14,
                                              color: Kit2Colors.title),
                                          const SizedBox(width: 4),
                                          Text(
                                            equippedTitle != null &&
                                                    equippedTitle.isNotEmpty
                                                ? s.titleName(equippedTitle)
                                                : s.tabTitles,
                                            style: const TextStyle(
                                              color: Kit2Colors.title,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final slot in _rightSlots)
                              _SlotTile(
                                slot: slot,
                                item: emir.equippedIn(slot),
                                better: advisor.hasBetterFor(slot),
                                onTap: () => _openSlotPicker(context, slot),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // XP, Energy, Bonus Breakdown
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: _box(),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text(
                        '${s.level} ${emir.level}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: Kit2Colors.title,
                          fontSize: 13.5,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        emir.xpNext > 0
                            ? 'XP ${s.exactAmount(emir.xp)} / ${s.exactAmount(emir.xpNext)}'
                            : 'MAX',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: AppTheme.sand,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Kit2Bar(
                    height: 7,
                    parts: [(xpRatio, Kit2Colors.line)],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniStat(
                          icon: Icons.flash_on,
                          label: s.emirEnergy,
                          value: '${emir.energy}',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GameButton(
                          label: s.bonusBreakdownTitle,
                          icon: Icons.bar_chart,
                          height: 38,
                          onTap: () => showBonusBreakdownScreen(context),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Active Set Bonuses
          if (emir.setCounts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Kit2Section(s.setBonuses),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: _box(),
                    child: Column(
                      children: [
                        for (final entry in emir.setCounts.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.setName(entry.key),
                                    style: const TextStyle(
                                      color: AppTheme.ivory,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  s.piecesCount(entry.value),
                                  style: TextStyle(
                                    color: entry.value >= 2
                                        ? Kit2Colors.mine
                                        : AppTheme.sand,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          // Loadouts (الأطقم الجاهزة)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: _LoadoutsCard(city: city, busy: state.busy),
          ),
        ],
      ),
    );
  }

  void _openTitlePicker(BuildContext context) {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0E1A28),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Kit2Section(s.tabTitles),
                const SizedBox(height: 6),
                for (final t in _titles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF132238),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: t['equipped'] == true
                              ? Kit2Colors.line
                              : const Color(0x44D9A441),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            t['unlocked'] == true
                                ? Icons.workspace_premium
                                : Icons.lock,
                            color: t['unlocked'] == true
                                ? Kit2Colors.title
                                : AppTheme.sand,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.titleName((t['key'] as String?) ?? ''),
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          if (t['unlocked'] == true)
                            GameButton(
                              label:
                                  t['equipped'] == true ? s.unequip : s.equip,
                              variant: t['equipped'] == true
                                  ? GameButtonVariant.red
                                  : GameButtonVariant.green,
                              height: 36,
                              onTap: () async {
                                final updated = await cubit.equipTitle(
                                  t['equipped'] == true
                                      ? null
                                      : (t['key'] as String?),
                                );
                                if (!mounted) return;
                                if (updated != null &&
                                    updated['titles'] is List) {
                                  setState(() {
                                    _titles = (updated['titles'] as List)
                                        .whereType<Map<String, dynamic>>()
                                        .toList();
                                  });
                                }
                                if (sheetCtx.mounted) {
                                  Navigator.of(sheetCtx).pop();
                                }
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSlotPicker(BuildContext context, String slot) {
    final cubit = context.read<CityCubit>()..clearActionError();
    final slotType = slot.startsWith('accessory') ? 'accessory' : slot;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _SlotEquipModal(slot: slot, slotType: slotType),
      ),
    );
  }

  // ---------------------------------------------------------------- Tab 2: Emir Skills

  Widget _buildSkillsTab(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final skills = city.emir.skills;
    final now = state.now ?? DateTime.now().toUtc();
    final cubit = context.read<CityCubit>();
    final freeResetReady =
        skills.resetAt == null || !skills.resetAt!.isAfter(now);

    final selectedNode = skills.nodes.isEmpty
        ? null
        : skills.nodes.firstWhere(
            (n) => n.key == _selectedSkillKey,
            orElse: () => skills.nodes.first,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Points & Free Reset bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: _box(),
            child: Row(
              children: [
                const Icon(Icons.auto_fix_high,
                    color: Kit2Colors.title, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.skillPointsLeft(skills.availablePoints),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: AppTheme.ivory,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                // Free reset only (no gold reset).
                if (skills.spentPoints > 0 && freeResetReady)
                  TextButton(
                    onPressed:
                        state.busy ? null : () => _confirmReset(context, cubit),
                    style: TextButton.styleFrom(
                      foregroundColor: Kit2Colors.mine,
                      textStyle: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontWeight: FontWeight.w800,
                      ),
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(s.resetFree),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            children: [
              // Active skills (e.g. Rally Horn)
              for (final act in skills.active)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Builder(
                    builder: (context) {
                      final unlocked = skills.stageUnlocked(act.stage);
                      final isActive = act.activeUntil != null &&
                          act.activeUntil!.isAfter(now);
                      final cdLeft =
                          act.readyAt == null || !act.readyAt!.isAfter(now)
                              ? Duration.zero
                              : act.readyAt!.difference(now);
                      final ready =
                          unlocked && cdLeft == Duration.zero && !state.busy;

                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF132234),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isActive
                                ? Kit2Colors.mine
                                : const Color(0x66D9A441),
                          ),
                        ),
                        child: Row(
                          children: [
                            GameAssetImage(
                              assetPath: GameArt.emirSkill(act.key),
                              width: 38,
                              height: 38,
                              decodeWidth: 64,
                              borderRadius: BorderRadius.circular(8),
                              fallback: Icon(
                                Icons.flash_on,
                                color: unlocked
                                    ? Kit2Colors.title
                                    : AppTheme.sand,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.activeSkillName(act.key),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.ivory,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    isActive
                                        ? '${s.activeNow} · ${s.formatClock(act.activeUntil!.difference(now))}'
                                        : cdLeft > Duration.zero
                                            ? s.formatClock(cdLeft)
                                            : s.stageLabel(act.stage),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isActive
                                          ? Kit2Colors.mine
                                          : AppTheme.sand,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 96,
                              child: GameButton(
                                label: s.activateSkill,
                                variant: GameButtonVariant.gold,
                                height: 38,
                                enabled: ready,
                                onTap: () => cubit.activateEmirSkill(act.key),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              // Passive skills grouped strictly by server stages 1, 2, 3
              for (final stage in [1, 2, 3]) ...[
                if (stage > 1)
                  _StageLink(
                    points: skills.stageRequirements[stage] ?? 0,
                    unlocked: skills.stageUnlocked(stage),
                  ),
                Builder(
                  builder: (context) {
                    final stageNodes =
                        skills.nodes.where((n) => n.stage == stage).toList();
                    if (stageNodes.isEmpty) return const SizedBox.shrink();
                    final unlocked = skills.stageUnlocked(stage);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Kit2Section(s.stageLabel(stage))),
                            if (!unlocked)
                              const Padding(
                                padding: EdgeInsetsDirectional.only(start: 6),
                                child: Icon(Icons.lock,
                                    size: 16, color: AppTheme.sand),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Center(
                          child: _SkillStageTree(
                            nodes: stageNodes,
                            unlocked: unlocked,
                            selectedKey: selectedNode?.key,
                            onTap: (key) =>
                                setState(() => _selectedSkillKey = key),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        // Bottom detail + upgrade bar for the selected skill node
        if (selectedNode != null)
          _SkillDetailFooter(
            node: selectedNode,
            stageUnlocked: skills.stageUnlocked(selectedNode.stage),
            availablePoints: skills.availablePoints,
            busy: state.busy,
            onUpgrade: () => cubit.upgradeEmirSkill(selectedNode.key),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------- Tab 3: Forge

  Widget _buildForgeTab(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final forge = city.forge;
    final emir = city.emir;
    final sets = forge.sets;
    final qInfo = forge.qualityInfo(_selectedQuality);
    final prevQuality = _previousQuality(_selectedQuality);
    final cost = qInfo == null
        ? const <String, int>{}
        : {'stone': qInfo.stone, 'dinar': qInfo.dinar};
    final hasResources = state.canAfford(cost);

    List<EmirItemInfo> baseItemsFor(String setKey) {
      if (prevQuality == null) return const [];
      return emir.items
          .where((i) =>
              i.setKey == setKey &&
              i.slotType == _selectedSlotType &&
              i.quality == prevQuality &&
              i.equippedSlot == null &&
              !i.craftingLocked)
          .toList();
    }

    final locked = forge.level < 1 || qInfo == null || !qInfo.enabled;
    bool hasMaterials(ForgeSetInfo setInfo) =>
        setInfo.recipeMaterials.entries.every(
          (e) => emir.materialQty(e.key, _selectedQuality) >= e.value,
        );
    _CraftState craftState(ForgeSetInfo setInfo) {
      if (locked) return _CraftState.locked;
      if (forge.busy) return _CraftState.busy;
      final hasBase =
          prevQuality == null || baseItemsFor(setInfo.key).isNotEmpty;
      return hasMaterials(setInfo) && hasResources && hasBase
          ? _CraftState.ready
          : _CraftState.missing;
    }

    // Why the "can craft" filter leaves nothing.
    String nothingToCraft() {
      if (forge.level < 1) return s.error('no_forge');
      if (locked) return s.phase2Locked;
      if (forge.busy) return s.error('forge_busy');
      if (!sets.any(hasMaterials)) return s.materialsMissing;
      return hasResources ? s.noBaseItem : s.get('forge_resources_missing');
    }

    final visibleSets = _canCraftOnly
        ? sets.where((x) => craftState(x) == _CraftState.ready).toList()
        : sets;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Top inside_forge banner
        SizedBox(
          height: 96,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GameAssetImage(
                assetPath: GameArt.buildingInterior('forge')!,
                fit: BoxFit.cover,
                decodeWidth: MediaQuery.sizeOf(context).width,
                fallback: const ColoredBox(color: Color(0xFF161D2B)),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x5508101C),
                      Color(0xCC0A1220),
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                start: 12,
                bottom: 10,
                end: 12,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${s.building('forge')} · ${s.level} ${forge.level}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Kit2Colors.title,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (qInfo != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xCC0A1220),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: qualityColor(_selectedQuality),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule,
                                size: 13, color: Kit2Colors.title),
                            const SizedBox(width: 4),
                            Text(
                              s.formatClock(
                                  Duration(seconds: qInfo.craftSeconds)),
                              style: const TextStyle(
                                color: Kit2Colors.title,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (forge.actions.isNotEmpty) ...[
                _ForgeTimerBanner(action: forge.actions.first, state: state),
                const SizedBox(height: 10),
              ],
              if (forge.level < 1)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: _box(),
                  child: RequirementLine(
                    text: s.error('no_forge'),
                    to: const CityDestination.building('forge'),
                  ),
                ),
              // Slot tabs: weapon / head / chest / gloves / boots / accessory
              Row(
                children: [
                  for (final st in _slotTypes)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _CompactChip(
                          label: s.slotName(st),
                          selected: _selectedSlotType == st,
                          onTap: () => setState(() => _selectedSlotType = st),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              // Quality selector + "أقدر أصنعها" filter
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final q in forge.qualities)
                    _CompactChip(
                      label: q.enabled
                          ? s.qualityName(q.key)
                          : '${s.qualityName(q.key)} (${s.phase2Locked})',
                      selected: _selectedQuality == q.key,
                      accentColor: qualityColor(q.key),
                      enabled: q.enabled,
                      onTap: () => setState(() => _selectedQuality = q.key),
                    ),
                  _CompactChip(
                    label: s.canCraftOnly,
                    selected: _canCraftOnly,
                    accentColor: Kit2Colors.mine,
                    onTap: () =>
                        setState(() => _canCraftOnly = !_canCraftOnly),
                  ),
                ],
              ),
              if (qInfo != null && forge.level >= 1) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: _box(),
                  child: Row(
                    children: [
                      const ResourceIcon('stone'),
                      const SizedBox(width: 4),
                      Text(
                        s.compactAmount(qInfo.stone,
                            rounding: CompactRounding.ceil),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: state.amountOfType('stone') >= qInfo.stone
                              ? AppTheme.ivory
                              : const Color(0xFFFF7A70),
                        ),
                      ),
                      const SizedBox(width: 14),
                      const ResourceIcon('dinar'),
                      const SizedBox(width: 4),
                      Text(
                        s.compactAmount(qInfo.dinar,
                            rounding: CompactRounding.ceil),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: state.amountOfType('dinar') >= qInfo.dinar
                              ? AppTheme.ivory
                              : const Color(0xFFFF7A70),
                        ),
                      ),
                      const Spacer(),
                      if (qInfo.enabled && qInfo.emirLevel > emir.level)
                        Text(
                          s.emirLevelNeeded(qInfo.emirLevel),
                          style: const TextStyle(
                            color: Kit2Colors.wounded,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
                if (!hasResources) ...[
                  const SizedBox(height: 4),
                  MissingResources(cost: cost, state: state),
                ],
              ],
              const SizedBox(height: 10),
              if (visibleSets.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: _box(),
                  child: Text(
                    nothingToCraft(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.sand),
                  ),
                )
              else
                for (final setInfo in visibleSets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Builder(
                      builder: (context) {
                        final matchingBase = baseItemsFor(setInfo.key);
                        int? selectedBase = _selectedBaseIds[setInfo.key];
                        if (prevQuality == null) {
                          selectedBase = null;
                        } else if (matchingBase.isNotEmpty &&
                            !matchingBase.any((i) => i.id == selectedBase)) {
                          selectedBase = matchingBase.first.id;
                        } else if (matchingBase.isEmpty) {
                          selectedBase = null;
                        }
                        final craft = craftState(setInfo);
                        final craftable =
                            craft == _CraftState.ready && !state.busy;
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E1A28),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: craftable
                                  ? Kit2Colors.mine.withValues(alpha: 0.75)
                                  : const Color(0x44D9A441),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox.square(
                                    dimension: 56,
                                    child: ItemTile(
                                      picture: GameArt.gear(_selectedSlotType),
                                      name: s.setName(setInfo.key),
                                      rarity: GameArt.qualityRarity(
                                          _selectedQuality),
                                      bottom: s.qualityName(_selectedQuality),
                                      fallbackIcon:
                                          _slotIcon(_selectedSlotType),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          s.setName(setInfo.key),
                                          style: const TextStyle(
                                            color: Kit2Colors.title,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        Text(
                                          s.enemyName(setInfo.enemy),
                                          style: const TextStyle(
                                            color: AppTheme.sand,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        for (final b
                                            in setInfo.setBonuses.entries)
                                          Text(
                                            '${s.piecesCount(b.key)}: ${b.value.entries.map((e) => '${s.stat(e.key)} ${AppStrings.ltr('+${(e.value * 100).round()}%')}').join(' · ')}',
                                            style: const TextStyle(
                                              color: Kit2Colors.mine,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 82,
                                    child: GameButton(
                                      label: switch (craft) {
                                        _CraftState.busy =>
                                          s.get('forge_busy_short'),
                                        _CraftState.missing => s.forgeMissing,
                                        _CraftState.ready ||
                                        _CraftState.locked =>
                                          s.craft,
                                      },
                                      variant: craftable
                                          ? GameButtonVariant.green
                                          : GameButtonVariant.gold,
                                      height: 38,
                                      enabled: craftable,
                                      onTap: () => _craftSet(
                                        setKey: setInfo.key,
                                        prevQuality: prevQuality,
                                        baseItemId: selectedBase,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final e
                                      in setInfo.recipeMaterials.entries)
                                    Builder(
                                      builder: (_) {
                                        final have = emir.materialQty(
                                            e.key, _selectedQuality);
                                        final ok = have >= e.value;
                                        return Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: AppTheme.ink,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: ok
                                                  ? qualityColor(
                                                      _selectedQuality)
                                                  : const Color(0xFFD9534F),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              GameAssetImage(
                                                assetPath:
                                                    GameArt.material(e.key),
                                                width: 20,
                                                height: 20,
                                                decodeWidth: 32,
                                                fallback: Icon(
                                                  _materialIcon(e.key),
                                                  size: 14,
                                                  color: qualityColor(
                                                      _selectedQuality),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                '${s.exactAmount(have)}/${s.exactAmount(e.value)}',
                                                textDirection:
                                                    TextDirection.ltr,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: ok
                                                      ? AppTheme.ivory
                                                      : const Color(0xFFFF7A70),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                              if (prevQuality != null) ...[
                                const SizedBox(height: 6),
                                if (matchingBase.isEmpty)
                                  Text(
                                    s.noBaseItem,
                                    style: const TextStyle(
                                      color: Color(0xFFFF9A90),
                                      fontSize: 11.5,
                                    ),
                                  )
                                else
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      for (final item in matchingBase)
                                        _CompactChip(
                                          label:
                                              '${s.qualityName(item.quality)} #${item.id}',
                                          selected: selectedBase == item.id,
                                          accentColor:
                                              qualityColor(item.quality),
                                          onTap: () => setState(() =>
                                              _selectedBaseIds[setInfo.key] =
                                                  item.id),
                                        ),
                                    ],
                                  ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  String? _previousQuality(String q) {
    final idx = _qualityOrder.indexOf(q);
    return idx > 0 ? _qualityOrder[idx - 1] : null;
  }

  // ---------------------------------------------------------------- Tab 4: Inventory

  Widget _buildInventoryTab(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final emir = city.emir;
    final now = state.now ?? DateTime.now().toUtc();
    final dailyLeft =
        emir.dailyChestAt == null || !emir.dailyChestAt!.isAfter(now)
            ? Duration.zero
            : emir.dailyChestAt!.difference(now);
    final dailyReady = dailyLeft == Duration.zero;
    final cubit = context.read<CityCubit>();
    final advisor = GearAdvisor(city);

    final selectedMat = emir.materials.isEmpty
        ? null
        : emir.materials.firstWhere(
            (m) => '${m.materialKey}:${m.quality}' == _selectedMaterialKey,
            orElse: () => emir.materials.first,
          );
    final selectedGem = emir.gems.isEmpty
        ? null
        : emir.gems.firstWhere(
            (g) => '${g.gemKey}:${g.grade}' == _selectedGemKey,
            orElse: () => emir.gems.first,
          );
    final selectedGear = emir.items.isEmpty
        ? null
        : emir.items.firstWhere(
            (i) => i.id == _selectedGearId,
            orElse: () => emir.items.firstWhere(
              (i) =>
                  i.equippedSlot == null &&
                  !i.craftingLocked &&
                  advisor.isUpgrade(i),
              orElse: () => emir.items.first,
            ),
          );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        // Chests card (Starter + Daily), each with a look at what is inside.
        Container(
          padding: const EdgeInsets.all(10),
          decoration: _box(),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!emir.starterChestClaimed) ...[
                Expanded(
                  child: _ChestColumn(
                    preview: emir.chestPreviews['starter'],
                    button: GameButton(
                      label: s.starterChest,
                      icon: Icons.card_giftcard,
                      variant: GameButtonVariant.green,
                      height: 40,
                      enabled: !state.busy,
                      onTap: () => cubit.claimStarterChest(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _ChestColumn(
                  preview: emir.chestPreviews['daily'],
                  button: GameButton(
                    label:
                        dailyReady ? s.dailyChest : s.formatClock(dailyLeft),
                    icon: Icons.inventory_2,
                    variant: GameButtonVariant.green,
                    height: 40,
                    enabled: dailyReady && !state.busy,
                    onTap: () => cubit.claimDailyChest(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Sub-switch: Materials / Gems / Gear
        Kit2Tabs<int>(
          current: _inventorySegment,
          items: [
            (
              value: 0,
              label: '${s.materialsTab} (${emir.materials.length})',
              count: 0,
            ),
            (
              value: 1,
              label: '${s.gemsTab} (${emir.gems.length})',
              count: 0,
            ),
            (
              value: 2,
              label: '${s.gearTab} (${emir.items.length})',
              count: 0,
            ),
          ],
          onChanged: (seg) => setState(() => _inventorySegment = seg),
        ),
        const SizedBox(height: 10),
        if (_inventorySegment == 0) ...[
          if (emir.materials.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: _box(),
              child: Text(
                s.noMaterialsYet,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand),
              ),
            )
          else ...[
            TileGrid(
              columns: 4,
              gap: 8,
              children: [
                for (final mat in emir.materials)
                  ItemTile(
                    picture: GameArt.material(mat.materialKey),
                    name:
                        '${s.materialName(mat.materialKey)} · ${s.qualityName(mat.quality)}',
                    rarity: GameArt.qualityRarity(mat.quality),
                    top: s.qualityName(mat.quality),
                    bottom: '×${s.compactAmount(mat.quantity)}',
                    selected: selectedMat != null &&
                        selectedMat.materialKey == mat.materialKey &&
                        selectedMat.quality == mat.quality,
                    fallbackIcon: _materialIcon(mat.materialKey),
                    onTap: () => setState(() => _selectedMaterialKey =
                        '${mat.materialKey}:${mat.quality}'),
                  ),
              ],
            ),
            if (selectedMat != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1A28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: qualityColor(selectedMat.quality)
                        .withValues(alpha: 0.75),
                  ),
                ),
                child: Row(
                  children: [
                    GameAssetImage(
                      assetPath: GameArt.material(selectedMat.materialKey),
                      width: 40,
                      height: 40,
                      decodeWidth: 64,
                      fallback: Icon(_materialIcon(selectedMat.materialKey),
                          color: qualityColor(selectedMat.quality), size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.materialName(selectedMat.materialKey)} · ${s.qualityName(selectedMat.quality)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ivory,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '×${s.exactAmount(selectedMat.quantity)}',
                            style: TextStyle(
                              color: qualityColor(selectedMat.quality),
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (selectedMat.quality != 'gold' &&
                        selectedMat.quantity >= 4)
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => _confirmMerge(context, cubit, selectedMat),
                        style: TextButton.styleFrom(
                          foregroundColor: Kit2Colors.title,
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontWeight: FontWeight.w800,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(s.merge4),
                      ),
                    if (selectedMat.quality != 'grey' &&
                        selectedMat.quantity >= 1)
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => _confirmSplit(context, cubit, selectedMat),
                        style: TextButton.styleFrom(
                          foregroundColor: Kit2Colors.mine,
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontWeight: FontWeight.w800,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(s.split3),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ] else if (_inventorySegment == 1) ...[
          if (emir.gems.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: _box(),
              child: Text(
                s.noGemsYet,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand),
              ),
            )
          else ...[
            TileGrid(
              columns: 4,
              gap: 8,
              children: [
                for (final gem in emir.gems)
                  ItemTile(
                    picture: GameArt.gem(gem.gemKey),
                    name: '${s.gemName(gem.gemKey)} · ${s.gemGrade(gem.grade)}',
                    rarity: GameArt.gradeRarity(gem.grade),
                    top: s.gemGrade(gem.grade),
                    bottom: '×${gem.quantity}',
                    selected: selectedGem != null &&
                        selectedGem.gemKey == gem.gemKey &&
                        selectedGem.grade == gem.grade,
                    fallbackIcon: Icons.diamond,
                    onTap: () => setState(
                        () => _selectedGemKey = '${gem.gemKey}:${gem.grade}'),
                  ),
              ],
            ),
            if (selectedGem != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1A28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: qualityColor(
                      _qualityOrder[(selectedGem.grade - 1).clamp(0, 4)],
                    ).withValues(alpha: 0.75),
                  ),
                ),
                child: Row(
                  children: [
                    GameAssetImage(
                      assetPath: GameArt.gem(selectedGem.gemKey),
                      width: 40,
                      height: 40,
                      decodeWidth: 64,
                      fallback: Icon(
                        Icons.diamond,
                        color: qualityColor(
                          _qualityOrder[(selectedGem.grade - 1).clamp(0, 4)],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.gemName(selectedGem.gemKey)} · ${s.gemGrade(selectedGem.grade)} (×${selectedGem.quantity})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ivory,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '${s.stat(selectedGem.stat)} ${AppStrings.ltr('+${(selectedGem.bonus * 100).toStringAsFixed(1)}%')}',
                            style: const TextStyle(
                              color: Kit2Colors.mine,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (selectedGem.grade < 5 && selectedGem.quantity >= 3)
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () =>
                                _confirmGemMerge(context, cubit, selectedGem),
                        style: TextButton.styleFrom(
                          foregroundColor: Kit2Colors.title,
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        child: Text(s.merge3),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ] else ...[
          if (emir.items.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: _box(),
              child: Text(
                s.noItemsYet,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.sand),
              ),
            )
          else ...[
            TileGrid(
              columns: 4,
              gap: 8,
              children: [
                for (final item in emir.items)
                  ItemTile(
                    picture: GameArt.gear(item.slotType),
                    name:
                        '${s.setName(item.setKey)} · ${s.slotName(item.slotType)}',
                    rarity: GameArt.qualityRarity(item.quality),
                    top: item.equippedSlot != null
                        ? s.equipped
                        : (advisor.isUpgrade(item) ? s.upgradeMark : null),
                    bottom: s.slotName(item.slotType),
                    selected: selectedGear?.id == item.id,
                    fallbackIcon: _slotIcon(item.slotType),
                    onTap: () => setState(() => _selectedGearId = item.id),
                  ),
              ],
            ),
            if (selectedGear != null) ...[
              const SizedBox(height: 10),
              _InventoryItemCard(
                item: selectedGear,
                busy: state.busy,
                compareTo: selectedGear.equippedSlot != null ||
                        selectedGear.craftingLocked
                    ? null
                    : _Comparison(
                        advisor.wornCounterpart(selectedGear),
                        better: advisor.isUpgrade(selectedGear),
                      ),
              ),
            ],
          ],
        ],
      ],
    );
  }
}

class _CompactChip extends StatelessWidget {
  const _CompactChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? accentColor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final borderColor = accentColor ?? Kit2Colors.line;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: selected
                  ? borderColor.withValues(alpha: 0.28)
                  : const Color(0xFF0D1626),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? borderColor
                    : borderColor.withValues(alpha: 0.35),
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: selected ? Kit2Colors.title : AppTheme.ivory,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Sub-widgets

BoxDecoration _box() => BoxDecoration(
      color: const Color(0xFF0E1A28),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x44D9A441)),
    );

/// The link between two stages: the requirement the server states in
/// `stage_requirements`, drawn as a short vertical line. Green once the stage is open,
/// grey with a lock before that.
class _StageLink extends StatelessWidget {
  const _StageLink({required this.points, required this.unlocked});

  final int points;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final color = unlocked ? Kit2Colors.mine : const Color(0xFF4F5E72);
    return SizedBox(
      height: 34,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // The trunk runs straight through the middle, so the line sits exactly on the
          // axis of the tree above and below it, with the requirement beside it.
          Center(child: Container(width: 2, height: 34, color: color)),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF0A121C),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!unlocked) ...[
                    Icon(Icons.lock, size: 11, color: color),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    s.fill('points_few', points),
                    style: TextStyle(
                      color: color,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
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

/// One stage of the emir's skills as a tree: a fixed three-column grid with the
/// skills joined by lines, the stage header feeding the first one, so a player sees
/// what leads to what instead of a loose pile of circles.
class _SkillStageTree extends StatelessWidget {
  const _SkillStageTree({
    required this.nodes,
    required this.unlocked,
    required this.selectedKey,
    required this.onTap,
  });

  final List<EmirSkillNode> nodes;
  final bool unlocked;
  final String? selectedKey;
  final void Function(String key) onTap;

  static const columns = 3;
  static const cellWidth = 92.0;
  static const cellHeight = 96.0;
  static const circleCenterY = 33.0;

  /// Room above the first row for the trunk and its fork, so the branches run over the
  /// skills instead of cutting across the circles.
  static const headRoom = 14.0;

  @override
  Widget build(BuildContext context) {
    final cols = nodes.length < columns ? nodes.length : columns;
    final rows = (nodes.length / columns).ceil();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      width: cellWidth * cols,
      height: cellHeight * rows + headRoom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _SkillTreeLines(
                count: nodes.length,
                unlocked: unlocked,
                rtl: rtl,
              ),
            ),
          ),
          // The first skill sits on the right in Arabic and on the left in English,
          // which is what PositionedDirectional.start gives us.
          for (var i = 0; i < nodes.length; i++)
            PositionedDirectional(
              start: (i % columns) * cellWidth,
              top: (i ~/ columns) * cellHeight + headRoom,
              width: cellWidth,
              child: _SkillCircleNode(
                node: nodes[i],
                unlocked: unlocked,
                selected: selectedKey == nodes[i].key,
                onTap: () => onTap(nodes[i].key),
              ),
            ),
        ],
      ),
    );
  }
}

/// The branches of one skill stage: a trunk from the stage title that forks once into
/// every skill of the stage. No skill depends on the one beside it, so nothing joins
/// two skills directly, and the fork mirrors with the language.
class _SkillTreeLines extends CustomPainter {
  const _SkillTreeLines({
    required this.count,
    required this.unlocked,
    required this.rtl,
  });

  final int count;
  final bool unlocked;
  final bool rtl;

  static const _trunkEnd = _SkillStageTree.headRoom - 2;

  double _centerX(int i, double width) {
    final column = i % _SkillStageTree.columns;
    final fromStart = column * _SkillStageTree.cellWidth +
        _SkillStageTree.cellWidth / 2;
    return rtl ? width - fromStart : fromStart;
  }

  double _topY(int i) =>
      (i ~/ _SkillStageTree.columns) * _SkillStageTree.cellHeight +
      _SkillStageTree.headRoom;

  @override
  void paint(Canvas canvas, Size size) {
    if (count < 1) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..color = unlocked ? const Color(0x8C7BE08A) : const Color(0x664F5E72);
    final trunkX = size.width / 2;
    canvas.drawLine(Offset(trunkX, 0), Offset(trunkX, _trunkEnd), paint);
    for (var i = 0; i < count; i++) {
      final target = Offset(
        _centerX(i, size.width),
        _topY(i) + _SkillStageTree.circleCenterY - 29,
      );
      canvas.drawLine(Offset(trunkX, _trunkEnd), target, paint);
    }
  }

  @override
  bool shouldRepaint(_SkillTreeLines old) =>
      old.count != count || old.unlocked != unlocked || old.rtl != rtl;
}

class _SkillCircleNode extends StatelessWidget {
  const _SkillCircleNode({
    required this.node,
    required this.unlocked,
    required this.selected,
    required this.onTap,
  });

  final EmirSkillNode node;
  final bool unlocked;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final maxed = node.level >= node.maxLevel;
    final activeColor = !unlocked
        ? const Color(0xFF4F5E72)
        : maxed
            ? Kit2Colors.mine
            : node.level > 0
                ? Kit2Colors.line
                : Kit2Colors.info;

    return Semantics(
      button: true,
      selected: selected,
      label: '${s.emirSkillName(node.key)} ${node.level}/${node.maxLevel}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 76,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 58,
                    height: 58,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0E1A2A),
                      border: Border.all(
                        color: selected ? Colors.white : activeColor,
                        width: selected ? 2.6 : 2,
                      ),
                      boxShadow: selected
                          ? const [
                              BoxShadow(
                                color: Color(0xAAFFE7A3),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ]
                          : null,
                    ),
                    child: ClipOval(
                      child: Opacity(
                        opacity: unlocked ? 1.0 : 0.45,
                        child: GameAssetImage(
                          assetPath: GameArt.emirSkill(node.key),
                          fit: BoxFit.cover,
                          decodeWidth: 80,
                          fallback: Icon(
                            Icons.auto_fix_high,
                            size: 24,
                            color: activeColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xF00A1220),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: activeColor, width: 1),
                      ),
                      child: Text(
                        '${node.level}/${node.maxLevel}',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: unlocked ? Kit2Colors.title : AppTheme.sand,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                s.emirSkillName(node.key),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: unlocked ? AppTheme.ivory : AppTheme.sand,
                  fontSize: 11,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkillDetailFooter extends StatelessWidget {
  const _SkillDetailFooter({
    required this.node,
    required this.stageUnlocked,
    required this.availablePoints,
    required this.busy,
    required this.onUpgrade,
  });

  final EmirSkillNode node;
  final bool stageUnlocked;
  final int availablePoints;
  final bool busy;
  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final maxed = node.level >= node.maxLevel;
    final canUpgrade = !busy && stageUnlocked && availablePoints > 0 && !maxed;
    final curPct = (node.level * node.perLevel * 100).toStringAsFixed(1);
    final nextPct = ((node.level + 1) * node.perLevel * 100).toStringAsFixed(1);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: const BoxDecoration(
        color: Color(0xF50B1524),
        border: Border(top: BorderSide(color: Color(0x66D9A441))),
      ),
      child: Row(
        children: [
          GameAssetImage(
            assetPath: GameArt.emirSkill(node.key),
            width: 44,
            height: 44,
            decodeWidth: 64,
            borderRadius: BorderRadius.circular(10),
            fallback: const Icon(Icons.auto_fix_high,
                size: 28, color: Kit2Colors.title),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${s.emirSkillName(node.key)} (${node.level}/${node.maxLevel})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Kit2Colors.title,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                // Both numbers matter: a big font shrinks the line instead of cutting it.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    children: [
                      Text(
                        '${s.stat(node.stat)} ${AppStrings.ltr('+$curPct%')}',
                        maxLines: 1,
                        style: const TextStyle(
                          color: Kit2Colors.mine,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (!maxed) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(Icons.arrow_forward,
                              size: 13, color: Kit2Colors.title),
                        ),
                        Text(
                          AppStrings.ltr('+$nextPct%'),
                          style: const TextStyle(
                            color: Kit2Colors.title,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 104,
            child: GameButton(
              label: maxed ? s.researchMax : s.upgrade,
              variant: GameButtonVariant.green,
              height: 44,
              enabled: canUpgrade,
              onTap: onUpgrade,
            ),
          ),
        ],
      ),
    );
  }
}

/// A chest button with "see contents" under it.
class _ChestColumn extends StatelessWidget {
  const _ChestColumn({required this.button, this.preview});

  final Widget button;
  final Reward? preview;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          button,
          if (preview != null && preview!.isNotEmpty)
            TextButton.icon(
              onPressed: () => showRewardPreview(context, preview!),
              style: TextButton.styleFrom(foregroundColor: AppTheme.sand),
              icon: const Icon(Icons.visibility_outlined, size: 16),
              label: Text(
                AppStrings.of(context).showContents,
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      );
}

/// What stands between the player and crafting a set's piece.
enum _CraftState { ready, locked, busy, missing }

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.slot,
    required this.item,
    required this.onTap,
    this.better = false,
  });

  final String slot;
  final EmirItemInfo? item;

  /// The bag holds something better for this place.
  final bool better;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final slotType = slot.startsWith('accessory') ? 'accessory' : slot;
    final rarity = item == null
        ? GameRarity.common
        : GameArt.qualityRarity(item!.quality);

    return SizedBox(
      width: 72,
      height: 84,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 52,
            child: Opacity(
              opacity: item == null ? 0.65 : 1.0,
              child: ItemTile(
                picture: GameArt.gear(slot),
                name: s.slotName(slot),
                rarity: rarity,
                // The quality is on the frame; the word for it was crowding the piece.
                fallbackIcon: _slotIcon(slotType),
                onTap: onTap,
              ),
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 15,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: better
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xD9163A1D),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Kit2Colors.mine, width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.arrow_drop_up,
                            size: 13,
                            color: Color(0xFF7BE08A),
                          ),
                          Text(
                            s.betterGear,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF7BE08A),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xC70A1220),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      // The quality shows on the frame only.
                      child: Text(
                        item != null
                            ? s.setName(item!.setKey)
                            : s.slotName(slot),
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ivory,
                        ),
                      ),
                    ),
            ),
          ),
          // The stones sitting in the piece, so the player sees them without opening it.
          if (item != null && item!.gems.isNotEmpty)
            SizedBox(
              height: 11,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final gem in item!.gems)
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        // Grade 1..5 wears the same colours as gear quality, from
                        // config/game/gems.php; one colour table in the whole app.
                        color: gradeColor(gem.grade),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color(0xCC0A1220), width: 0.8),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SlotEquipModal extends StatelessWidget {
  const _SlotEquipModal({required this.slot, required this.slotType});

  final String slot;
  final String slotType;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) return const SizedBox(height: 120);

        final emir = city.emir;
        final current = emir.equippedIn(slot);
        final advisor = GearAdvisor(city);
        final candidates = emir.items
            .where((i) =>
                i.slotType == slotType &&
                i.equippedSlot == null &&
                !i.craftingLocked)
            .toList();
        final cubit = context.read<CityCubit>();

        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFA17283B), Color(0xFC0B141E)],
            ),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: Color(0xCCD9A441), width: 1.8),
            ),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.slotName(slot),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF3CF7A),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (current != null) ...[
                    _InventoryItemCard(
                      item: current,
                      busy: state.busy,
                      slotOverride: slot,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (candidates.isEmpty && current == null)
                    Text(
                      s.noItemsYet,
                      style: const TextStyle(color: AppTheme.sand),
                    )
                  else
                    for (final item in candidates)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _InventoryItemCard(
                          item: item,
                          busy: state.busy,
                          slotOverride: slot,
                          compareTo: _Comparison(
                            current,
                            better: advisor.isBetterThan(item, current),
                          ),
                          onEquipDone: () => Navigator.of(context).pop(),
                        ),
                      ),
                  if (state.actionError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      s.error(state.actionError!.code,
                          network: state.actionError!.isNetwork),
                      style: const TextStyle(color: Color(0xFFFF9A90)),
                    ),
                  ],
                  if (current != null)
                    TextButton(
                      onPressed: state.busy
                          ? null
                          : () async {
                              await cubit.unequipItem(current.id);
                              if (context.mounted) Navigator.of(context).pop();
                            },
                      child: Text(s.unequip),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The worn piece on the other side of a comparison (null = the place is empty).
class _Comparison {
  const _Comparison(this.worn, {required this.better});

  final EmirItemInfo? worn;
  final bool better;
}

/// "Compared to worn": every stat that goes up or down.
class _ComparisonLines extends StatelessWidget {
  const _ComparisonLines({required this.item, required this.to});

  final EmirItemInfo item;
  final _Comparison to;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final change = statChange(item, to.worn);

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0x331D2E40),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: to.better ? const Color(0x9963BD69) : const Color(0x33D9A441),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            to.worn == null ? s.comparedToEmpty : '${s.comparedToWorn}:',
            style: const TextStyle(color: AppTheme.sand, fontSize: 11.5),
          ),
          if (to.better)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.arrow_drop_up,
                  size: 15,
                  color: Color(0xFF7BE08A),
                ),
                Text(
                  s.upgradeMark,
                  style: const TextStyle(
                    color: Color(0xFF7BE08A),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          if (to.worn != null)
            if (change.isEmpty)
              Text(
                s.sameStats,
                style: const TextStyle(color: AppTheme.ivory, fontSize: 11.5),
              )
            else
              for (final e in change.entries)
                Text(
                  '${s.stat(e.key)} ${AppStrings.ltr('${e.value > 0 ? '+' : '−'}${(e.value.abs() * 100).toStringAsFixed(1)}%')}',
                  style: TextStyle(
                    color: e.value > 0
                        ? const Color(0xFF7BE08A)
                        : const Color(0xFFFF9A90),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ],
      ),
    );
  }
}

class _InventoryItemCard extends StatelessWidget {
  const _InventoryItemCard({
    required this.item,
    required this.busy,
    this.slotOverride,
    this.compareTo,
    this.onEquipDone,
  });

  final EmirItemInfo item;
  final bool busy;
  final String? slotOverride;

  /// Worn piece to compare with; null hides the comparison.
  final _Comparison? compareTo;
  final VoidCallback? onEquipDone;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final qColor = qualityColor(item.quality);
    final cubit = context.read<CityCubit>();

    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1A28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: qColor.withValues(alpha: 0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GearIcon(
                slotType: item.slotType,
                qualityColor: qColor,
                fallbackIcon: _slotIcon(item.slotType),
                setKey: item.setKey,
                size: 40,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${s.setName(item.setKey)} · ${s.slotName(item.slotType)} (${s.qualityName(item.quality)})',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: qColor,
                    fontSize: 13,
                  ),
                ),
              ),
              if (item.equippedSlot != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2D4D32),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    s.equipped,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF8FCB92),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final e in item.stats.entries)
                Text(
                  '${s.stat(e.key)} ${AppStrings.ltr('+${(e.value * 100).toStringAsFixed(1)}%')}',
                  style: const TextStyle(
                    color: Color(0xFF8FCB92),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          if (compareTo != null) _ComparisonLines(item: item, to: compareTo!),
          const SizedBox(height: 8),
          // 4 Gem sockets (1..4)
          Row(
            children: [
              for (var socket = 1; socket <= 4; socket++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: Builder(
                    builder: (context) {
                      final gem = item.gemInSocket(socket);
                      final gColor = gem == null
                          ? const Color(0x55D9A441)
                          : qualityColor(
                              _qualityOrder[(gem.grade - 1).clamp(0, 4)],
                            );
                      return GestureDetector(
                        onTap: busy || item.craftingLocked
                            ? null
                            : () => _openSocketPicker(context, item, socket),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: gem == null
                                ? const Color(0xFF0A121C)
                                : gColor.withValues(alpha: 0.25),
                            border: Border.all(color: gColor, width: 1.2),
                          ),
                          child: gem == null
                              ? Icon(Icons.add, size: 15, color: gColor)
                              : Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: GameAssetImage(
                                    assetPath: GameArt.gem(gem.gemKey),
                                    fallback: Icon(Icons.diamond,
                                        size: 15, color: gColor),
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (item.equippedSlot == null && !item.craftingLocked) ...[
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          await cubit.equipItem(item.id, slot: slotOverride);
                          if (onEquipDone != null &&
                              context.mounted &&
                              cubit.state.actionError == null) {
                            onEquipDone!();
                          }
                        },
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFF3CF7A),
                  ),
                  child: Text(s.equip),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => _confirmDismantle(context, cubit, item),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFF9A90),
                  ),
                  child: Text(s.dismantle),
                ),
              ] else if (item.equippedSlot != null && slotOverride == null)
                TextButton(
                  onPressed: busy ? null : () => cubit.unequipItem(item.id),
                  style: TextButton.styleFrom(foregroundColor: AppTheme.sand),
                  child: Text(s.unequip),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ForgeTimerBanner extends StatelessWidget {
  const _ForgeTimerBanner({required this.action, required this.state});

  final ForgeAction action;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final cubit = context.read<CityCubit>();
    final now = state.now ?? DateTime.now().toUtc();
    final left = action.leftAt(now);
    final price = city.rules.speedupPrice(left);
    final starterLeft = city.starterSpeedupsFor(left);

    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1E2E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x99F3CF7A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.handyman, color: Color(0xFFF3CF7A), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${s.crafting}: ${s.setName(action.setKey)} · ${s.slotName(action.slotType)} (${s.qualityName(action.quality)})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ivory,
                    fontSize: 12.5,
                  ),
                ),
              ),
              Text(
                s.formatClock(left),
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF3CF7A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: action.progressAt(now),
              minHeight: 7,
              backgroundColor: const Color(0xFF0A111A),
              color: const Color(0xFFE9A825),
            ),
          ),
          const SizedBox(height: 8),
          if (starterLeft > 0) ...[
            GameButton(
              label: s.beginnerSpeedup(starterLeft),
              icon: Icons.bolt,
              variant: GameButtonVariant.green,
              enabled: !state.busy,
              onTap: () => cubit.speedupForge(action,
                  withGold: false, beginnerFree: true),
            ),
            const SizedBox(height: 8),
          ],
          GameButton(
            label: price == 0 ? s.finishFree : s.finishGold(price),
            icon: Icons.bolt,
            leading: price == 0 ? null : const CurrencyIcon.gold(),
            variant:
                price == 0 ? GameButtonVariant.green : GameButtonVariant.gold,
            enabled: !state.busy && (price == 0 || city.gold >= price),
            onTap: () async {
              final sure = price == 0 ||
                  await confirmGoldSpend(
                    context,
                    what: s.fill('spend_gold_finish',
                        '${s.setName(action.setKey)} · ${s.slotName(action.slotType)}'),
                    price: price,
                    balance: city.gold,
                  );
              if (sure) await cubit.speedupForge(action, withGold: price > 0);
            },
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0A121C),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x33D9A441)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: const Color(0xFFF3CF7A)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.sand, fontSize: 12),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            flex: 0,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadoutsCard extends StatelessWidget {
  const _LoadoutsCard({required this.city, required this.busy});

  final City city;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final emir = city.emir;
    final cubit = context.read<CityCubit>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Kit2Section(s.loadoutsTitle),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: _box(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (emir.loadoutSlots < emir.loadoutMaxSlots) ...[
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: busy || city.gold < emir.loadoutUnlockGold
                          ? null
                          : () async {
                              final sure = await confirmGoldSpend(
                                context,
                                what: s.get('spend_gold_loadout'),
                                price: emir.loadoutUnlockGold,
                                balance: city.gold,
                              );
                              if (sure) await cubit.unlockLoadout();
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: Kit2Colors.title,
                        textStyle: const TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          fontWeight: FontWeight.w800,
                        ),
                        minimumSize: const Size(0, 30),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const CurrencyIcon.gold(),
                      label: Text(s.unlockLoadout(emir.loadoutUnlockGold)),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var idx = 1; idx <= emir.loadoutSlots; idx++)
                    Builder(
                      builder: (context) {
                        final saved = emir.loadoutAt(idx);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A121C),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0x55D9A441)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                saved?.name ?? '#$idx',
                                style: const TextStyle(
                                  color: AppTheme.ivory,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (saved != null)
                                GestureDetector(
                                  onTap: busy
                                      ? null
                                      : () => cubit.applyLoadout(idx),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 11),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF2F6F36),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      s.applyLoadout,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: busy
                                    ? null
                                    : () => _saveLoadout(
                                        context, cubit, idx, saved?.name),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 11),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF284361),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    s.saveLoadout,
                                    style: const TextStyle(
                                      color: AppTheme.ivory,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              _SetBonusTotal(emir: emir, sets: city.forge.sets),
            ],
          ),
        ),
      ],
    );
  }
}

/// What the equipped pieces give, added up across the sets in play, under the ready
/// loadouts so a player sees what a loadout is worth before applying it.
class _SetBonusTotal extends StatelessWidget {
  const _SetBonusTotal({required this.emir, required this.sets});

  final EmirInfo emir;
  final List<ForgeSetInfo> sets;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final totals = <String, double>{};
    for (final entry in emir.setCounts.entries) {
      final set = sets.where((x) => x.key == entry.key).firstOrNull;
      if (set == null) continue;
      // EmirService::gearBonusesFor adds every threshold the player reached (2, then
      // 4, then 6), not only the highest one. Same here, or the screen lies.
      for (final threshold in set.setBonuses.entries) {
        if (entry.value < threshold.key) continue;
        for (final stat in threshold.value.entries) {
          totals[stat.key] = (totals[stat.key] ?? 0) + stat.value;
        }
      }
    }
    if (totals.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0A121C),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x33D9A441)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.setBonusTotal,
            style: const TextStyle(
              color: Kit2Colors.title,
              fontWeight: FontWeight.w900,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 3),
          Wrap(
            spacing: 10,
            runSpacing: 2,
            children: [
              for (final stat in totals.entries)
                Text(
                  '${s.stat(stat.key)} ${AppStrings.ltr('+${(stat.value * 100).round()}%')}',
                  style: const TextStyle(
                    color: Kit2Colors.mine,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---- Actions that can't be undone ask first.

String _neighbourQuality(String quality, int step) => _qualityOrder[
    (_qualityOrder.indexOf(quality) + step).clamp(0, _qualityOrder.length - 1)];

Future<void> _confirmReset(BuildContext context, CityCubit cubit) async {
  final s = AppStrings.of(context);
  final sure = await confirmAction(
    context,
    title: s.get('reset_skills'),
    message: '${s.get('reset_confirm')}\n${s.get('reset_confirm_free')}',
    confirmLabel: s.get('reset'),
  );
  if (sure) await cubit.resetEmirSkills();
}

Future<void> _confirmMerge(
    BuildContext context, CityCubit cubit, MaterialStack mat) async {
  final s = AppStrings.of(context);
  final forge = cubit.state.city?.forge ?? const ForgeInfo();
  final name = s.materialName(mat.materialKey);
  final text = s.fillAll('merge_confirm', {
    'count': forge.mergeRatio,
    'from': '$name (${s.qualityName(mat.quality)})',
    'to': '$name (${s.qualityName(_neighbourQuality(mat.quality, 1))})',
  });
  final sure = await confirmAction(
    context,
    title: s.get('merge'),
    message: '$text\n${s.fill('merge_material_note', forge.splitRatio)}',
    confirmLabel: s.get('merge'),
  );
  if (!sure) return;
  await cubit.mergeMaterial(materialKey: mat.materialKey, quality: mat.quality);
}

Future<void> _confirmSplit(
    BuildContext context, CityCubit cubit, MaterialStack mat) async {
  final s = AppStrings.of(context);
  final forge = cubit.state.city?.forge ?? const ForgeInfo();
  final name = s.materialName(mat.materialKey);
  final sure = await confirmAction(
    context,
    title: s.get('split'),
    message: s.fillAll('split_confirm', {
      'count': forge.splitRatio,
      'from': '$name (${s.qualityName(mat.quality)})',
      'to': '$name (${s.qualityName(_neighbourQuality(mat.quality, -1))})',
      'n': forge.mergeRatio,
    }),
    confirmLabel: s.get('split'),
  );
  if (!sure) return;
  await cubit.splitMaterial(materialKey: mat.materialKey, quality: mat.quality);
}

Future<void> _confirmGemMerge(
    BuildContext context, CityCubit cubit, GemStack gem) async {
  final s = AppStrings.of(context);
  final forge = cubit.state.city?.forge ?? const ForgeInfo();
  final name = s.gemName(gem.gemKey);
  final text = s.fillAll('merge_confirm', {
    'count': forge.gemMergeRatio,
    'from': '$name (${s.gemGrade(gem.grade)})',
    'to': '$name (${s.gemGrade(gem.grade + 1)})',
  });
  final sure = await confirmAction(
    context,
    title: s.get('merge'),
    message: '$text\n${s.get('merge_gem_note')}',
    confirmLabel: s.get('merge'),
  );
  if (sure) await cubit.mergeGem(gemKey: gem.gemKey, grade: gem.grade);
}

Future<void> _confirmDismantle(
    BuildContext context, CityCubit cubit, EmirItemInfo item) async {
  final s = AppStrings.of(context);
  final forge = cubit.state.city?.forge ?? const ForgeInfo();
  final sure = await confirmAction(
    context,
    title: s.dismantle,
    message: s.fillAll('dismantle_confirm', {
      'name': '${s.slotName(item.slotType)} · ${s.setName(item.setKey)}'
          ' · ${s.qualityName(item.quality)}',
      'percent': (forge.dismantleReturn * 100).round(),
    }),
    confirmLabel: s.dismantle,
  );
  if (sure) await cubit.dismantleItem(item.id);
}

/// Only a slot that already holds a loadout asks: an empty one loses nothing.
Future<void> _saveLoadout(BuildContext context, CityCubit cubit, int slotIndex,
    String? savedName) async {
  final s = AppStrings.of(context);
  final sure = savedName == null ||
      await confirmAction(
        context,
        title: s.get('overwrite_loadout'),
        message: s.fillAll('overwrite_confirm', {'name': savedName}),
        confirmLabel: s.get('replace'),
      );
  if (!sure) return;
  await cubit.saveLoadout(
      slotIndex: slotIndex, name: savedName ?? 'طقم $slotIndex');
}

void _openSocketPicker(BuildContext context, EmirItemInfo item, int socket) {
  final cubit = context.read<CityCubit>();
  final s = AppStrings.of(context);
  final current = item.gemInSocket(socket);
  final gems = cubit.state.city?.emir.gems ?? const <GemStack>[];

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF0E1A28),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${s.gemsTab} · #$socket',
              style: const TextStyle(
                color: Color(0xFFF3CF7A),
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 10),
            if (current != null)
              ListTile(
                leading: GameAssetImage(
                  assetPath: GameArt.gem(current.gemKey),
                  width: 36,
                  height: 36,
                  fallback: const Icon(Icons.diamond, color: Color(0xFFF3CF7A)),
                ),
                title: Text(
                  '${s.gemName(current.gemKey)} · ${s.gemGrade(current.grade)}',
                  style: const TextStyle(color: AppTheme.ivory),
                ),
                trailing: TextButton(
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    cubit.unsocketGem(itemId: item.id, socket: socket);
                  },
                  child: Text(s.removeGem),
                ),
              ),
            if (gems.isEmpty && current == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  s.noGemsYet,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.sand),
                ),
              )
            else
              for (final g in gems)
                ListTile(
                  leading: GameAssetImage(
                    assetPath: GameArt.gem(g.gemKey),
                    width: 36,
                    height: 36,
                    fallback: Icon(
                      Icons.diamond,
                      color: qualityColor(
                        _qualityOrder[(g.grade - 1).clamp(0, 4)],
                      ),
                    ),
                  ),
                  title: Text(
                    '${s.gemName(g.gemKey)} · ${s.gemGrade(g.grade)} (×${g.quantity})',
                    style: const TextStyle(color: AppTheme.ivory),
                  ),
                  subtitle: Text(
                    '${s.stat(g.stat)} ${AppStrings.ltr('+${(g.bonus * 100).toStringAsFixed(1)}%')}',
                    style: const TextStyle(color: Color(0xFF8FCB92)),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    cubit.socketGem(
                      itemId: item.id,
                      socket: socket,
                      gemKey: g.gemKey,
                      grade: g.grade,
                    );
                  },
                ),
          ],
        ),
      ),
    ),
  );
}
