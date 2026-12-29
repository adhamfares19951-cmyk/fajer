import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/emir_portrait.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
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
const _slotTypes = ['head', 'chest', 'weapon', 'gloves', 'boots', 'accessory'];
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
  String _selectedSet = 'zahra_builders';
  String _selectedSlotType = 'head';
  String _selectedQuality = 'grey';
  int? _selectedBaseItemId;

  /// Above grey, crafting uses up a piece the player already owns, so it asks first.
  Future<void> _craft(String? prevQuality) async {
    final s = AppStrings.of(context);
    final cubit = context.read<CityCubit>();
    final setKey = _selectedSet;
    final slotType = _selectedSlotType;
    final quality = _selectedQuality;
    final baseItemId = _selectedBaseItemId;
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

    return GameScreenScaffold(
      bgKey: _tab == EmirForgeTab.forge ? 'forge' : 'emir',
      scrimOpacity: 0.32,
      body: BlocBuilder<CityCubit, CityState>(
        builder: (context, state) {
          final city = state.city;
          if (city == null) {
            return const Center(child: CircularProgressIndicator());
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _EmirHeader(
                title: s.emirTab,
                subtitle:
                    '${s.level} ${city.emir.level}/${city.emir.maxLevel} · ${s.power} ${s.compactAmount(city.power)}',
                gold: city.gold,
                onClose: () => Navigator.of(context).pop(),
                onInfo: widget.onCityInfo,
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 10),
                child: GameTabs<EmirForgeTab>(
                  current: _tab,
                  items: [
                    (EmirForgeTab.emir, s.emirTab, Icons.person),
                    (EmirForgeTab.skills, s.skillsTab, Icons.auto_fix_high),
                    (EmirForgeTab.forge, s.forgeTab, Icons.handyman),
                    (EmirForgeTab.inventory, s.inventoryTab, Icons.inventory_2),
                  ],
                  onChanged: (t) {
                    context.read<CityCubit>().clearActionError();
                    setState(() => _tab = t);
                  },
                ),
              ),
              if (state.actionError != null)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 8),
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
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------- Tab 1: Emir & 8 Slots

  Widget _buildEmirTab(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final emir = city.emir;
    final advisor = GearAdvisor(city);
    final xpRatio =
        emir.xpNext <= 0 ? 1.0 : (emir.xp / emir.xpNext).clamp(0.0, 1.0);

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Emir Level / XP / Energy card (Stamina hidden until Phase 2 Campaign/Arena)
          GamePanel.card(
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      '${s.level} ${emir.level}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF3CF7A),
                        fontSize: 15,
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
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: xpRatio,
                    minHeight: 7,
                    backgroundColor: const Color(0xFF0A111A),
                    color: const Color(0xFFD9A441),
                  ),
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
                    GameButton(
                      label: s.bonusBreakdownTitle,
                      icon: Icons.bar_chart,
                      height: 38,
                      onTap: () => showBonusBreakdownScreen(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 8 Equipment Slots around Emir portrait
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  children: [
                    for (final slot in _leftSlots)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _SlotTile(
                          slot: slot,
                          item: emir.equippedIn(slot),
                          better: advisor.hasBetterFor(slot),
                          onTap: () => _openSlotPicker(context, slot),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  children: [
                    Container(
                      width: 112,
                      height: 152,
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
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: const EmirPortrait(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      city.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ivory,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    for (final slot in _rightSlots)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _SlotTile(
                          slot: slot,
                          item: emir.equippedIn(slot),
                          better: advisor.hasBetterFor(slot),
                          onTap: () => _openSlotPicker(context, slot),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          // Loadouts (الأطقم الجاهزة)
          const SizedBox(height: 10),
          _LoadoutsCard(city: city, busy: state.busy),
          // Active Set Bonuses
          if (emir.setCounts.isNotEmpty) ...[
            const SizedBox(height: 10),
            GamePanel.card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.setBonuses,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFF3CF7A),
                    ),
                  ),
                  const SizedBox(height: 8),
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
                                  ? const Color(0xFF8FCB92)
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
        ],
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

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 24),
      children: [
        // Points & Reset header
        Container(
          padding: const EdgeInsetsDirectional.all(12),
          decoration: _box(),
          child: Row(
            children: [
              const Icon(Icons.auto_fix_high, color: Color(0xFFF3CF7A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.skillPointsLeft(skills.availablePoints),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ivory,
                    fontSize: 14,
                  ),
                ),
              ),
              // The server only knows the free weekly reset: no button in between.
              if (skills.spentPoints > 0 && freeResetReady)
                TextButton(
                  onPressed:
                      state.busy ? null : () => _confirmReset(context, cubit),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF8FCB92),
                  ),
                  child: Text(s.resetFree),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Active skills
        for (final act in skills.active)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Builder(
              builder: (context) {
                final unlocked = skills.stageUnlocked(act.stage);
                final isActive =
                    act.activeUntil != null && act.activeUntil!.isAfter(now);
                final cdLeft = act.readyAt == null || !act.readyAt!.isAfter(now)
                    ? Duration.zero
                    : act.readyAt!.difference(now);
                final ready =
                    unlocked && cdLeft == Duration.zero && !state.busy;

                return Container(
                  padding: const EdgeInsetsDirectional.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF132234),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isActive
                          ? const Color(0xFF56AD5E)
                          : const Color(0x66D9A441),
                    ),
                  ),
                  child: Row(
                    children: [
                      GameAssetImage(
                        assetPath: GameArt.emirSkill(act.key),
                        width: 34,
                        height: 34,
                        borderRadius: BorderRadius.circular(8),
                        fallback: Icon(
                          Icons.flash_on,
                          color: unlocked
                              ? const Color(0xFFF3CF7A)
                              : AppTheme.sand,
                        ),
                      ),
                      const SizedBox(width: 8),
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
                                    ? const Color(0xFF8FCB92)
                                    : AppTheme.sand,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GameButton(
                        label: s.activateSkill,
                        height: 38,
                        onTap: ready
                            ? () => cubit.activateEmirSkill(act.key)
                            : null,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 8),
        // Passive stages I, II, III
        for (final stage in [1, 2, 3]) ...[
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 6, bottom: 6),
            child: Row(
              children: [
                Text(
                  s.stageLabel(stage),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF3CF7A),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(width: 8),
                if (!skills.stageUnlocked(stage))
                  const Icon(Icons.lock, size: 15, color: AppTheme.sand),
              ],
            ),
          ),
          for (final node in skills.nodes.where((n) => n.stage == stage))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 12, vertical: 10),
                decoration: _box(),
                child: Row(
                  children: [
                    GameAssetImage(
                      assetPath: GameArt.emirSkill(node.key),
                      width: 34,
                      height: 34,
                      borderRadius: BorderRadius.circular(8),
                      fallback: const Icon(Icons.auto_fix_high,
                          size: 20, color: Color(0xFFF3CF7A)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.emirSkillName(node.key)} (${node.level}/${node.maxLevel})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ivory,
                            ),
                          ),
                          Text(
                            '${s.stat(node.stat)} ${AppStrings.ltr('+${(node.level * node.perLevel * 100).toStringAsFixed(1)}%')}',
                            style: const TextStyle(
                              color: Color(0xFF8FCB92),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: !state.busy &&
                              skills.availablePoints > 0 &&
                              skills.stageUnlocked(stage) &&
                              node.level < node.maxLevel
                          ? () => cubit.upgradeEmirSkill(node.key)
                          : null,
                      icon: const Icon(Icons.add_circle),
                      color: const Color(0xFFF3CF7A),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------- Tab 3: Forge

  Widget _buildForgeTab(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final forge = city.forge;
    final emir = city.emir;
    final sets = forge.sets;
    final setInfo =
        forge.setInfo(_selectedSet) ?? (sets.isEmpty ? null : sets.first);
    final qInfo = forge.qualityInfo(_selectedQuality);
    final prevQuality = _previousQuality(_selectedQuality);

    final matchingBaseItems = prevQuality == null
        ? const <EmirItemInfo>[]
        : emir.items
            .where((i) =>
                i.setKey == _selectedSet &&
                i.slotType == _selectedSlotType &&
                i.quality == prevQuality &&
                i.equippedSlot == null &&
                !i.craftingLocked)
            .toList();

    if (prevQuality == null) {
      _selectedBaseItemId = null;
    } else if (matchingBaseItems.isNotEmpty &&
        !matchingBaseItems.any((i) => i.id == _selectedBaseItemId)) {
      _selectedBaseItemId = matchingBaseItems.first.id;
    } else if (matchingBaseItems.isEmpty) {
      _selectedBaseItemId = null;
    }

    final hasMaterials = setInfo != null &&
        setInfo.recipeMaterials.entries.every(
          (e) => emir.materialQty(e.key, _selectedQuality) >= e.value,
        );
    final cost = qInfo == null
        ? const <String, int>{}
        : {'stone': qInfo.stone, 'dinar': qInfo.dinar};
    final hasResources = state.canAfford(cost);
    final hasBase = prevQuality == null || _selectedBaseItemId != null;
    final canCraft = forge.level >= 1 &&
        !forge.busy &&
        qInfo != null &&
        qInfo.enabled &&
        hasMaterials &&
        hasResources &&
        hasBase &&
        !state.busy;

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (forge.actions.isNotEmpty) ...[
            _ForgeTimerBanner(action: forge.actions.first, state: state),
            const SizedBox(height: 12),
          ],
          if (forge.level < 1)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: _box(),
              child: RequirementLine(
                text: s.error('no_forge'),
                to: const CityDestination.building('forge'),
              ),
            ),
          // 7 Sets selector
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final set in sets)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      selected: _selectedSet == set.key,
                      onSelected: (_) => setState(() => _selectedSet = set.key),
                      backgroundColor: const Color(0xFF0E1A28),
                      selectedColor: const Color(0xFF284361),
                      side: BorderSide(
                        color: _selectedSet == set.key
                            ? const Color(0xFFF3CF7A)
                            : const Color(0x44D9A441),
                      ),
                      label: Text(
                        s.setName(set.key),
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (setInfo != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsetsDirectional.all(10),
              decoration: _box(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.setName(setInfo.key)} · ${s.enemyName(setInfo.enemy)}',
                    style: const TextStyle(
                      color: Color(0xFFF3CF7A),
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final b in setInfo.setBonuses.entries)
                    Text(
                      '${s.piecesCount(b.key)}: ${b.value.entries.map((e) => '${s.stat(e.key)} ${AppStrings.ltr('+${(e.value * 100).round()}%')}').join(' · ')}',
                      style: const TextStyle(
                        color: Color(0xFF8FCB92),
                        fontSize: 11.5,
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          // Slot type chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final st in _slotTypes)
                ChoiceChip(
                  selected: _selectedSlotType == st,
                  onSelected: (_) => setState(() => _selectedSlotType = st),
                  backgroundColor: const Color(0xFF0E1A28),
                  selectedColor: const Color(0xFF284361),
                  side: BorderSide(
                    color: _selectedSlotType == st
                        ? const Color(0xFFF3CF7A)
                        : const Color(0x44D9A441),
                  ),
                  label: Text(
                    s.slotName(st),
                    style: const TextStyle(color: AppTheme.ivory, fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Quality selector (grey..gold + disabled red)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final q in forge.qualities)
                ChoiceChip(
                  selected: _selectedQuality == q.key,
                  onSelected: q.enabled
                      ? (_) => setState(() => _selectedQuality = q.key)
                      : null,
                  backgroundColor: const Color(0xFF0E1A28),
                  selectedColor: qualityColor(q.key).withValues(alpha: 0.35),
                  side: BorderSide(
                    color: _selectedQuality == q.key
                        ? qualityColor(q.key)
                        : qualityColor(q.key).withValues(alpha: 0.45),
                  ),
                  label: Text(
                    q.enabled
                        ? s.qualityName(q.key)
                        : '${s.qualityName(q.key)} (${s.phase2Locked})',
                    style: TextStyle(
                      color: q.enabled ? AppTheme.ivory : AppTheme.sand,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Recipe details
          if (setInfo != null && qInfo != null)
            Container(
              padding: const EdgeInsetsDirectional.all(12),
              decoration: _box(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (prevQuality != null) ...[
                    Text(
                      s.selectBaseItem,
                      style: const TextStyle(
                        color: AppTheme.sand,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (matchingBaseItems.isEmpty)
                      Text(
                        s.noBaseItem,
                        style: const TextStyle(
                          color: Color(0xFFFF9A90),
                          fontSize: 12,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final item in matchingBaseItems)
                            ChoiceChip(
                              selected: _selectedBaseItemId == item.id,
                              onSelected: (_) =>
                                  setState(() => _selectedBaseItemId = item.id),
                              label: Text(
                                '${s.qualityName(item.quality)} #${item.id}',
                                style: const TextStyle(color: AppTheme.ivory),
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 10),
                  ],
                  // 4 Materials required
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in setInfo.recipeMaterials.entries)
                        Builder(
                          builder: (context) {
                            final have =
                                emir.materialQty(e.key, _selectedQuality);
                            final ok = have >= e.value;
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppTheme.ink,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: ok
                                      ? qualityColor(_selectedQuality)
                                      : const Color(0xFFD9534F),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GameAssetImage(
                                    assetPath: GameArt.material(e.key),
                                    width: 26,
                                    height: 26,
                                    fallback: Icon(_materialIcon(e.key),
                                        size: 15,
                                        color: qualityColor(_selectedQuality)),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${s.materialName(e.key)} $have/${e.value}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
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
                  const SizedBox(height: 10),
                  // Stone + Dinar + Duration
                  Row(
                    children: [
                      const ResourceIcon('stone'),
                      const SizedBox(width: 4),
                      Text(
                        s.compactAmount(qInfo.stone,
                            rounding: CompactRounding.ceil),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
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
                          fontWeight: FontWeight.w700,
                          color: state.amountOfType('dinar') >= qInfo.dinar
                              ? AppTheme.ivory
                              : const Color(0xFFFF7A70),
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.schedule,
                          size: 15, color: AppTheme.sand),
                      const SizedBox(width: 4),
                      Text(
                        s.formatClock(Duration(seconds: qInfo.craftSeconds)),
                        style: const TextStyle(
                          color: Color(0xFFF3CF7A),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  if (forge.level >= 1) ...[
                    if (qInfo.enabled && qInfo.emirLevel > emir.level)
                      RequirementLine(
                        icon: Icons.info_outline,
                        text: s.emirLevelNeeded(qInfo.emirLevel),
                      ),
                    if (!hasBase) RequirementLine(text: s.basePieceNeeded),
                    if (!hasMaterials)
                      RequirementLine(
                        text: s.materialsMissing,
                        to: CityDestination.map,
                      ),
                    MissingResources(cost: cost, state: state),
                  ],
                  const SizedBox(height: 14),
                  GameButton(
                    label: s.craft,
                    icon: Icons.handyman,
                    enabled: canCraft,
                    onTap: () => _craft(prevQuality),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String? _previousQuality(String q) {
    final idx = _qualityOrder.indexOf(q);
    return idx > 0 ? _qualityOrder[idx - 1] : null;
  }

  // ---------------------------------------------------------------- Tab 3: Inventory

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

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 24),
      children: [
        // Chests card (Starter + Daily), each with a look at what is inside.
        Container(
          padding: const EdgeInsetsDirectional.all(12),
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
                    label: dailyReady
                        ? s.dailyChest
                        : s.formatClock(dailyLeft),
                    icon: Icons.inventory_2,
                    variant: GameButtonVariant.green,
                    enabled: dailyReady && !state.busy,
                    onTap: () => cubit.claimDailyChest(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Sub-switch: Materials / Gems / Gear
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                selected: _inventorySegment == 0,
                onSelected: (_) => setState(() => _inventorySegment = 0),
                label: Center(
                  child: Text(
                    '${s.materialsTab} (${emir.materials.length})',
                    style: const TextStyle(color: AppTheme.ivory, fontSize: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ChoiceChip(
                selected: _inventorySegment == 1,
                onSelected: (_) => setState(() => _inventorySegment = 1),
                label: Center(
                  child: Text(
                    '${s.gemsTab} (${emir.gems.length})',
                    style: const TextStyle(color: AppTheme.ivory, fontSize: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: ChoiceChip(
                selected: _inventorySegment == 2,
                onSelected: (_) => setState(() => _inventorySegment = 2),
                label: Center(
                  child: Text(
                    '${s.gearTab} (${emir.items.length})',
                    style: const TextStyle(color: AppTheme.ivory, fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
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
          else
            for (final mat in emir.materials)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1A28),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: qualityColor(mat.quality).withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    children: [
                      GameAssetImage(
                        assetPath: GameArt.material(mat.materialKey),
                        width: 44,
                        height: 44,
                        fallback: Icon(_materialIcon(mat.materialKey),
                            color: qualityColor(mat.quality), size: 22),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s.materialName(mat.materialKey)} · ${s.qualityName(mat.quality)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ivory,
                              ),
                            ),
                            Text(
                              '×${s.exactAmount(mat.quantity)}',
                              style: TextStyle(
                                color: qualityColor(mat.quality),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (mat.quality != 'gold' && mat.quantity >= 4)
                        TextButton(
                          onPressed: state.busy
                              ? null
                              : () => _confirmMerge(context, cubit, mat),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFF3CF7A),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: Text(s.merge4),
                        ),
                      if (mat.quality != 'grey' && mat.quantity >= 1)
                        TextButton(
                          onPressed: state.busy
                              ? null
                              : () => _confirmSplit(context, cubit, mat),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF8FCB92),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: Text(s.split3),
                        ),
                    ],
                  ),
                ),
              ),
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
          else
            for (final gem in emir.gems)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1A28),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: qualityColor(
                        _qualityOrder[(gem.grade - 1).clamp(0, 4)],
                      ).withValues(alpha: 0.75),
                    ),
                  ),
                  child: Row(
                    children: [
                      GameAssetImage(
                        assetPath: GameArt.gem(gem.gemKey),
                        width: 44,
                        height: 44,
                        fallback: Icon(
                          Icons.diamond,
                          color: qualityColor(
                            _qualityOrder[(gem.grade - 1).clamp(0, 4)],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s.gemName(gem.gemKey)} · ${s.gemGrade(gem.grade)} (×${gem.quantity})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ivory,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${s.stat(gem.stat)} ${AppStrings.ltr('+${(gem.bonus * 100).toStringAsFixed(1)}%')}',
                              style: const TextStyle(
                                color: Color(0xFF8FCB92),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (gem.grade < 5 && gem.quantity >= 3)
                        TextButton(
                          onPressed: state.busy
                              ? null
                              : () => _confirmGemMerge(context, cubit, gem),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFF3CF7A),
                          ),
                          child: Text(s.merge3),
                        ),
                    ],
                  ),
                ),
              ),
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
          else
            for (final item in emir.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _InventoryItemCard(
                  item: item,
                  busy: state.busy,
                  compareTo: item.equippedSlot != null || item.craftingLocked
                      ? null
                      : _Comparison(
                          advisor.wornCounterpart(item),
                          better: advisor.isUpgrade(item),
                        ),
                ),
              ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- Sub-widgets

BoxDecoration _box() => BoxDecoration(
      color: const Color(0xFF0E1A28),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x44D9A441)),
    );

class _EmirHeader extends StatelessWidget {
  const _EmirHeader({
    required this.title,
    required this.subtitle,
    required this.gold,
    required this.onClose,
    this.onInfo,
  });

  final String title;
  final String subtitle;
  final int gold;
  final VoidCallback onClose;
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x44D9A441))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: onClose,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF152538),
                border: Border.all(color: const Color(0x88D9A441)),
              ),
              child: const Icon(Icons.arrow_back_ios_new,
                  size: 17, color: Color(0xFFF3CF7A)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              children: [
                GameTitleRibbon(title: title),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppTheme.sand, fontSize: 11.5),
                ),
              ],
            ),
          ),
          if (onInfo != null)
            IconButton(
              onPressed: onInfo,
              icon: const Icon(Icons.info_outline, color: AppTheme.sand),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF142233),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x88D9A441)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CurrencyIcon.gold(size: 17),
                const SizedBox(width: 4),
                Text(
                  s.exactAmount(gold),
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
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

class _SlotTile extends StatelessWidget {
  const _SlotTile(
      {required this.slot,
      required this.item,
      required this.onTap,
      this.better = false});

  final String slot;
  final EmirItemInfo? item;

  /// The bag holds something better for this place.
  final bool better;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final qColor =
        item == null ? const Color(0x55D9A441) : qualityColor(item!.quality);

    return GestureDetector(
      onTap: onTap,
      child: GamePanel.card(
        frame: 11,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
        child: Row(
          children: [
            GearIcon(
              slotType: slot,
              qualityColor: qColor,
              fallbackIcon: _slotIcon(slot),
              setKey: item?.setKey,
              size: 36,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      s.slotName(slot),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ivory,
                      ),
                    ),
                  ),
                  if (item != null)
                    Text(
                      s.setName(item!.setKey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: qColor,
                      ),
                    ),
                  if (better)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '▲ ${s.betterGear}',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF7BE08A),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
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
            Text(
              '▲ ${s.upgradeMark}',
              style: const TextStyle(
                color: Color(0xFF7BE08A),
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
              ),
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

    return GamePanel.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.layers, size: 18, color: Color(0xFFF3CF7A)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.loadoutsTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF3CF7A),
                  ),
                ),
              ),
              if (emir.loadoutSlots < emir.loadoutMaxSlots)
                Flexible(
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
                        foregroundColor: const Color(0xFFF3CF7A),
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const CurrencyIcon.gold(),
                      label: Text(s.unlockLoadout(emir.loadoutUnlockGold)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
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
                              onTap:
                                  busy ? null : () => cubit.applyLoadout(idx),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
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
                                  horizontal: 7, vertical: 2),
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
