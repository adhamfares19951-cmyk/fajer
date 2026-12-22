import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import 'battle_screen.dart';
import 'slot_sheet.dart';

enum ArmyTab { overview, train, siege, heal }

IconData troopIcon(String type) => switch (type) {
      'infantry' => Icons.shield,
      'archer' => Icons.gps_fixed,
      'cavalry' => Icons.bolt,
      'siege' => Icons.precision_manufacturing,
      _ => Icons.groups,
    };

/// Opens the Army / Barracks / Hospital modal sheet. Stays live as timers tick.
Future<void> showArmySheet(
  BuildContext context, {
  ArmyTab initialTab = ArmyTab.overview,
}) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xF90C1520),
            border: Border(
              top: BorderSide(color: Color(0xBBD9A441), width: 1.8),
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0xCC000000),
                blurRadius: 18,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  GameAssetImage.uiBg(
                    initialTab == ArmyTab.heal ? 'hospital' : 'barracks',
                  ),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
              Positioned.fill(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.42)),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: const Color(0x99D9A441),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(child: ArmySheet(initialTab: initialTab)),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ArmySheet extends StatefulWidget {
  const ArmySheet({super.key, this.initialTab = ArmyTab.overview});

  final ArmyTab initialTab;

  @override
  State<ArmySheet> createState() => _ArmySheetState();
}

