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
              if (interior != null && _tab != ArmyTab.heal)
                Positioned.fill(
                  child: GameAssetImage(
                    assetPath: interior,
                    fit: BoxFit.cover,
                    decodeWidth: MediaQuery.sizeOf(context).width,
                    fallback: const SizedBox.shrink(),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: _tab == ArmyTab.heal
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF0E1B2E), Color(0xFF091220)],
                          )
                        : const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x28000000),
                              Color(0x5508101C),
                              Color(0xEB08101C),
                            ],
                            stops: [0.0, 0.42, 0.78],
                          ),
                  ),
                ),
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

        final bottomBar = switch (_tab) {
          ArmyTab.train => _buildTrainBottomBar(context, state, city),
          ArmyTab.siege => _buildSiegeBottomBar(context, state, city),
          ArmyTab.heal => _buildHealBottomBar(context, state, city),
          ArmyTab.overview => null,
        };

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 12, 0),
              child: Kit2Tabs<ArmyTab>(
                current: _tab,
                items: [
                  (value: ArmyTab.overview, label: s.armyOverview, count: 0),
                  (value: ArmyTab.train, label: s.tabTrain, count: 0),
                  (value: ArmyTab.siege, label: s.siegeTab, count: 0),
                  (
                    value: ArmyTab.heal,
                    label: s.tabHeal,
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
            const SizedBox(height: 6),
            if (_tab == ArmyTab.overview) ...[
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
                child: _buildTotals(s, city),
              ),
              const SizedBox(height: 8),
            ],
            Expanded(
              child: SingleChildScrollView(
                // A new tab starts from its top.
                key: ValueKey(_tab),
                padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (city.hungry) ...[
                      _HungryBanner(text: s.hungryWarning),
                      const SizedBox(height: 8),
                    ],
                    switch (_tab) {
                      ArmyTab.overview => _buildOverview(context, state, city),
                      ArmyTab.train => _buildTrain(context, state, city),
                      ArmyTab.siege => _buildSiege(context, state, city),
                      ArmyTab.heal => _buildHeal(context, state, city),
                    },
                  ],
                ),
              ),
            ),
            // Pinned: at the end of a long list nobody would see it.
            if (state.actionError != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 6),
                child: _ArmyErrorBox(
                  text: s.error(
                    state.actionError!.code,
                    network: state.actionError!.isNetwork,
                  ),
                ),
              ),
            if (bottomBar != null) bottomBar,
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
        const SizedBox(height: 10),
        Kit2Card(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Wrap(
            spacing: 16,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                '${s.rallyMarchCapLabel}: ${AppStrings.ltr(s.compactAmount(city.army.marchCap))}',
                key: const ValueKey('army_march_cap_text'),
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              Text(
                '${s.defenseLineCapLabel}: ${AppStrings.ltr(s.compactAmount(city.army.defenseLineCap))}',
                key: const ValueKey('army_defense_line_cap_text'),
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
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
        const SizedBox(height: 10),
        if (activeTroops.isEmpty)
          Kit2Card(
            child: Column(
              children: [
                const Icon(Icons.shield_outlined,
                    size: 36, color: Kit2Colors.title),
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
                  variant: GameButtonVariant.green,
                  onTap: () => setState(() => _tab = ArmyTab.train),
                ),
              ],
            ),
          )
        else ...[
          Kit2Section(s.armyOverview),
          for (final stack in activeTroops)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: Kit2Card(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: ItemTile(
                        picture: GameArt.troopTier(stack.type, stack.tier),
                        name: stack.type == 'siege'
                            ? s.siegeTierName(stack.tier)
                            : s.troop(stack.type),
                        rarity: GameArt.gradeRarity(stack.tier),
                        cornerBadge: '${stack.tier}',
                        cornerBadgeSemantic: '${s.tier} ${stack.tier}',
                        fallbackIcon: troopIcon(stack.type),
                      ),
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
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ivory,
                            ),
                          ),
                          if (stack.wounded > 0)
                            Text(
                              '${stack.type == 'siege' ? s.damagedSiege : s.woundedTroops}: ${s.compactAmount(stack.wounded)}',
                              style: const TextStyle(
                                color: Kit2Colors.theirs,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        s.compactAmount(stack.count),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Kit2Colors.title,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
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
    final selectedTierInfo = army.tierInfo(_selectedTier);
    final batchCap = math.max(1, army.batchCap);
    final count = _trainCount.clamp(1, batchCap);

    final tierUnlocked = selectedTierInfo != null &&
        army.barracksLevel >= selectedTierInfo.barracks;
    final cost = army.trainingCost(_selectedType, _selectedTier, count);
    final seconds = army.trainingSeconds(_selectedTier, count);
    final afford = state.canAfford(cost);
    final trainingBusy = army.trainActions.isNotEmpty;
    final bonus = city.bonuses['training_speed'] ?? 0.0;
    final boosted = bonus > 0
        ? math.max(1, (seconds / (1.0 + bonus)).ceil())
        : seconds;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trainingBusy) ...[
          _TroopTimerCard(
            action: army.trainActions.first,
            state: state,
            title: s.trainingInProgress,
          ),
          const SizedBox(height: 8),
        ],
        // Large troop on hero platform with camp background visible behind (Screen 4).
        SizedBox(
          height: 158,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                bottom: 0,
                child: GameAssetImage(
                  assetPath: GameArt.kit2('hero_platform'),
                  width: 212,
                  height: 66,
                  decodeWidth: 260,
                  fallback: const SizedBox.shrink(),
                ),
              ),
              Positioned(
                top: 0,
                child: GameAssetImage(
                  assetPath: GameArt.troopTier(_selectedType, _selectedTier),
                  width: 146,
                  height: 146,
                  decodeWidth: 240,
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
        const SizedBox(height: 4),
        // Compact troop types row (no wooden frames).
        Row(
          children: [
            for (final (i, t) in types.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _SlimTypePill(
                  label: s.troop(t.type),
                  selected: _selectedType == t.type,
                  onTap: () => setState(() => _selectedType = t.type),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        // Single circular tier row (Screen 4).
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final (i, tier) in tiers.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  _CircularTierMedallion(
                    type: _selectedType,
                    tier: tier.tier,
                    selected: _selectedTier == tier.tier,
                    unlocked: army.barracksLevel >= tier.barracks,
                    onTap: () => setState(() => _selectedTier = tier.tier),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        // Selected troop caption ("مشاة · رتبة 1 · عندك 0").
        Center(
          child: Text(
            '${s.troop(_selectedType)} · ${s.tier} $_selectedTier · ${s.youOwnShort(s.compactAmount(city.troopCount(_selectedType, _selectedTier)))}',
            style: const TextStyle(
              color: Kit2Colors.title,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (!tierUnlocked && selectedTierInfo != null)
          _EmptyNotice(
            icon: Icons.lock_outline,
            text: s.needsBarracks(selectedTierInfo.barracks),
            to: const CityDestination.building('barracks'),
          )
        else ...[
          // Resource cost ItemTiles.
          _CostTilesRow(cost: cost, state: state),
          const SizedBox(height: 8),
          // Inline count + minus / slider / plus + max (no GamePanel).
          _InlineCountSlider(
            fieldKey: const Key('train_count_field'),
            label: s.count,
            value: count,
            min: 1,
            max: batchCap,
            accentColor: const Color(0xFFD9A441),
            onChanged: (v) => setState(() => _trainCount = v),
            onMax: () {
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
          const SizedBox(height: 4),
          Center(
            child: Text(
              '${s.duration}: ${s.clockChange(seconds, boosted)}',
              style: const TextStyle(
                color: AppTheme.ivory,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Center(
            child: _UnitCostRow(
              type: _selectedType,
              tier: _selectedTier,
              army: army,
              speedBonus: bonus,
            ),
          ),
          if (!afford) ...[
            const SizedBox(height: 4),
            MissingResources(cost: cost, state: state),
          ],
        ],
      ],
    );
  }

  Widget? _buildTrainBottomBar(
    BuildContext context,
    CityState state,
    City city,
  ) {
    final s = AppStrings.of(context);
    final army = city.army;
    if (army.barracksLevel < 1) return null;
    final selectedTierInfo = army.tierInfo(_selectedTier);
    final tierUnlocked = selectedTierInfo != null &&
        army.barracksLevel >= selectedTierInfo.barracks;
    if (!tierUnlocked) return null;

    final batchCap = math.max(1, army.batchCap);
    final count = _trainCount.clamp(1, batchCap);
    final cost = army.trainingCost(_selectedType, _selectedTier, count);
    final afford = state.canAfford(cost);
    final trainingBusy = army.trainActions.isNotEmpty;
    final canTrain = !city.hungry && !trainingBusy && afford && !state.busy;

    final guided = canTrain && GuideStep.waitsAt(city, 'army');

    return _ArmyBottomBar(
      guided: guided,
      primary: GuideSpotlight(
        active: guided,
        circular: false,
        child: GameButton(
          label: s.trainTroops,
          icon: Icons.military_tech,
          variant: GameButtonVariant.green,
          height: 46,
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
    final bonus = city.bonuses['training_speed'] ?? 0.0;
    final boosted = bonus > 0
        ? math.max(1, (seconds / (1.0 + bonus)).ceil())
        : seconds;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trainingBusy) ...[
          _TroopTimerCard(
            action: army.trainActions.first,
            state: state,
            title: s.trainingInProgress,
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          height: 158,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                bottom: 0,
                child: GameAssetImage(
                  assetPath: GameArt.kit2('hero_platform'),
                  width: 212,
                  height: 66,
                  decodeWidth: 260,
                  fallback: const SizedBox.shrink(),
                ),
              ),
              Positioned(
                top: 0,
                child: GameAssetImage(
                  assetPath: GameArt.troopTier('siege', _selectedTier),
                  width: 146,
                  height: 146,
                  decodeWidth: 240,
                  fallback: const Icon(
                    Icons.precision_manufacturing,
                    size: 64,
                    color: Kit2Colors.title,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (i, tier) in tiers.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              _CircularTierMedallion(
                type: 'siege',
                tier: tier.tier,
                selected: _selectedTier == tier.tier,
                unlocked: army.barracksLevel >= tier.barracks,
                onTap: () => setState(() => _selectedTier = tier.tier),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            '${s.siegeTierName(_selectedTier)} · ${s.tier} $_selectedTier · ${s.youOwnShort(s.compactAmount(city.troopCount('siege', _selectedTier)))}',
            style: const TextStyle(
              color: Kit2Colors.title,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (!tierUnlocked && selectedTierInfo != null)
          _EmptyNotice(
            icon: Icons.lock_outline,
            text: s.needsBarracks(selectedTierInfo.barracks),
            to: const CityDestination.building('barracks'),
          )
        else ...[
          _CostTilesRow(cost: cost, state: state),
          const SizedBox(height: 8),
          _InlineCountSlider(
            fieldKey: const Key('train_count_field'),
            label: s.count,
            value: count,
            min: 1,
            max: batchCap,
            accentColor: const Color(0xFFD9A441),
            onChanged: (v) => setState(() => _trainCount = v),
            onMax: () {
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
          const SizedBox(height: 4),
          Center(
            child: Text(
              '${s.duration}: ${s.clockChange(seconds, boosted)}',
              style: const TextStyle(
                color: AppTheme.ivory,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Center(
            child: _UnitCostRow(
              type: 'siege',
              tier: _selectedTier,
              army: army,
              speedBonus: bonus,
            ),
          ),
          if (!afford) ...[
            const SizedBox(height: 4),
            MissingResources(cost: cost, state: state),
          ],
        ],
      ],
    );
  }

  Widget? _buildSiegeBottomBar(
    BuildContext context,
    CityState state,
    City city,
  ) {
    final s = AppStrings.of(context);
    final army = city.army;
    if (army.barracksLevel < 1) return null;
    final siegeDef = army.typeInfo('siege');
    final researchLevels = {
      for (final t in city.research.techs) t.key: t.level,
    };
    if (siegeDef != null) {
      for (final entry in siegeDef.requiresResearch.entries) {
        if ((researchLevels[entry.key] ?? 0) < entry.value) return null;
      }
    }
    final selectedTierInfo = army.tierInfo(_selectedTier);
    if (selectedTierInfo == null ||
        army.barracksLevel < selectedTierInfo.barracks) {
      return null;
    }
    final batchCap = math.max(1, army.batchCap);
    final count = _trainCount.clamp(1, batchCap);
    final cost = army.trainingCost('siege', _selectedTier, count);
    final afford = state.canAfford(cost);
    final trainingBusy = army.trainActions.isNotEmpty;
    final canTrain = !city.hungry && !trainingBusy && afford && !state.busy;

    return _ArmyBottomBar(
      primary: GameButton(
        label: s.trainTroops,
        icon: Icons.precision_manufacturing,
        variant: GameButtonVariant.green,
        height: 46,
        busy: state.busy,
        onTap: canTrain
            ? () => context.read<CityCubit>().trainTroops(
                  type: 'siege',
                  tier: _selectedTier,
                  count: count,
                )
            : null,
      ),
    );
  }

  // ---------------------------------------------------------------- Heal

  TroopStack? _resolveSelectedWounded(List<TroopStack> woundedList) {
    if (woundedList.isEmpty) return null;
    for (final w in woundedList) {
      if (w.type == _healType && w.tier == _healTier) return w;
    }
    return woundedList.first;
  }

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
    final selected = _resolveSelectedWounded(woundedList);
    if (selected != null) {
      _healType = selected.type;
      _healTier = selected.tier;
    }
    final hospitalImg = GameArt.buildingInterior('hospital');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hospital capacity bar directly on top of the building image (Screen 33).
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 70,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hospitalImg != null)
                  GameAssetImage(
                    assetPath: hospitalImg,
                    fit: BoxFit.cover,
                    decodeWidth: MediaQuery.sizeOf(context).width,
                    fallback: const ColoredBox(color: Color(0xFF142235)),
                  )
                else
                  const ColoredBox(color: Color(0xFF142235)),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x22000000), Color(0xDF0A1220)],
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: army.hospitalCap <= 0
                              ? 0
                              : (city.totalWounded / army.hospitalCap)
                                  .clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: const Color(0xCC0A1220),
                          color: Kit2Colors.wounded,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Center(
                        child: Text(
                          '${s.woundedTroops}: ${s.compactAmount(city.totalWounded)} / ${s.compactAmount(army.hospitalCap)}',
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (healBusy) ...[
          _TroopTimerCard(
            action: army.healActions.first,
            state: state,
            title: army.healActions.first.troopType == 'siege'
                ? s.repairingInProgress
                : s.healingInProgress,
          ),
          const SizedBox(height: 8),
        ],
        if (selected == null)
          _EmptyNotice(
            icon: Icons.check_circle_outline,
            text: s.noWounded,
          )
        else ...[
          // Each wounded stack in a clean dark row; slider expands ONLY on selected row.
          for (final w in woundedList)
            () {
              final isSelected =
                  w.type == selected.type && w.tier == selected.tier;
              final maxW = w.wounded;
              final count = isSelected ? _healCount.clamp(1, maxW) : maxW;
              final label = w.type == 'siege'
                  ? s.siegeTierName(w.tier)
                  : '${s.troop(w.type)} ${s.tier} ${w.tier}';

              return GestureDetector(
                onTap: () => setState(() {
                  _healType = w.type;
                  _healTier = w.tier;
                  _healCount = w.wounded;
                }),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 10, 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xDF16263E)
                        : const Color(0xC00D1829),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? Kit2Colors.line
                          : const Color(0x44D9A441),
                      width: isSelected ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 48,
                            height: 48,
                            child: ItemTile(
                              picture: GameArt.troopTier(w.type, w.tier),
                              name: label,
                              rarity: GameArt.gradeRarity(w.tier),
                              cornerBadge: '${w.tier}',
                              selected: isSelected,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                                if (isSelected && maxW > 1)
                                  Row(
                                    children: [
                                      _StepIconButton(
                                        icon: Icons.remove,
                                        onTap: count > 1
                                            ? () => setState(
                                                () => _healCount = count - 1)
                                            : null,
                                      ),
                                      Expanded(
                                        child: SliderTheme(
                                          data: SliderTheme.of(context)
                                              .copyWith(
                                            trackHeight: 3,
                                            thumbShape:
                                                const RoundSliderThumbShape(
                                                    enabledThumbRadius: 7),
                                            overlayShape:
                                                const RoundSliderOverlayShape(
                                                    overlayRadius: 12),
                                          ),
                                          child: Slider(
                                            value: count.toDouble(),
                                            min: 1,
                                            max: maxW.toDouble(),
                                            divisions: maxW - 1,
                                            activeColor:
                                                const Color(0xFF63BD69),
                                            inactiveColor:
                                                const Color(0x4463BD69),
                                            onChanged: (v) => setState(
                                                () => _healCount = v.round()),
                                          ),
                                        ),
                                      ),
                                      _StepIconButton(
                                        icon: Icons.add,
                                        onTap: count < maxW
                                            ? () => setState(
                                                () => _healCount = count + 1)
                                            : null,
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (isSelected)
                            TroopCountField(
                              key: const Key('heal_count_field'),
                              value: count,
                              min: 1,
                              max: maxW,
                              color: Kit2Colors.title,
                              fontSize: 12.5,
                              onChanged: (v) => setState(() => _healCount = v),
                            )
                          else
                            Text(
                              formatCount(w.wounded),
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }(),
          Builder(
            builder: (context) {
              final maxW = selected.wounded;
              final count = _healCount.clamp(1, maxW);
              final cost =
                  army.healingCost(selected.type, selected.tier, count);
              final seconds = army.healingSeconds(selected.tier, count);
              final bonus = city.bonuses['healing_speed'] ?? 0.0;
              final boosted = bonus > 0
                  ? math.max(1, (seconds / (1.0 + bonus)).ceil())
                  : seconds;
              final afford = state.canAfford(cost);
              final totalWounded =
                  woundedList.fold<int>(0, (sum, w) => sum + w.wounded);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Kit2Section(s.cost),
                  _CostTilesRow(cost: cost, state: state),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      '${s.duration}: ${s.clockChange(seconds, boosted)}',
                      style: const TextStyle(
                        color: AppTheme.sand,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!afford) ...[
                    const SizedBox(height: 4),
                    MissingResources(cost: cost, state: state),
                  ],
                  if (woundedList.length > 1) ...[
                    const SizedBox(height: 8),
                    Kit2Section(
                      '${s.healAll} (${s.compactAmount(totalWounded)})',
                    ),
                    KeyedSubtree(
                      key: const Key('heal_all_cost'),
                      child: _CostTilesRow(
                        cost: _healAllCost(army, woundedList),
                        state: state,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  /// Each stack is rounded on its own, like the server does.
  Map<String, int> _healAllCost(ArmyInfo army, List<TroopStack> wounded) {
    final total = <String, int>{};
    for (final stack in wounded) {
      final price = army.healingCost(stack.type, stack.tier, stack.wounded);
      for (final e in price.entries) {
        total[e.key] = (total[e.key] ?? 0) + e.value;
      }
    }
    return total;
  }

  Widget? _buildHealBottomBar(
    BuildContext context,
    CityState state,
    City city,
  ) {
    final s = AppStrings.of(context);
    final army = city.army;
    if (army.hospitalLevel < 1) return null;
    final woundedList = city.troops.where((t) => t.wounded > 0).toList();
    final selected = _resolveSelectedWounded(woundedList);
    if (selected == null) return null;

    final healBusy = army.healActions.isNotEmpty;
    final count = _healCount.clamp(1, selected.wounded);
    final selCost = army.healingCost(selected.type, selected.tier, count);
    final canHealSelected =
        !healBusy && state.canAfford(selCost) && !state.busy;

    if (woundedList.length > 1) {
      final allCost = _healAllCost(army, woundedList);
      final canHealAll =
          !healBusy && state.canAfford(allCost) && !state.busy;

      return _ArmyBottomBar(
        primary: GameButton(
          label: s.healAll,
          icon: Icons.healing,
          variant: GameButtonVariant.green,
          height: 46,
          busy: state.busy,
          onTap: canHealAll
              ? () => context.read<CityCubit>().healAllTroops()
              : null,
        ),
        secondary: GameButton(
          label: selected.type == 'siege' ? s.repairSiege : s.tabHeal,
          height: 46,
          onTap: canHealSelected
              ? () => context.read<CityCubit>().healTroops(
                    type: selected.type,
                    tier: selected.tier,
                    count: count,
                  )
              : null,
        ),
      );
    }

    return _ArmyBottomBar(
      primary: GameButton(
        label: selected.type == 'siege' ? s.repairSiege : s.healTroops,
        icon: selected.type == 'siege' ? Icons.build : Icons.healing,
        variant: GameButtonVariant.green,
        height: 46,
        busy: state.busy,
        onTap: canHealSelected
            ? () => context.read<CityCubit>().healTroops(
                  type: selected.type,
                  tier: selected.tier,
                  count: count,
                )
            : null,
      ),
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
    return Kit2Card(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: highlight ? Kit2Colors.theirs : Kit2Colors.title,
            ),
            const SizedBox(height: 3),
            // Shrinks instead of cutting digits at a large device font.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: AppTheme.ivory,
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(color: AppTheme.sand, fontSize: 11),
              ),
            ),
          ],
        ),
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

    return Container(
      padding: const EdgeInsetsDirectional.all(10),
      decoration: BoxDecoration(
        color: const Color(0xD80D1829),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x66D9A441)),
      ),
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
                        what: s.get(switch (action) {
                          TroopAction(type: 'troop_heal', troopType: 'siege') =>
                            'spend_gold_repair',
                          TroopAction(type: 'troop_heal') => 'spend_gold_heal',
                          _ => 'spend_gold_train',
                        }),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xCC0D1829),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x55D9A441)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 32, color: AppTheme.sand),
          const SizedBox(height: 6),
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

class _SlimTypePill extends StatelessWidget {
  const _SlimTypePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 32,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF33496F), Color(0xFF1F2F4E)],
                  )
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xCC0D1626), Color(0xCC0A111D)],
                  ),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? Kit2Colors.line : const Color(0x44D9A441),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: selected ? Kit2Colors.title : AppTheme.sand,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
}

class _CircularTierMedallion extends StatelessWidget {
  const _CircularTierMedallion({
    required this.type,
    required this.tier,
    required this.selected,
    required this.unlocked,
    required this.onTap,
  });

  final String type;
  final int tier;
  final bool selected;
  final bool unlocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final size = selected ? 52.0 : 44.0;

    return Semantics(
      button: true,
      selected: selected,
      label: '${s.tier} $tier',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 54,
          height: 54,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: selected
                        ? const [Color(0xFF3E5984), Color(0xFF15243A)]
                        : const [Color(0xFF1E2D45), Color(0xFF0C1524)],
                  ),
                  border: Border.all(
                    color: selected
                        ? const Color(0xFFFFE5A0)
                        : const Color(0x77D9A441),
                    width: selected ? 2.2 : 1.2,
                  ),
                  boxShadow: selected
                      ? const [
                          BoxShadow(
                            color: Color(0x88E5B84B),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
                child: ClipOval(
                  child: Opacity(
                    opacity: unlocked ? 1.0 : 0.42,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: GameAssetImage(
                        assetPath: GameArt.troopTier(type, tier),
                        decodeWidth: 80,
                        fallback: Icon(
                          troopIcon(type),
                          size: 20,
                          color: Kit2Colors.title,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: 0,
                end: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: unlocked
                        ? const Color(0xFFE0A93C)
                        : const Color(0xFF2B384B),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: unlocked
                          ? const Color(0xFFFFF0C4)
                          : const Color(0xFF6B7C8E),
                      width: 0.8,
                    ),
                  ),
                  child: unlocked
                      ? Text(
                          '$tier',
                          style: const TextStyle(
                            color: Color(0xFF2A1606),
                            fontSize: 11,
                            height: 1.1,
                            fontWeight: FontWeight.w900,
                          ),
                        )
                      : const Icon(
                          Icons.lock,
                          size: 10,
                          color: Color(0xFFB5C2CF),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CostTilesRow extends StatelessWidget {
  const _CostTilesRow({required this.cost, required this.state});

  final Map<String, int> cost;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final items = cost.entries.where((e) => e.value > 0).toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (i, item) in items.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Builder(
                builder: (context) {
                  final enough = state.amountOfType(item.key) >= item.value;
                  return Container(
                    width: 56,
                    height: 56,
                    decoration: enough
                        ? null
                        : BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: const Color(0xFFFF6E63),
                              width: 2,
                            ),
                          ),
                    child: ItemTile(
                      picture: GameArt.resource(item.key),
                      name: s.resource(item.key),
                      rarity: GameArt.resourceRarity(item.key),
                      top: s.compactAmount(
                        item.value,
                        rounding: CompactRounding.ceil,
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InlineCountSlider extends StatelessWidget {
  const _InlineCountSlider({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.accentColor,
    required this.onChanged,
    required this.onMax,
  });

  final Key fieldKey;
  final String label;
  final int value;
  final int min;
  final int max;
  final Color accentColor;
  final ValueChanged<int> onChanged;
  final VoidCallback onMax;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: TroopCountField(
                    key: fieldKey,
                    label: label,
                    value: value,
                    min: min,
                    max: max,
                    color: AppTheme.ivory,
                    fontSize: 13.5,
                    onChanged: onChanged,
                  ),
                ),
              ),
            ),
            GestureDetector(
              onTap: onMax,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B2B44),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Kit2Colors.line, width: 1),
                ),
                child: Text(
                  s.max,
                  style: const TextStyle(
                    color: Kit2Colors.title,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            _StepIconButton(
              icon: Icons.remove,
              onTap: value > min ? () => onChanged(value - 1) : null,
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 8),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 14),
                ),
                child: Slider(
                  value: value.toDouble(),
                  min: min.toDouble(),
                  max: max.toDouble(),
                  divisions: math.max(1, max - min),
                  activeColor: accentColor,
                  inactiveColor: accentColor.withValues(alpha: 0.28),
                  onChanged: (v) => onChanged(v.round()),
                ),
              ),
            ),
            _StepIconButton(
              icon: Icons.add,
              onTap: value < max ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _StepIconButton extends StatelessWidget {
  const _StepIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: onTap == null
                ? const Color(0x55141E2E)
                : const Color(0xFF1A2A42),
            border: Border.all(
              color: onTap == null
                  ? const Color(0x33D9A441)
                  : Kit2Colors.line,
              width: 1,
            ),
          ),
          child: Icon(
            icon,
            size: 16,
            color: onTap == null ? AppTheme.sand : Kit2Colors.title,
          ),
        ),
      );
}

class _ArmyBottomBar extends StatelessWidget {
  const _ArmyBottomBar({
    required this.primary,
    this.secondary,
    this.guided = false,
  });

  /// Leaves room for the guide arrow, so it never covers the list above.
  final bool guided;
  final Widget primary;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsetsDirectional.fromSTEB(12, guided ? 32 : 8, 12, 10),
        decoration: const BoxDecoration(
          color: Color(0xEB0A1220),
          border: Border(
            top: BorderSide(color: Color(0x55D9A441), width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              Expanded(flex: 3, child: primary),
              if (secondary != null) ...[
                const SizedBox(width: 8),
                Expanded(flex: 2, child: secondary!),
              ],
            ],
          ),
        ),
      );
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
