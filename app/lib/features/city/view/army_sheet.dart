import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import 'battle_screen.dart';
import 'guide_spotlight.dart';
import 'requirement_line.dart';
import 'troop_count_field.dart';

enum ArmyTab { overview, train, siege, heal }

IconData troopIcon(String type) => switch (type) {
      'infantry' => Icons.shield,
      'archer' => Icons.gps_fixed,
      'cavalry' => Icons.bolt,
      'siege' => Icons.precision_manufacturing,
      _ => Icons.groups,
    };

/// Opens the Army / Barracks / Hospital full-screen `Kit2Screen` (Screens 4 & 33).
/// Stays live as timers tick.
Future<void> showArmySheet(
  BuildContext context, {
  ArmyTab initialTab = ArmyTab.overview,
}) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _ArmyFullScreen(initialTab: initialTab),
      ),
    ),
  );
}

class _ArmyFullScreen extends StatefulWidget {
  const _ArmyFullScreen({required this.initialTab});

  final ArmyTab initialTab;

  @override
  State<_ArmyFullScreen> createState() => _ArmyFullScreenState();
}

class _ArmyFullScreenState extends State<_ArmyFullScreen> {
  late ArmyTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        final title = _tab == ArmyTab.heal
            ? s.building('hospital')
            : s.building('barracks');
        final interior = GameArt.buildingInterior(
          _tab == ArmyTab.heal ? 'hospital' : 'barracks',
        );