class _ArmySheetState extends State<ArmySheet> {
  late ArmyTab _tab = widget.initialTab;
  String _selectedType = 'infantry';
  int _selectedTier = 1;
  int _trainCount = 10;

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

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .84,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _TabSwitcher(
                    current: _tab,
                    woundedCount: city.totalWounded,
                    onChanged: (t) {
                      context.read<CityCubit>().clearActionError();
                      setState(() => _tab = t);
                    },
                  ),
                  const SizedBox(height: 14),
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
        );
      },
    );
  }

  // ---------------------------------------------------------------- Overview

  Widget _buildOverview(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final army = city.army;
    final activeTroops =
        city.troops.where((t) => t.count > 0 || t.wounded > 0).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.groups,
                label: s.totalTroops,
                value: formatAmount(city.totalTroops),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard(
                icon: Icons.local_hospital,
                label: s.woundedTroops,
                value: formatAmount(city.totalWounded),
                highlight: city.totalWounded > 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard(
                icon: Icons.grass,
                label: s.upkeep,
                value: '-${army.upkeepPerHour.toStringAsFixed(1)}${s.perHour}',
              ),
            ),
          ],
        ),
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
        _ActionButton(
          onPressed: () {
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
          icon: Icons.play_arrow,
          label: s.battleSim,
          gradient: const [Color(0xFF3E7CB1), Color(0xFF214A6E)],
          foreground: Colors.white,
        ),
        const SizedBox(height: 14),
        if (activeTroops.isEmpty)
          Container(
            padding: const EdgeInsetsDirectional.all(18),
            decoration: _cardBox(),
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
                _ActionButton(
                  onPressed: () => setState(() => _tab = ArmyTab.train),
                  icon: Icons.military_tech,
                  label: s.trainTroops,
                  gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
                  foreground: const Color(0xFF241704),
                ),
              ],
            ),
          )
        else
          for (final stack in activeTroops)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: Container(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 12, vertical: 10),
                decoration: _cardBox(),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF1A2C40),
                        border: Border.all(color: const Color(0x88D9A441)),
                      ),
                      child: GameAssetImage(
                        assetPath: GameAssetImage.troop(stack.type),
                        width: 28,
                        height: 28,
                        fallback: Icon(troopIcon(stack.type),
                            color: AppTheme.gold, size: 20),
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
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ivory,
                            ),
                          ),
                          if (stack.wounded > 0)
                            Text(
                              '${stack.type == 'siege' ? s.damagedSiege : s.woundedTroops}: ${formatAmount(stack.wounded)}',
                              style: const TextStyle(
                                color: Color(0xFFFF9A90),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      formatAmount(stack.count),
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
    final canTrain = tierUnlocked &&
        !city.hungry &&
        !trainingBusy &&
        afford &&
        !state.busy;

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
        // Troop type cards
        Row(
          children: [
            for (final t in types)
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 3),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedType = t.type),
                    child: Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                          vertical: 10, horizontal: 6),
                      decoration: BoxDecoration(
                        color: _selectedType == t.type
                            ? const Color(0xFF1F354D)
                            : const Color(0xFF0E1A28),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _selectedType == t.type
                              ? const Color(0xFFF3CF7A)
                              : const Color(0x44D9A441),
                          width: _selectedType == t.type ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          GameAssetImage(
                            assetPath: GameAssetImage.troop(t.type),
                            width: 30,
                            height: 30,
                            fallback: Icon(
                              troopIcon(t.type),
                              color: _selectedType == t.type
                                  ? const Color(0xFFF3CF7A)
                                  : AppTheme.sand,
                              size: 24,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.troop(t.type),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: AppTheme.ivory,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formatAmount(
                              city.troopCount(t.type, _selectedTier),
                            ),
                            style: const TextStyle(
                              color: AppTheme.sand,
                              fontSize: 11,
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
                  return ChoiceChip(
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedTier = tier.tier),
                    backgroundColor: const Color(0xFF0E1A28),
                    selectedColor: const Color(0xFF284361),
                    side: BorderSide(
                      color: selected
                          ? const Color(0xFFF3CF7A)
                          : const Color(0x44D9A441),
                    ),
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!unlocked) ...[
                          const Icon(Icons.lock,
                              size: 13, color: AppTheme.sand),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          '${s.tier} ${tier.tier}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: unlocked ? AppTheme.ivory : AppTheme.sand,
                          ),
                        ),
                      ],
                    ),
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
          )
        else ...[
          // Count selector
          Container(
            padding: const EdgeInsetsDirectional.all(12),
            decoration: _cardBox(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      '${s.count}: $count / $batchCap',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ivory,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        final maxAff = _maxAffordableTrain(
                          army,
                          state,
                          _selectedType,
                          _selectedTier,
                          batchCap,
                        );
                        setState(() => _trainCount = math.max(1, maxAff));
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFF3CF7A),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 32),
                      ),
                      child: Text(s.max),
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
          _RowFact(
            icon: Icons.schedule,
            label: s.duration,
            value: () {
              final bonus = city.bonuses['training_speed'] ?? 0.0;
              final boosted = bonus > 0
                  ? math.max(1, (seconds / (1.0 + bonus)).ceil())
                  : seconds;
              return boosted < seconds
                  ? '${AppStrings.clock(Duration(seconds: seconds))} → ${AppStrings.clock(Duration(seconds: boosted))}'
                  : AppStrings.clock(Duration(seconds: seconds));
            }(),
            ltr: true,
          ),
          if (selectedTierInfo != null) ...[
            _RowFact(
              icon: Icons.shield,
              label: s.powerGain,
              value: '+${formatAmount(selectedTierInfo.power * count)}',
            ),
            _RowFact(
              icon: Icons.grass,
              label: s.upkeep,
              value:
                  '-${(selectedTierInfo.upkeep * count).toStringAsFixed(1)}${s.perHour}',
            ),
          ],
          if (!afford) _SmallWarning(text: s.notEnough),
          const SizedBox(height: 14),
          _ActionButton(
            onPressed: canTrain
                ? () => context.read<CityCubit>().trainTroops(
                      type: _selectedType,
                      tier: _selectedTier,
                      count: count,
                    )
                : null,
            icon: Icons.military_tech,
            label: s.trainTroops,
            busy: state.busy,
            gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
            foreground: const Color(0xFF241704),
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
    final unit = army.trainingCost(type, tier, 1);
    var best = cap;
    for (final entry in unit.entries) {
      if (entry.value <= 0) continue;
      final canBuy = (state.amountOfType(entry.key) / entry.value).floor();
      best = math.min(best, canBuy);
    }
    return best.clamp(0, cap);
  }

  // ---------------------------------------------------------------- Siege

  Widget _buildSiege(BuildContext context, CityState state, City city) {
    final s = AppStrings.of(context);
    final army = city.army;

    if (army.barracksLevel < 1) {
      return _EmptyNotice(
        icon: Icons.lock_outline,
        text: s.needsBarracks(1),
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
    final canTrain = tierUnlocked &&
        !city.hungry &&
        !trainingBusy &&
        afford &&
        !state.busy;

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
        Container(
          padding: const EdgeInsetsDirectional.all(12),
          decoration: _cardBox(),
          child: Row(
            children: [
              const Icon(Icons.precision_manufacturing,
                  color: Color(0xFFF3CF7A), size: 28),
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
                formatAmount(city.troopCount('siege', _selectedTier)),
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
                  return ChoiceChip(
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedTier = tier.tier),
                    backgroundColor: const Color(0xFF0E1A28),
                    selectedColor: const Color(0xFF284361),
                    side: BorderSide(
                      color: selected
                          ? const Color(0xFFF3CF7A)
                          : const Color(0x44D9A441),
                    ),
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!unlocked) ...[
                          const Icon(Icons.lock,
                              size: 13, color: AppTheme.sand),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          s.siegeTierName(tier.tier),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: unlocked ? AppTheme.ivory : AppTheme.sand,
                          ),
                        ),
                      ],
                    ),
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
          )
        else ...[
          Container(
            padding: const EdgeInsetsDirectional.all(12),
            decoration: _cardBox(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      '${s.count}: $count / $batchCap',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ivory,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        final maxAff = _maxAffordableTrain(
                          army,
                          state,
                          'siege',
                          _selectedTier,
                          batchCap,
                        );
                        setState(() => _trainCount = math.max(1, maxAff));
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFF3CF7A),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 32),
                      ),
                      child: Text(s.max),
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
          _RowFact(
            icon: Icons.schedule,
            label: s.duration,
            value: () {
              final bonus = city.bonuses['training_speed'] ?? 0.0;
              final boosted = bonus > 0
                  ? math.max(1, (seconds / (1.0 + bonus)).ceil())
                  : seconds;
              return boosted < seconds
                  ? '${AppStrings.clock(Duration(seconds: seconds))} → ${AppStrings.clock(Duration(seconds: boosted))}'
                  : AppStrings.clock(Duration(seconds: seconds));
            }(),
            ltr: true,
          ),
          if (!afford) _SmallWarning(text: s.notEnough),
          const SizedBox(height: 14),
          _ActionButton(
            onPressed: canTrain
                ? () => context.read<CityCubit>().trainTroops(
                      type: 'siege',
                      tier: _selectedTier,
                      count: count,
                    )
                : null,
            icon: Icons.precision_manufacturing,
            label: s.trainTroops,
            busy: state.busy,
            gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
            foreground: const Color(0xFF241704),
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
        _RowFact(
          icon: Icons.local_hospital,
          label: s.hospitalCapacity,
          value:
              '${formatAmount(city.totalWounded)} / ${formatAmount(army.hospitalCap)}',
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in woundedList)
                ChoiceChip(
                  selected: w.type == selected.type && w.tier == selected.tier,
                  onSelected: (_) => setState(() {
                    _healType = w.type;
                    _healTier = w.tier;
                    _healCount = w.wounded;
                  }),
                  backgroundColor: const Color(0xFF0E1A28),
                  selectedColor: const Color(0xFF284361),
                  side: BorderSide(
                    color: w.type == selected.type && w.tier == selected.tier
                        ? const Color(0xFFF3CF7A)
                        : const Color(0x44D9A441),
                  ),
                  label: Text(
                    w.type == 'siege'
                        ? '${s.siegeTierName(w.tier)} (${formatAmount(w.wounded)})'
                        : '${s.troop(w.type)} ${s.tier} ${w.tier} (${formatAmount(w.wounded)})',
                    style: const TextStyle(color: AppTheme.ivory),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final maxW = selected!.wounded;
              final count = _healCount.clamp(1, maxW);
              final cost = army.healingCost(selected.type, selected.tier, count);
              final seconds = army.healingSeconds(selected.tier, count);
              final afford = state.canAfford(cost);
              final canHeal = !healBusy && afford && !state.busy;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsetsDirectional.all(12),
                    decoration: _cardBox(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${s.count}: $count / $maxW',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ivory,
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _healCount = maxW),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFF3CF7A),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                minimumSize: const Size(0, 32),
                              ),
                              child: Text(s.max),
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
                      return boosted < seconds
                          ? '${AppStrings.clock(Duration(seconds: seconds))} → ${AppStrings.clock(Duration(seconds: boosted))}'
                          : AppStrings.clock(Duration(seconds: seconds));
                    }(),
                    ltr: true,
                  ),
                  if (!afford) _SmallWarning(text: s.notEnough),
                  const SizedBox(height: 14),
                  _ActionButton(
                    onPressed: canHeal
                        ? () => context.read<CityCubit>().healTroops(
                              type: selected!.type,
                              tier: selected.tier,
                              count: count,
                            )
                        : null,
                    icon: selected.type == 'siege' ? Icons.build : Icons.healing,
                    label: selected.type == 'siege' ? s.repairSiege : s.healTroops,
                    busy: state.busy,
                    gradient: const [Color(0xFF56AD5E), Color(0xFF2F6F36)],
                    foreground: Colors.white,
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

// ---------------------------------------------------------------- UI pieces

BoxDecoration _cardBox() => BoxDecoration(
      color: const Color(0xFF0E1A28),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x44D9A441)),
    );