        return Kit2Screen(
          title: title,
          trailing: city == null ? null : Kit2GoldBalance(gold: city.gold),
          body: Stack(
            children: [
              if (interior != null)
                Positioned.fill(
                  child: GameAssetImage(
                    assetPath: interior,
                    fit: BoxFit.cover,
                    decodeWidth: MediaQuery.sizeOf(context).width,
                    fallback: const SizedBox.shrink(),
                  ),
                ),
              Positioned.fill(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.62)),
              ),
              ArmySheet(
                initialTab: _tab,
                fullScreen: true,
                onTabChanged: (t) {
                  if (_tab != t) setState(() => _tab = t);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class ArmySheet extends StatefulWidget {
  const ArmySheet({
    super.key,
    this.initialTab = ArmyTab.overview,
    this.fullScreen = false,
    this.onTabChanged,
  });

  final ArmyTab initialTab;
  final bool fullScreen;
  final ValueChanged<ArmyTab>? onTabChanged;

  @override
  State<ArmySheet> createState() => _ArmySheetState();
}

class _ArmySheetState extends State<ArmySheet> {
  late ArmyTab _tab = widget.initialTab;
  String _selectedType = 'infantry';
  int _selectedTier = 1;
  int _trainCount = 100;

  String? _healType;
  int? _healTier;
  int _healCount = 1;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) return const SizedBox(height: 120);

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 0),
              child: Kit2Tabs<ArmyTab>(
                current: _tab,
                items: [
                  (value: ArmyTab.overview, label: s.armyOverview, count: 0),
                  (value: ArmyTab.train, label: s.trainTroops, count: 0),
                  (value: ArmyTab.siege, label: s.siegeTab, count: 0),
                  (
                    value: ArmyTab.heal,
                    label: s.healTroops,
                    count: city.totalWounded,
                  ),
                ],
                onChanged: (t) {
                  context.read<CityCubit>().clearActionError();
                  setState(() => _tab = t);
                  widget.onTabChanged?.call(t);
                },
              ),
            ),
            const SizedBox(height: 10),
            if (_tab == ArmyTab.overview) ...[
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
                child: _buildTotals(s, city),
              ),
              const SizedBox(height: 10),
            ],
            Expanded(
              child: SingleChildScrollView(
                // A new tab starts from its top.
                key: ValueKey(_tab),
                padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (city.hungry) ...[
                      _HungryBanner(text: s.hungryWarning),
                      const SizedBox(height: 12),
                    ],
                    switch (_tab) {
                      ArmyTab.overview => _buildOverview(context, state, city),
                      ArmyTab.train => _buildTrain(context, state, city),
                      ArmyTab.siege => _buildSiege(context, state, city),
                      ArmyTab.heal => _buildHeal(context, state, city),
                    },
                    if (state.actionError != null) ...[
                      const SizedBox(height: 12),
                      _ArmyErrorBox(
                        text: s.error(
                          state.actionError!.code,
                          network: state.actionError!.isNetwork,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );

        if (widget.fullScreen) return content;

        return SafeArea(
          // One height for all tabs, so the tabs don't jump under the finger.
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .84,
            child: content,
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------- Overview

  Widget _buildTotals(AppStrings s, City city) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.groups,
            label: s.totalTroops,
            value: s.compactAmount(city.totalTroops),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatCard(
            icon: Icons.local_hospital,
            label: s.woundedTroops,
            value: s.compactAmount(city.totalWounded),
            highlight: city.totalWounded > 0,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatCard(
            icon: Icons.grass,
            label: s.upkeep,
            value: '${AppStrings.ltr('-${_upkeepText(s, city.army.upkeepPerHour)}')}${s.perHour}',
          ),
        ),
      ],
    );
  }

  Widget _buildOverview(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final army = city.army;
    final activeTroops =
        city.troops.where((t) => t.count > 0 || t.wounded > 0).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final action in army.trainActions) ...[
          const SizedBox(height: 12),
          _TroopTimerCard(
            action: action,
            state: state,
            title: s.trainingInProgress,
          ),
        ],
        for (final action in army.healActions) ...[
          const SizedBox(height: 12),
          _TroopTimerCard(
            action: action,
            state: state,
            title: action.troopType == 'siege'
                ? s.repairingInProgress
                : s.healingInProgress,
          ),
        ],
        const SizedBox(height: 12),
        GamePanel.card(
          child: Wrap(
            spacing: 16,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                '${s.rallyMarchCapLabel}: ${AppStrings.ltr(s.compactAmount(city.army.marchCap))}',
                key: const ValueKey('army_march_cap_text'),
                style: const TextStyle(
                  color: AppTheme.gold,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
              Text(
                '${s.defenseLineCapLabel}: ${AppStrings.ltr(s.compactAmount(city.army.defenseLineCap))}',
                key: const ValueKey('army_defense_line_cap_text'),
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GameButton(
          label: s.battleSim,
          icon: Icons.play_arrow,
          onTap: () {
            final nav = Navigator.of(context);
            final cubit = context.read<CityCubit>();
            nav.pop();
            nav.push<void>(
              MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => BlocProvider.value(
                  value: cubit,
                  child: const BattleScreen(),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        if (activeTroops.isEmpty)
          GamePanel.card(
            child: Column(
              children: [
                const Icon(Icons.shield_outlined,
                    size: 36, color: AppTheme.sand),
                const SizedBox(height: 8),
                Text(
                  s.noTroopsYet,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.sand),
                ),
                const SizedBox(height: 12),
                GameButton(
                  label: s.trainTroops,
                  icon: Icons.military_tech,
                  onTap: () => setState(() => _tab = ArmyTab.train),
                ),
              ],
            ),
          )
        else
          for (final stack in activeTroops)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: GamePanel.card(
                child: Row(
                  children: [
                    GameAssetImage(
                      assetPath:
                          GameArt.troopTier(stack.type, stack.tier),
                      width: 60,
                      height: 60,
                      fallback: Icon(troopIcon(stack.type),
                          color: AppTheme.gold, size: 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stack.type == 'siege'
                                ? '${s.siegeTierName(stack.tier)} · ${s.tier} ${stack.tier}'
                                : '${s.troop(stack.type)} · ${s.tier} ${stack.tier}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ivory,
                            ),
                          ),
                          if (stack.wounded > 0)
                            Text(
                              '${stack.type == 'siege' ? s.damagedSiege : s.woundedTroops}: ${s.compactAmount(stack.wounded)}',
                              style: const TextStyle(
                                color: Color(0xFFFF9A90),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      s.compactAmount(stack.count),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF3CF7A),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  // ---------------------------------------------------------------- Train

  Widget _buildTrain(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final army = city.army;

    if (army.barracksLevel < 1) {
      return _EmptyNotice(
        icon: Icons.lock_outline,
        text: s.needsBarracks(1),
        to: const CityDestination.building('barracks'),
      );
    }

    final types = army.types.where((t) => !t.isMachine).toList();
    if (types.isNotEmpty && !types.any((t) => t.type == _selectedType)) {
      _selectedType = types.first.type;
    }

    final tiers = army.tiers;
    final selectedTypeInfo = army.typeInfo(_selectedType);
    final selectedTierInfo = army.tierInfo(_selectedTier);
    final batchCap = math.max(1, army.batchCap);
    final count = _trainCount.clamp(1, batchCap);

    final tierUnlocked = selectedTierInfo != null &&
        army.barracksLevel >= selectedTierInfo.barracks;
    final cost = army.trainingCost(_selectedType, _selectedTier, count);
    final seconds = army.trainingSeconds(_selectedTier, count);
    final afford = state.canAfford(cost);
    final trainingBusy = army.trainActions.isNotEmpty;
    final canTrain =
        tierUnlocked && !city.hungry && !trainingBusy && afford && !state.busy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trainingBusy) ...[
          _TroopTimerCard(
            action: army.trainActions.first,
            state: state,
            title: s.trainingInProgress,
          ),
          const SizedBox(height: 14),
        ],
        // Selected troop stage on kit2 hero platform (Screen 4).
        SizedBox(
          height: 152,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                bottom: 0,
                child: GameAssetImage(
                  assetPath: GameArt.kit2('hero_platform'),
                  width: 196,
                  height: 78,
                  decodeWidth: 260,
                  fallback: const SizedBox.shrink(),
                ),
              ),
              Positioned(
                top: 0,
                child: GameAssetImage(
                  assetPath: GameArt.troopTier(_selectedType, _selectedTier),
                  width: 128,
                  height: 128,
                  decodeWidth: 220,
                  fallback: Icon(
                    troopIcon(_selectedType),
                    size: 64,
                    color: Kit2Colors.title,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Troop type cards (keep compact on 360px).
        Row(
          children: [
            for (final t in types)
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 3),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedType = t.type),
                    child: GamePanel(
                      frame: 14,
                      highlight: _selectedType == t.type,
                      padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 6, vertical: 8),
                      child: Column(
                        children: [
                          GameAssetImage(
                            assetPath:
                                GameArt.troopTier(t.type, _selectedTier),
                            width: 44,
                            height: 44,
                            decodeWidth: 96,
                            fallback: Icon(
                              troopIcon(t.type),
                              color: _selectedType == t.type
                                  ? Kit2Colors.title
                                  : AppTheme.sand,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              s.troop(t.type),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                color: AppTheme.ivory,
                              ),
                            ),
                          ),
                          Text(
                            s.compactAmount(
                              city.troopCount(t.type, _selectedTier),
                            ),
                            style: const TextStyle(
                              color: AppTheme.sand,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (selectedTypeInfo != null &&
            selectedTypeInfo.beats != null &&
            selectedTypeInfo.weakTo != null) ...[
          const SizedBox(height: 8),
          Text(
            '${s.beats}: ${s.troop(selectedTypeInfo.beats!)}  ·  ${s.weakTo}: ${s.troop(selectedTypeInfo.weakTo!)}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          ),
        ],
        const SizedBox(height: 12),
        // Tier selector
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final tier in tiers)
              Builder(
                builder: (context) {
                  final unlocked = army.barracksLevel >= tier.barracks;
                  final selected = _selectedTier == tier.tier;
                  return GameChip(
                    label: '${s.tier} ${tier.tier}',
                    selected: selected,
                    onTap: () => setState(() => _selectedTier = tier.tier),
                    locked: !unlocked,
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (!tierUnlocked && selectedTierInfo != null)
          _EmptyNotice(
            icon: Icons.lock_outline,
            text: s.needsBarracks(selectedTierInfo.barracks),
            to: const CityDestination.building('barracks'),
          )
        else ...[
          // Count selector
          GamePanel.card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: TroopCountField(
                            key: const Key('train_count_field'),
                            label: s.count,
                            value: count,
                            min: 1,
                            max: batchCap,
                            color: AppTheme.ivory,
                            fontSize: 14,
                            onChanged: (v) => setState(() => _trainCount = v),
                          ),
                        ),
                      ),
                    ),
                    GameButton(
                      label: s.max,
                      height: 36,
                      onTap: () {
                        final maxAff = _maxAffordableTrain(
                          army,
                          state,
                          _selectedType,
                          _selectedTier,
                          batchCap,
                        );
                        setState(() => _trainCount = math.max(1, maxAff));
                      },
                    ),
                  ],
                ),
                Slider(
                  value: count.toDouble(),
                  min: 1,
                  max: batchCap.toDouble(),
                  divisions: math.max(1, batchCap - 1),
                  activeColor: const Color(0xFFD9A441),
                  inactiveColor: const Color(0x44D9A441),
                  onChanged: (v) => setState(() => _trainCount = v.round()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _ResourceCostWrap(cost: cost, state: state),
          const SizedBox(height: 10),
          _UnitCostRow(
            type: _selectedType,
            tier: _selectedTier,
            army: army,
            speedBonus: city.bonuses['training_speed'] ?? 0,
          ),
          _RowFact(
            icon: Icons.schedule,
            label: s.duration,
            value: () {
              final bonus = city.bonuses['training_speed'] ?? 0.0;
              final boosted = bonus > 0
                  ? math.max(1, (seconds / (1.0 + bonus)).ceil())
                  : seconds;
              return s.clockChange(seconds, boosted);
            }(),
          ),
          if (selectedTierInfo != null) ...[
            _RowFact(
              icon: Icons.shield,
              label: s.powerGain,
              value: AppStrings.ltr('+${s.compactAmount(army.troopPower(_selectedTier, count))}'),
            ),
            _RowFact(
              icon: Icons.grass,
              label: s.upkeep,
              value:
                  '${AppStrings.ltr('-${formatFraction(selectedTierInfo.upkeep * count)}')}${s.perHour}',
            ),
          ],
          if (!afford) MissingResources(cost: cost, state: state),
          const SizedBox(height: 14),
          GuideSpotlight(
            active: canTrain && GuideStep.waitsAt(city, 'army'),
            circular: false,
            child: GameButton(
              label: s.trainTroops,
              icon: Icons.military_tech,
              busy: state.busy,
              onTap: canTrain
                  ? () => context.read<CityCubit>().trainTroops(
                        type: _selectedType,
                        tier: _selectedTier,
                        count: count,
                      )
                  : null,
            ),
          ),
        ],
      ],
    );
  }

  int _maxAffordableTrain(
    ArmyInfo army,
    CityState state,
    String type,
    int tier,
    int cap,
  ) {
    // The cost is rounded up on the whole batch, so ask for whole batches.
    var low = 0;
    var high = cap;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (state.canAfford(army.trainingCost(type, tier, mid))) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  // ---------------------------------------------------------------- Siege

  Widget _buildSiege(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final army = city.army;

    if (army.barracksLevel < 1) {
      return _EmptyNotice(
        icon: Icons.lock_outline,
        text: s.needsBarracks(1),
        to: const CityDestination.building('barracks'),
      );
    }

    final siegeDef = army.typeInfo('siege');
    final researchLevels = {
      for (final t in city.research.techs) t.key: t.level,
    };
    var researchUnlocked = true;
    if (siegeDef != null) {
      for (final entry in siegeDef.requiresResearch.entries) {
        if ((researchLevels[entry.key] ?? 0) < entry.value) {
          researchUnlocked = false;
          break;
        }
      }
    }

    if (!researchUnlocked) {
      return _EmptyNotice(
        icon: Icons.lock_outline,
        text: s.needsSiegeResearch,
        to: CityDestination.research,
      );
    }

    final tiers = army.tiers;
    final selectedTierInfo = army.tierInfo(_selectedTier);
    final batchCap = math.max(1, army.batchCap);
    final count = _trainCount.clamp(1, batchCap);
    final tierUnlocked = selectedTierInfo != null &&
        army.barracksLevel >= selectedTierInfo.barracks;
    final cost = army.trainingCost('siege', _selectedTier, count);
    final seconds = army.trainingSeconds(_selectedTier, count);
    final afford = state.canAfford(cost);
    final trainingBusy = army.trainActions.isNotEmpty;
    final canTrain =
        tierUnlocked && !city.hungry && !trainingBusy && afford && !state.busy;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trainingBusy) ...[
          _TroopTimerCard(
            action: army.trainActions.first,
            state: state,
            title: s.trainingInProgress,
          ),
          const SizedBox(height: 14),
        ],
        GamePanel.card(
          child: Row(
            children: [
              GameAssetImage(
                assetPath: GameArt.troopTier('siege', _selectedTier),
                width: 56,
                height: 56,
                fallback: const Icon(Icons.precision_manufacturing,
                    color: Color(0xFFF3CF7A), size: 28),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.siegeTierName(_selectedTier)} · ${s.tier} $_selectedTier',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: AppTheme.ivory,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.siegeOutsideTriangle,
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Text(
                s.compactAmount(city.troopCount('siege', _selectedTier)),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF3CF7A),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final tier in tiers)
              Builder(
                builder: (context) {
                  final unlocked = army.barracksLevel >= tier.barracks;
                  final selected = _selectedTier == tier.tier;
                  return GameChip(
                    label: s.siegeTierName(tier.tier),
                    selected: selected,
                    onTap: () => setState(() => _selectedTier = tier.tier),
                    locked: !unlocked,
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (!tierUnlocked && selectedTierInfo != null)
          _EmptyNotice(
            icon: Icons.lock_outline,
            text: s.needsBarracks(selectedTierInfo.barracks),
            to: const CityDestination.building('barracks'),
          )
        else ...[
          GamePanel.card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: TroopCountField(
                            key: const Key('train_count_field'),
                            label: s.count,
                            value: count,
                            min: 1,
                            max: batchCap,
                            color: AppTheme.ivory,
                            fontSize: 14,
                            onChanged: (v) => setState(() => _trainCount = v),
                          ),
                        ),
                      ),
                    ),
                    GameButton(
                      label: s.max,
                      height: 36,
                      onTap: () {
                        final maxAff = _maxAffordableTrain(
                          army,
                          state,
                          'siege',
                          _selectedTier,
                          batchCap,
                        );
                        setState(() => _trainCount = math.max(1, maxAff));
                      },
                    ),
                  ],
                ),
                Slider(
                  value: count.toDouble(),
                  min: 1,
                  max: batchCap.toDouble(),
                  divisions: math.max(1, batchCap - 1),
                  activeColor: const Color(0xFFD9A441),
                  inactiveColor: const Color(0x44D9A441),
                  onChanged: (v) => setState(() => _trainCount = v.round()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _ResourceCostWrap(cost: cost, state: state),
          const SizedBox(height: 10),
          _UnitCostRow(
            type: 'siege',
            tier: _selectedTier,
            army: army,
            speedBonus: city.bonuses['training_speed'] ?? 0,
          ),
          _RowFact(
            icon: Icons.schedule,
            label: s.duration,
            value: () {
              final bonus = city.bonuses['training_speed'] ?? 0.0;
              final boosted = bonus > 0
                  ? math.max(1, (seconds / (1.0 + bonus)).ceil())
                  : seconds;
              return s.clockChange(seconds, boosted);
            }(),
          ),
          if (!afford) MissingResources(cost: cost, state: state),
          const SizedBox(height: 14),
          GameButton(
            label: s.trainTroops,
            icon: Icons.precision_manufacturing,
            busy: state.busy,
            onTap: canTrain
                ? () => context.read<CityCubit>().trainTroops(
                      type: 'siege',
                      tier: _selectedTier,
                      count: count,
                    )
                : null,
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------- Heal

  Widget _buildHeal(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final army = city.army;

    if (army.hospitalLevel < 1) {
      return _EmptyNotice(
        icon: Icons.local_hospital_outlined,
        text: s.needsHospital,
        to: const CityDestination.building('hospital'),
      );
    }

    final woundedList = city.troops.where((t) => t.wounded > 0).toList();
    final healBusy = army.healActions.isNotEmpty;

    TroopStack? selected;
    if (woundedList.isNotEmpty) {
      for (final w in woundedList) {
        if (w.type == _healType && w.tier == _healTier) {
          selected = w;
          break;
        }
      }
      selected ??= woundedList.first;
      _healType = selected.type;
      _healTier = selected.tier;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hospital capacity bar (Screen 33).
        GamePanel.card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.local_hospital,
                      size: 18, color: Kit2Colors.title),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.hospitalCapacity,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    '${s.compactAmount(city.totalWounded)} / ${s.compactAmount(army.hospitalCap)}',
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: army.hospitalCap <= 0
                      ? 0
                      : (city.totalWounded / army.hospitalCap).clamp(0.0, 1.0),
                  minHeight: 10,
                  backgroundColor: const Color(0xFF0A1220),
                  color: Kit2Colors.wounded,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (healBusy) ...[
          _TroopTimerCard(
            action: army.healActions.first,
            state: state,
            title: army.healActions.first.troopType == 'siege'
                ? s.repairingInProgress
                : s.healingInProgress,
          ),
          const SizedBox(height: 14),
        ],
        if (selected == null)
          _EmptyNotice(
            icon: Icons.check_circle_outline,
            text: s.noWounded,
          )
        else ...[
          if (woundedList.length > 1) ...[
            _HealAllCard(wounded: woundedList, state: state),
            const SizedBox(height: 14),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in woundedList)
                GameChip(
                  label: w.type == 'siege'
                      ? '${s.siegeTierName(w.tier)} (${s.compactAmount(w.wounded)})'
                      : '${s.troop(w.type)} ${s.tier} ${w.tier} (${s.compactAmount(w.wounded)})',
                  selected: w.type == selected.type && w.tier == selected.tier,
                  onTap: () => setState(() {
                    _healType = w.type;
                    _healTier = w.tier;
                    _healCount = w.wounded;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final maxW = selected!.wounded;
              final count = _healCount.clamp(1, maxW);
              final cost =
                  army.healingCost(selected.type, selected.tier, count);
              final seconds = army.healingSeconds(selected.tier, count);
              final afford = state.canAfford(cost);
              final canHeal = !healBusy && afford && !state.busy;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GamePanel.card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: TroopCountField(
                                    key: const Key('heal_count_field'),
                                    label: s.count,
                                    value: count,
                                    min: 1,
                                    max: maxW,
                                    color: AppTheme.ivory,
                                    fontSize: 14,
                                    onChanged: (v) =>
                                        setState(() => _healCount = v),
                                  ),
                                ),
                              ),
                            ),
                            GameButton(
                              label: s.max,
                              height: 36,
                              onTap: () => setState(() => _healCount = maxW),
                            ),
                          ],
                        ),
                        if (maxW > 1)
                          Slider(
                            value: count.toDouble(),
                            min: 1,
                            max: maxW.toDouble(),
                            divisions: maxW - 1,
                            activeColor: const Color(0xFF63BD69),
                            inactiveColor: const Color(0x4463BD69),
                            onChanged: (v) =>
                                setState(() => _healCount = v.round()),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ResourceCostWrap(cost: cost, state: state),
                  const SizedBox(height: 10),
                  _RowFact(
                    icon: Icons.schedule,
                    label: s.duration,
                    value: () {
                      final bonus = city.bonuses['healing_speed'] ?? 0.0;
                      final boosted = bonus > 0
                          ? math.max(1, (seconds / (1.0 + bonus)).ceil())
                          : seconds;
                      return s.clockChange(seconds, boosted);
                    }(),
                  ),
                  if (!afford) MissingResources(cost: cost, state: state),
                  const SizedBox(height: 14),
                  GameButton(
                    label:
                        selected.type == 'siege' ? s.repairSiege : s.healTroops,
                    icon:
                        selected.type == 'siege' ? Icons.build : Icons.healing,
                    variant: GameButtonVariant.green,
                    busy: state.busy,
                    onTap: canHeal
                        ? () => context.read<CityCubit>().healTroops(
                              type: selected!.type,
                              tier: selected.tier,
                              count: count,
                            )
                        : null,
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

/// Fractions only matter for small armies, and long numbers overflow the card.
String _upkeepText(AppStrings s, double perHour) =>
    perHour < 1000 ? formatFraction(perHour) : s.compactAmount(perHour);

// ---------------------------------------------------------------- UI pieces

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return GamePanel(
      frame: 14,
      padding:
          const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        children: [
          Icon(
            icon,
            size: 18,
            color: highlight ? const Color(0xFFFF7A70) : AppTheme.gold,
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 14,
              color: AppTheme.ivory,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.sand, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _TroopTimerCard extends StatelessWidget {
  const _TroopTimerCard({
    required this.action,
    required this.state,
    required this.title,
  });

  final TroopAction action;
  final CityState state;
  final String title;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final cubit = context.read<CityCubit>();
    final now = state.now ?? DateTime.now().toUtc();
    final left = action.leftAt(now);
    final price = city.rules.speedupPrice(left);
    final starterLeft = city.starterSpeedupsFor(left);
    final guided = action.troopType != 'mixed' && GuideStep.waitsAt(city, 'army');

    return GamePanel.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(troopIcon(action.troopType),
                  color: const Color(0xFFF3CF7A), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$title · ${s.compactAmount(action.count)} ${s.troop(action.troopType)}'
                  '${action.troopType == 'mixed' ? '' : ' (${s.tier} ${action.tier})'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ivory,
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
          GameProgressBar(
            value: action.progressAt(now),
            fillColor: const Color(0xFF63BD69),
          ),
          const SizedBox(height: 10),
          if (price == 0)
            GuideSpotlight(
              active: guided,
              circular: false,
              child: GameButton(
                label: s.finishFree,
                icon: Icons.bolt,
                variant: GameButtonVariant.green,
                onTap: state.busy
                    ? null
                    : () => cubit.speedupTroop(action, withGold: false),
              ),
            )
          else ...[
            if (starterLeft > 0) ...[
              GuideSpotlight(
                active: guided,
                circular: false,
                child: GameButton(
                  label: s.beginnerSpeedup(starterLeft),
                  icon: Icons.bolt,
                  variant: GameButtonVariant.green,
                  onTap: state.busy
                      ? null
                      : () => cubit.speedupTroop(action,
                          withGold: false, beginnerFree: true),
                ),
              ),
              const SizedBox(height: 8),
            ],
            GameButton(
              label: s.finishGold(price),
              leading: const CurrencyIcon.gold(),
              onTap: state.busy || city.gold < price
                  ? null
                  : () async {
                      final sure = await confirmGoldSpend(
                        context,
                        what: s.fill('spend_gold_finish', title),
                        price: price,
                        balance: city.gold,
                      );
                      if (sure) await cubit.speedupTroop(action, withGold: true);
                    },
            ),
          ],
        ],
      ),
    );
  }
}

/// One button for every wounded stack: the prices and times of each, added up.
class _HealAllCard extends StatelessWidget {
  const _HealAllCard({required this.wounded, required this.state});

  final List<TroopStack> wounded;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final army = city.army;

    final cost = <String, int>{};
    var seconds = 0;
    var count = 0;
    for (final stack in wounded) {
      final price = army.healingCost(stack.type, stack.tier, stack.wounded);
      for (final e in price.entries) {
        cost[e.key] = (cost[e.key] ?? 0) + e.value;
      }
      seconds += army.healingSeconds(stack.tier, stack.wounded);
      count += stack.wounded;
    }
    final bonus = city.bonuses['healing_speed'] ?? 0.0;
    final boosted = math.max(1, (seconds / (1.0 + math.max(0, bonus))).ceil());
    final afford = state.canAfford(cost);
    final canHeal = army.healActions.isEmpty && afford && !state.busy;

    return GamePanel.card(
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${s.healAll} (${s.compactAmount(count)})',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: Color(0xFFF3CF7A),
            ),
          ),
          Text(
            s.healAllNote,
            style: const TextStyle(color: AppTheme.sand, fontSize: 12),
          ),
          const SizedBox(height: 10),
          _ResourceCostWrap(cost: cost, state: state),
          const SizedBox(height: 8),
          _RowFact(
            icon: Icons.schedule,
            label: s.duration,
            value: s.formatClock(Duration(seconds: boosted)),
          ),
          if (!afford) MissingResources(cost: cost, state: state),
          const SizedBox(height: 10),
          GameButton(
            label: s.healAll,
            icon: Icons.healing,
            variant: GameButtonVariant.green,
            busy: state.busy,
            onTap: canHeal
                ? () => context.read<CityCubit>().healAllTroops()
                : null,
          ),
        ],
      ),
    );
  }
}

class _ResourceCostWrap extends StatelessWidget {
  const _ResourceCostWrap({required this.cost, required this.state});

  final Map<String, int> cost;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final items = cost.entries.where((e) => e.value > 0).toList();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          Builder(
            builder: (context) {
              final enough = state.amountOfType(item.key) >= item.value;
              return Container(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.ink,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: enough ? AppTheme.line : const Color(0xFFD9534F),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ResourceIcon(item.key),
                    const SizedBox(width: 6),
                    Text(
                      s.compactAmount(item.value,
                          rounding: CompactRounding.ceil),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color:
                            enough ? AppTheme.ivory : const Color(0xFFFF7A70),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// What a single soldier costs and how long he trains, fractions included.
class _UnitCostRow extends StatelessWidget {
  const _UnitCostRow({
    required this.type,
    required this.tier,
    required this.army,
    required this.speedBonus,
  });

  final String type;
  final int tier;
  final ArmyInfo army;
  final double speedBonus;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final typeInfo = army.typeInfo(type);
    final tierInfo = army.tierInfo(tier);
    if (typeInfo == null || tierInfo == null) return const SizedBox.shrink();
    final seconds = tierInfo.seconds / (1 + math.max(0, speedBonus));
    const style = TextStyle(
      color: AppTheme.sand,
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
    );

    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
      child: Wrap(
        spacing: 10,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${typeInfo.isMachine ? s.perMachine : s.perSoldier}:',
            style: style,
          ),
          for (final cost in typeInfo.baseCost.entries)
            if (cost.value > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ResourceIcon(cost.key, size: 16),
                  const SizedBox(width: 3),
                  Text(
                    formatFraction(cost.value * tierInfo.costMult),
                    style: style,
                  ),
                ],
              ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.schedule, size: 15, color: AppTheme.sand),
              const SizedBox(width: 3),
              Text(s.secondsShort(formatFraction(seconds)), style: style),
            ],
          ),
        ],
      ),
    );
  }
}

class _RowFact extends StatelessWidget {
  const _RowFact({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppTheme.sand),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: const TextStyle(color: AppTheme.sand)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.ivory,
            ),
          ),
        ],
      ),
    );
  }
}

class _HungryBanner extends StatelessWidget {
  const _HungryBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.all(10),
      decoration: BoxDecoration(
        color: const Color(0x33D9534F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD9534F)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: Color(0xFFFF9A90), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFFFFB2AA),
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const GoButton(to: CityDestination.building('farm')),
        ],
      ),
    );
  }
}

class _EmptyNotice extends StatelessWidget {
  const _EmptyNotice({required this.icon, required this.text, this.to});

  final IconData icon;
  final String text;

  /// Where the player goes to get what is missing.
  final CityDestination? to;

  @override
  Widget build(BuildContext context) {
    return GamePanel.card(
      child: Column(
        children: [
          Icon(icon, size: 36, color: AppTheme.sand),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand),
          ),
          if (to != null) ...[
            const SizedBox(height: 10),
            GoButton(to: to!),
          ],
        ],
      ),
    );
  }
}

class _ArmyErrorBox extends StatelessWidget {
  const _ArmyErrorBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.all(10),
      decoration: BoxDecoration(
        color: const Color(0x33D9534F),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: const TextStyle(color: Color(0xFFFF9A90))),
    );
  }
}