class _TabSwitcher extends StatelessWidget {
  const _TabSwitcher({
    required this.current,
    required this.woundedCount,
    required this.onChanged,
  });

  final ArmyTab current;
  final int woundedCount;
  final ValueChanged<ArmyTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final items = [
      (ArmyTab.overview, s.armyOverview, Icons.groups),
      (ArmyTab.train, s.trainTroops, Icons.military_tech),
      (ArmyTab.siege, s.siegeTab, Icons.precision_manufacturing),
      (ArmyTab.heal, s.healTroops, Icons.local_hospital),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF0B141E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x66D9A441)),
      ),
      child: Row(
        children: [
          for (final (tab, label, icon) in items)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(tab),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    gradient: current == tab
                        ? const LinearGradient(
                            colors: [Color(0xFFE9BA58), Color(0xFFA86F16)],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 16,
                        color: current == tab
                            ? const Color(0xFF241704)
                            : AppTheme.sand,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          tab == ArmyTab.heal && woundedCount > 0
                              ? '$label ($woundedCount)'
                              : label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: current == tab
                                ? const Color(0xFF241704)
                                : AppTheme.ivory,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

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
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1A28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlight ? const Color(0xFFD9534F) : const Color(0x44D9A441),
        ),
      ),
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

    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1A28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x99F3CF7A)),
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
                  '$title · ${formatAmount(action.count)} ${s.troop(action.troopType)} (${s.tier} ${action.tier})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ivory,
                  ),
                ),
              ),
              Text(
                AppStrings.clock(left),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFF3CF7A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: action.progressAt(now),
              minHeight: 8,
              backgroundColor: const Color(0xFF09111A),
              color: const Color(0xFF63BD69),
            ),
          ),
          const SizedBox(height: 10),
          if (price == 0)
            _ActionButton(
              onPressed: state.busy
                  ? null
                  : () => cubit.speedupTroop(action, withGold: false),
              icon: Icons.bolt,
              label: s.finishFree,
              gradient: const [Color(0xFF56AD5E), Color(0xFF2F6F36)],
              foreground: Colors.white,
            )
          else
            _ActionButton(
              onPressed: state.busy || city.gold < price
                  ? null
                  : () => cubit.speedupTroop(action, withGold: true),
              icon: Icons.monetization_on,
              label: s.finishGold(price),
              gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
              foreground: const Color(0xFF241704),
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
                    Icon(resourceIcon(item.key),
                        size: 16, color: AppTheme.gold),
                    const SizedBox(width: 6),
                    Text(
                      formatAmount(item.value),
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

class _RowFact extends StatelessWidget {
  const _RowFact({
    required this.icon,
    required this.label,
    required this.value,
    this.ltr = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool ltr;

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
            textDirection: ltr ? TextDirection.ltr : null,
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
        ],
      ),
    );
  }
}

class _EmptyNotice extends StatelessWidget {
  const _EmptyNotice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.all(20),
      decoration: _cardBox(),
      child: Column(
        children: [
          Icon(icon, size: 36, color: AppTheme.sand),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.sand),
          ),
        ],
      ),
    );
  }
}

class _SmallWarning extends StatelessWidget {
  const _SmallWarning({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 6),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 16, color: Color(0xFFE0A85A)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Color(0xFFE0A85A), fontSize: 13),
            ),
          ),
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

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.onPressed,
    required this.icon,
    required this.label,
    required this.gradient,
    required this.foreground,
    this.busy = false,
  });

  final VoidCallback? onPressed;
  final IconData icon;
  final String label;
  final List<Color> gradient;
  final Color foreground;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return GestureDetector(
      onTap: onPressed,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: enabled ? 1.0 : 0.45,
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: gradient,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xCCFFF0C4), width: 1.2),
            boxShadow: enabled
                ? const [
                    BoxShadow(
                      color: Color(0x77000000),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, size: 20, color: foreground),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: foreground,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
