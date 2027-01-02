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
import '../../reinforcement/view/reinforcement_screen.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import '../data/city_destination.dart';
import '../data/guide_step.dart';
import 'army_sheet.dart';
import 'building_sprite.dart';
import 'cancel_timer.dart';
import 'building_levels_screen.dart';
import 'palace_milestones_screen.dart';
import 'city_iso_scene.dart';
import 'city_scene.dart';
import 'emir_forge_screen.dart';
import 'guide_spotlight.dart';
import 'heroes_screen.dart';
import 'pets_hunt_screen.dart';
import 'requirement_line.dart';
import 'research_sheet.dart';
import 'smart_speedup.dart';

/// Opens Screen 31 (full-screen `Kit2Screen`) for one place of the city.
/// Stays live: timers count down, and after a build it turns into the building's page.
Future<void> showSlotSheet(BuildContext context, CitySlot slot) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _SlotFullScreen(slot: slot, hostContext: context),
      ),
    ),
  );
}

class _SlotFullScreen extends StatelessWidget {
  const _SlotFullScreen({required this.slot, required this.hostContext});

  final CitySlot slot;
  final BuildContext hostContext;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        final building = city == null
            ? null
            : (slot.isPlot
                ? city.buildingOnPlot(slot.plot!)
                : city.buildingOfType(slot.type!));
        final title = building != null
            ? s.building(building.type)
            : (slot.isPlot ? s.emptyPlot : s.building(slot.type!));

        return Kit2Screen(
          title: title,
          trailing: city == null ? null : Kit2GoldBalance(gold: city.gold),
          body: SlotSheet(
            slot: slot,
            hostContext: hostContext,
            fullScreen: true,
          ),
        );
      },
    );
  }
}

class SlotSheet extends StatelessWidget {
  const SlotSheet({
    super.key,
    required this.slot,
    required this.hostContext,
    this.fullScreen = false,
  });

  final CitySlot slot;
  final BuildContext hostContext;
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) return const SizedBox(height: 120);

        final building = slot.isPlot
            ? city.buildingOnPlot(slot.plot!)
            : city.buildingOfType(slot.type!);

        if (building != null) {
          final details = _BuildingDetails(
            building: building,
            state: state,
            hostContext: hostContext,
            fullScreen: fullScreen,
          );
          if (fullScreen) return details;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .85,
              ),
              child: details,
            ),
          );
        }

        final Widget body = slot.isPlot
            ? _PlotChoices(plot: slot.plot!, state: state)
            : _NewBuilding(type: slot.type!, state: state);

        final inner = SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              body,
              if (state.actionError != null) ...[
                const SizedBox(height: 12),
                _ErrorLine(
                    text: AppStrings.of(context).error(
                        state.actionError!.code,
                        network: state.actionError!.isNetwork)),
              ],
            ],
          ),
        );

        if (fullScreen) return inner;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .8),
            child: inner,
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- an existing building

class _BuildingDetails extends StatelessWidget {
  const _BuildingDetails({
    required this.building,
    required this.state,
    required this.hostContext,
    required this.fullScreen,
  });

  final BuildingInfo building;
  final CityState state;
  final BuildContext hostContext;
  final bool fullScreen;

  Widget? _secondaryActionButton(
    BuildContext context,
    AppStrings s,
    bool guided,
  ) {
    if (building.level <= 0) return null;
    switch (building.type) {
      case 'barracks':
      case 'infantry_camp':
      case 'archery_camp':
      case 'cavalry_camp':
      case 'siege_workshop':
        final troopType = City.troopTypeForCamp(building.type) ?? 'infantry';
        return GameButton(
          label: s.tabTrain,
          icon: troopType == 'siege'
              ? Icons.precision_manufacturing
              : Icons.military_tech,
          height: 46,
          onTap: () {
            Navigator.of(context).pop();
            showArmySheet(
              hostContext,
              initialTab:
                  troopType == 'siege' ? ArmyTab.siege : ArmyTab.train,
              initialTroopType: troopType,
            );
          },
        );
      case 'hospital':
        return GameButton(
          label: s.tabHeal,
          icon: Icons.local_hospital,
          height: 46,
          onTap: () {
            Navigator.of(context).pop();
            showArmySheet(hostContext, initialTab: ArmyTab.heal);
          },
        );
      case 'house_of_wisdom':
        return GuideSpotlight(
          active: guided,
          circular: false,
          child: GameButton(
            label: s.researchTree,
            icon: Icons.menu_book,
            height: 46,
            onTap: () {
              Navigator.of(context).pop();
              showResearchSheet(hostContext);
            },
          ),
        );
      case 'hero_hall':
        return GameButton(
          label: s.menu('heroes'),
          icon: Icons.military_tech,
          height: 46,
          onTap: () {
            Navigator.of(context).pop();
            showHeroesScreen(hostContext);
          },
        );
      case 'forge':
        return GameButton(
          label: s.forgeTab,
          icon: Icons.handyman,
          height: 46,
          onTap: () {
            Navigator.of(context).pop();
            showEmirForgeScreen(hostContext, initialTab: EmirForgeTab.forge);
          },
        );
      case 'embassy':
        return GameButton(
          label: s.reinforceTitle,
          icon: Icons.shield_outlined,
          height: 46,
          onTap: () {
            Navigator.of(context).pop();
            showReinforcementScreen(hostContext);
          },
        );
      case 'mews':
        return GameButton(
          label: s.petsHuntTitle,
          icon: Icons.pets,
          height: 46,
          onTap: () {
            Navigator.of(context).pop();
            showPetsHuntScreen(hostContext);
          },
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final action = city.actionFor(building.id);
    final next = building.next;
    final cubit = context.read<CityCubit>();
    final guided = GuideStep.of(city)?.building == building.type;

    final children = <Widget>[
      _UpgradeHeroBanner(
        type: building.type,
        level: building.level,
        scaffold: building.level == 0,
      ),
      const SizedBox(height: 8),
      // Level transition line ("مستوى 12 ← 13") matching design 06 #31.
      // Uses a mirrored Material arrow icon because bundled Cairo omits U+2190.
      Center(
        child: building.level == 0 || next == null
            ? Text(
                building.level == 0
                    ? s.underConstruction
                    : '${s.level} ${building.level} / ${building.maxLevel}',
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.level} ${building.level}',
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.arrow_forward,
                      size: 18,
                      color: Kit2Colors.title,
                    ),
                  ),
                  Text(
                    '${next.level}',
                    style: const TextStyle(
                      color: Kit2Colors.title,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
      ),
      const SizedBox(height: 6),
      if (building.productionPerHour > 0)
        _StatLine(
          label: s.production,
          value:
              '${AppStrings.ltr('+${s.compactAmount(building.productionPerHour)}')}${s.perHour}',
        ),
      if (City.isCampBuilding(building.type) && building.level > 0) ...[
        () {
          final troopType = City.troopTypeForCamp(building.type) ?? 'infantry';
          final cap = city.army.batchCapFor(troopType);
          final spdPct = (city.army.campSpeedBonusFor(troopType) * 100).round();
          return Column(
            children: [
              _StatLine(
                label: s.batchCap,
                value: s.compactAmount(cap),
              ),
              if (spdPct > 0)
                _StatLine(
                  label: s.campSpeedBonus,
                  value: AppStrings.ltr('+$spdPct%'),
                  accent: true,
                ),
            ],
          );
        }(),
      ],
      if (building.type == 'warehouse' && city.warehouse != null) ...[
        _StatLine(
          label: s.warehouseCapacity,
          value: city.warehouse!.nextCapacity != null
              ? '${s.compactAmount(city.warehouse!.capacity)} ${s.arrow} ${s.compactAmount(city.warehouse!.nextCapacity!)}'
              : s.compactAmount(city.warehouse!.capacity),
        ),
        _StatLine(
          label: s.warehouseProtected,
          value: city.warehouse!.nextProtectedPerResource != null
              ? '${s.compactAmount(city.warehouse!.protectedPerResource)} ${s.arrow} ${s.compactAmount(city.warehouse!.nextProtectedPerResource!)}'
              : s.compactAmount(city.warehouse!.protectedPerResource),
        ),
        Padding(
          key: const ValueKey('warehouse_wheat_note'),
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Text(
            s.warehouseWheatNote,
            style: const TextStyle(fontSize: 12, color: AppTheme.sand),
          ),
        ),
        if (city.resources.any((r) => state.amountOf(r) > r.capacity)) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0x333CC8E8),
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: GameResourceBar.overCapacityBorderColor),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.pause_circle_outline,
                  size: 16,
                  color: GameResourceBar.overCapacityTextColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.productionPausedOverCapacity,
                    style: const TextStyle(
                      color: GameResourceBar.overCapacityTextColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      if (building.type == 'palace') ...[
        const SizedBox(height: 2),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('palace_milestones_button'),
            onPressed: () => showPalaceMilestonesScreen(context),
            icon: const Icon(
              Icons.flag_outlined,
              size: 18,
              color: Kit2Colors.title,
            ),
            label: Text(
              s.palaceMilestones,
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
      const SizedBox(height: 2),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('all_levels_button'),
          onPressed: () => showBuildingLevelsScreen(
            context,
            type: building.type,
            myLevel: building.level,
          ),
          icon: const Icon(
            Icons.format_list_numbered,
            size: 18,
            color: Kit2Colors.title,
          ),
          label: Text(
            s.buildingLevels,
            style: const TextStyle(
              color: Kit2Colors.title,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      if (next != null && action == null)
        _StatLine(
          label: s.powerGain,
          value: AppStrings.ltr('+${s.compactAmount(next.powerGain)}'),
          accent: true,
        ),
    ];

    Widget? bottomBar;

    if (action != null) {
      final now = state.now ?? DateTime.now().toUtc();
      final left = action.leftAt(now);
      final price = city.rules.speedupPrice(left);
      final starterLeft = city.starterSpeedupsFor(left);

      children.addAll([
        const SizedBox(height: 10),
        // A new building already says "under construction" in the line above.
        if (building.level > 0)
          Text(
            action.isDemolish
                ? '${s.demolishing} ${s.arrow} ${s.level} ${action.toLevel}'
                : '${s.upgrading} ${s.arrow} ${s.level} ${action.toLevel}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        // The upgrade button stands at the bottom; finishing stands up here so a
        // double-tap on "upgrade" can never land on "finish with gold".
        SizedBox(height: guided ? 30 : 10),
        if (price == 0)
          GuideSpotlight(
            active: guided,
            circular: false,
            child: GameButton(
              label: s.finishFree,
              icon: Icons.bolt,
              variant: GameButtonVariant.green,
              height: 46,
              onTap: state.busy
                  ? null
                  : () => cubit.speedup(action, withGold: false),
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
                height: 46,
                onTap: state.busy
                    ? null
                    : () => cubit.speedup(action,
                        withGold: false, beginnerFree: true),
              ),
            ),
            const SizedBox(height: 8),
          ],
          GameButton(
            label: s.finishGold(price),
            leading: const CurrencyIcon.gold(),
            height: 46,
            onTap: state.busy || city.gold < price
                ? null
                : () async {
                    final sure = await confirmGoldSpend(
                      context,
                      what: s.fill('spend_gold_finish',
                          '${s.building(building.type)} ${s.level} ${action.toLevel}'),
                      price: price,
                      balance: city.gold,
                    );
                    if (sure) await cubit.speedup(action, withGold: true);
                  },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GameButton(
                  key: const ValueKey('smart_speedup_button'),
                  label: s.smartSpeedup,
                  icon: Icons.auto_awesome,
                  height: 40,
                  onTap: state.busy
                      ? null
                      : () =>
                          showSmartSpeedupDialog(context, actionId: action.id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GameButton(
                  key: const ValueKey('cancel_timer_button'),
                  label: s.cancelTimerButton,
                  variant: GameButtonVariant.red,
                  height: 40,
                  onTap: state.busy
                      ? null
                      : () async {
                          final sure = await confirmCancelTimer(
                            context,
                            refundLines: [s.cancelRefundFull],
                          );
                          if (!sure) return;
                          final res = await cubit.cancelAction(action.id);
                          if (!context.mounted) return;
                          final lines = refundLinesFrom(
                              s, (res['refunded'] as Map?) ?? const {});
                          if (lines.isNotEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(lines.join(' '))));
                          }
                        },
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Container(
          height: 12,
          decoration: BoxDecoration(
            color: const Color(0xFF0A121B),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x99D9A441), width: 1.1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: LinearProgressIndicator(
              value: action.progressAt(now),
              minHeight: 12,
              backgroundColor: Colors.transparent,
              color: const Color(0xFF63BD69),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          s.formatClock(left),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: Kit2Colors.title,
            shadows: [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
      ]);
    } else if (next == null) {
      children.addAll([
        const SizedBox(height: 12),
        Text(
          s.maxLevel,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Kit2Colors.title,
            fontWeight: FontWeight.w800,
          ),
        ),
      ]);
      final secondary = _secondaryActionButton(context, s, guided);
      if (secondary != null) {
        bottomBar = _PinnedActionBar(primary: secondary);
      }
    } else {
      final palaceOk = next.requiresPalace == null ||
          city.palaceLevel >= next.requiresPalace!;
      final missingBuildings = <MapEntry<String, int>>[];
      for (final req in next.requiresBuildings.entries) {
        final have = req.key == 'any_camp'
            ? city.buildings
                .where((b) => City.isCampBuilding(b.type))
                .fold<int>(0, (best, b) => b.level > best ? b.level : best)
            : city.buildings
                .where((b) => b.type == req.key)
                .fold<int>(0, (best, b) => b.level > best ? b.level : best);
        if (have < req.value) {
          missingBuildings.add(req);
        }
      }
      final prereqsOk = palaceOk && missingBuildings.isEmpty;
      final afford = state.canAfford(next.cost);
      final enabled = prereqsOk && afford && !city.builderBusy && !state.busy;
      final costEntries =
          next.cost.entries.where((e) => e.value > 0).toList();

      children.addAll([
        Kit2Section(s.upgradeRequired),
        if (!palaceOk)
          _PrereqRow(
            icon: Icons.castle,
            text: s.needsPalace(next.requiresPalace!),
            to: const CityDestination.building('palace'),
          ),
        for (final req in missingBuildings)
          _PrereqRow(
            icon: Icons.domain,
            text: s.needsBuilding(req.key, req.value),
            to: CityDestination.building(req.key),
          ),
        if (prereqsOk && city.builderBusy)
          _PrereqRow(
            icon: Icons.construction,
            text: s.buildersBusy,
            to: CityDestination.builder,
          ),
        for (final entry in costEntries)
          _ResourceRequirementRow(
            resource: entry.key,
            requiredAmount: entry.value,
            availableAmount: state.amountOfType(entry.key),
            showGo: prereqsOk,
          ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            '${s.duration}: ${s.clockChange(next.baseSeconds ?? 0, next.seconds)}',
            style: const TextStyle(
              color: AppTheme.sand,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ]);

      // At the House of Wisdom the step is a research, not an upgrade.
      final guideUpgrade =
          guided && enabled && building.type != 'house_of_wisdom';
      final upgradeBtn = GuideSpotlight(
        active: guideUpgrade,
        circular: false,
        child: GameButton(
          label: s.upgrade,
          icon: Icons.upgrade,
          variant: GameButtonVariant.green,
          height: 46,
          busy: state.busy,
          onTap: enabled ? () => cubit.upgrade(building) : null,
        ),
      );
      final secondary = _secondaryActionButton(context, s, guided);
      bottomBar = _PinnedActionBar(
        guided: guideUpgrade,
        primary: upgradeBtn,
        secondary: secondary,
      );
    }

    // Batch 23: Demolish action (shown only when server confirms can_demolish and no timer runs).
    final demolishInfo = building.demolish;
    if (action == null &&
        building.level > 0 &&
        demolishInfo != null &&
        demolishInfo.canDemolish) {
      children.addAll([
        const SizedBox(height: 12),
        GameButton(
          key: const ValueKey('demolish_building_btn'),
          label:
              '${s.demolish} (${s.formatClock(Duration(seconds: demolishInfo.seconds))})',
          icon: Icons.delete_outline,
          variant: GameButtonVariant.red,
          height: 40,
          busy: state.busy,
          onTap: city.builderBusy || state.busy
              ? null
              : () async {
                  final timeStr =
                      s.formatClock(Duration(seconds: demolishInfo.seconds));
                  final baseMsg = demolishInfo.toLevel <= 0
                      ? s.demolishConfirmRemove(building.type, timeStr)
                      : s.demolishConfirmLevel(
                          building.type,
                          demolishInfo.toLevel,
                          timeStr,
                        );
                  final refundParts = demolishInfo.refund.entries
                      .where((e) => e.value > 0)
                      .map((e) =>
                          '${s.resource(e.key)}: ${s.compactAmount(e.value)}')
                      .join(' · ');
                  final refundLine = refundParts.isEmpty
                      ? s.demolishNoRefund
                      : '${s.demolishRefundLabel}: $refundParts';
                  final sure = await confirmAction(
                    context,
                    title: s.demolishConfirmTitle,
                    message: '$baseMsg\n$refundLine',
                    confirmLabel: s.demolish,
                  );
                  if (sure && context.mounted) {
                    await cubit.demolish(building);
                  }
                },
        ),
      ]);
    }

    final scrollBody = SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: fullScreen ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (fullScreen)
          Expanded(child: scrollBody)
        else
          Flexible(child: scrollBody),
        // Pinned: at the end of a long page nobody would see it.
        if (state.actionError != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 14, 6),
            child: _ErrorLine(
              text: s.error(
                state.actionError!.code,
                network: state.actionError!.isNetwork,
              ),
            ),
          ),
        if (bottomBar != null) bottomBar,
      ],
    );
  }
}

/// Large interior + isometric sprite banner for Screen 31 (design 06 #31).
class _UpgradeHeroBanner extends StatelessWidget {
  const _UpgradeHeroBanner({
    required this.type,
    required this.level,
    required this.scaffold,
  });

  final String type;
  final int level;
  final bool scaffold;

  @override
  Widget build(BuildContext context) {
    final interior = GameArt.buildingInterior(type);
    final spritePath = CityIsoLayout.spriteAsset(
      type,
      level: level,
      constructingNew: scaffold,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 158,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (interior != null)
              GameAssetImage(
                assetPath: interior,
                fit: BoxFit.cover,
                decodeWidth: MediaQuery.sizeOf(context).width,
                fallback: const ColoredBox(color: Color(0xFF152236)),
              )
            else
              const ColoredBox(color: Color(0xFF152236)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x14000000),
                    Color(0x22000000),
                    Color(0xCC0A1220),
                  ],
                  stops: [0.0, 0.55, 1.0],
                ),
              ),
            ),
            Center(
              child: GameAssetImage(
                assetPath: spritePath,
                width: 132,
                height: 132,
                decodeWidth: 220,
                fallback: BuildingSprite(
                  type: type,
                  scaffold: scaffold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatLine extends StatelessWidget {
  const _StatLine({
    required this.label,
    required this.value,
    this.accent = false,
  });

  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppTheme.sand,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                color: accent ? const Color(0xFF6CD97B) : AppTheme.ivory,
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      );
}

class _PrereqRow extends StatelessWidget {
  const _PrereqRow({
    required this.icon,
    required this.text,
    required this.to,
  });

  final IconData icon;
  final String text;
  final CityDestination to;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsetsDirectional.fromSTEB(10, 5, 6, 5),
        decoration: BoxDecoration(
          color: const Color(0x40C9504B),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xAAFF7A70), width: 1),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: const Color(0xFFFFB2A8)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Color(0xFFFFD6D1),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 6),
            GoButton(to: to),
          ],
        ),
      );
}

class _ResourceRequirementRow extends StatelessWidget {
  const _ResourceRequirementRow({
    required this.resource,
    required this.requiredAmount,
    required this.availableAmount,
    this.showGo = true,
  });

  final String resource;
  final int requiredAmount;
  final double availableAmount;
  final bool showGo;

  void _showExact(BuildContext context) {
    final s = AppStrings.of(context);
    final enough = availableAmount >= requiredAmount;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => GameDialog(
        title: s.resource(resource),
        actions: [
          GameButton(
            label: s.ok,
            onTap: () => Navigator.of(dialogContext).pop(),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.exactCost, style: const TextStyle(color: AppTheme.sand)),
                Text(
                  s.exactAmount(requiredAmount),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ivory,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.exactBalance,
                    style: const TextStyle(color: AppTheme.sand)),
                Text(
                  s.exactAmount(availableAmount.floor()),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: enough ? AppTheme.ivory : const Color(0xFFFF7A70),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final enough = availableAmount >= requiredAmount;
    final haveText = s.compactAmount(availableAmount);
    final needText =
        s.compactAmount(requiredAmount, rounding: CompactRounding.ceil);

    return GestureDetector(
      onTap: () => _showExact(context),
      child: Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 4),
        decoration: BoxDecoration(
          color: enough ? const Color(0xB80E1A2B) : const Color(0x40C9504B),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enough ? const Color(0x44D9A441) : const Color(0xAAFF7A70),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            GameAssetImage(
              assetPath: GameArt.resource(resource),
              width: 28,
              height: 28,
              decodeWidth: 48,
              fallback: ResourceIcon(resource, size: 22),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      haveText,
                      style: TextStyle(
                        color: enough
                            ? AppTheme.ivory
                            : const Color(0xFFFF9A90),
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      ' / ',
                      style: TextStyle(
                        color: AppTheme.sand,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      needText,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (enough)
              const Icon(
                Icons.check_circle,
                size: 20,
                color: Color(0xFF6CD97B),
              )
            else if (showGo)
              GoButton(to: CityDestination.building(_producerFor(resource)))
            else
              const Icon(
                Icons.error_outline,
                size: 20,
                color: Color(0xFFFF7A70),
              ),
          ],
        ),
      ),
    );
  }

  static String _producerFor(String resource) => switch (resource) {
        'wheat' => 'farm',
        'wood' => 'sawmill',
        'stone' => 'quarry',
        'dinar' => 'market',
        'iron' => 'iron_mine',
        _ => 'warehouse',
      };
}

class _PinnedActionBar extends StatelessWidget {
  const _PinnedActionBar({
    required this.primary,
    this.secondary,
    this.guided = false,
  });

  /// Leaves room for the guide arrow, so it never covers the page above.
  final bool guided;
  final Widget primary;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsetsDirectional.fromSTEB(14, guided ? 32 : 8, 14, 10),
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

// ---------------------------------------------------------------- empty places

class _NewBuilding extends StatelessWidget {
  const _NewBuilding({required this.type, required this.state});

  final String type;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final entry = state.city!.entry(type);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Header(
            type: type,
            title: s.buildTitle(type),
            subtitle: s.description(type),
            faded: true),
        const SizedBox(height: 16),
        if (entry != null)
          _BuildOption(
              entry: entry, state: state, plot: null, showTitle: false),
      ],
    );
  }
}

class _PlotChoices extends StatelessWidget {
  const _PlotChoices({required this.plot, required this.state});

  final int plot;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final info = city.plots.where((p) => p.plot == plot).firstOrNull;
    final opensAt = info?.opensAtPalace ?? 99;

    if (city.palaceLevel < opensAt) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline, size: 40, color: AppTheme.sand),
          const SizedBox(height: 8),
          Text('${s.plot} $plot',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(s.opensAtPalace(opensAt),
              style: const TextStyle(color: AppTheme.sand)),
          const SizedBox(height: 10),
          const GoButton(to: CityDestination.building('palace')),
        ],
      );
    }

    final reservedTypes = city.plots
        .map((p) => p.onlyType)
        .whereType<String>()
        .toSet();
    final choices = city.catalog.where((e) {
      if (!e.onPlot) return false;
      if (info?.onlyType != null) return e.type == info!.onlyType;
      return !reservedTypes.contains(e.type) && e.type != 'iron_mine';
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${s.emptyPlot} · $plot',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(s.chooseBuilding, style: const TextStyle(color: AppTheme.sand)),
        const SizedBox(height: 12),
        for (final entry in choices)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 10),
            child: _BuildOption(
                entry: entry, state: state, plot: plot, showTitle: true),
          ),
      ],
    );
  }
}

class _BuildOption extends StatelessWidget {
  const _BuildOption(
      {required this.entry,
      required this.state,
      required this.plot,
      required this.showTitle});

  final CatalogEntry entry;
  final CityState state;
  final int? plot;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final unlocked = city.palaceLevel >= entry.unlockPalace;
    final afford = state.canAfford(entry.buildCost);
    final enabled = unlocked && afford && !city.builderBusy && !state.busy;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTitle)
          Row(
            children: [
              SizedBox(
                  width: 56,
                  height: 56,
                  child: BuildingSprite(type: entry.type)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.building(entry.type),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(s.description(entry.type),
                        style: const TextStyle(
                            color: AppTheme.sand, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        if (showTitle) const SizedBox(height: 8),
        if (!unlocked)
          RequirementLine(
            text: s.opensAtPalace(entry.unlockPalace),
            to: const CityDestination.building('palace'),
          )
        else ...[
          _CostRow(cost: entry.buildCost, state: state),
          const SizedBox(height: 6),
          _InfoRow(
            icon: Icons.schedule,
            label: s.duration,
            value: s.clockChange(entry.buildBaseSeconds ?? 0, entry.buildSeconds),
          ),
          if (city.builderBusy)
            RequirementLine(
              icon: Icons.construction,
              text: s.buildersBusy,
              to: CityDestination.builder,
            ),
          if (!afford) MissingResources(cost: entry.buildCost, state: state),
          const SizedBox(height: 10),
          GuideSpotlight(
            active: enabled && GuideStep.of(city)?.building == entry.type,
            circular: false,
            child: GameButton(
              label: s.build,
              icon: Icons.construction,
              height: 48,
              busy: state.busy,
              onTap: enabled
                  ? () =>
                      context.read<CityCubit>().build(entry.type, plot: plot)
                  : null,
            ),
          ),
        ],
      ],
    );

    return showTitle
        ? Container(
            padding: const EdgeInsetsDirectional.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1A28),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x55D9A441)),
            ),
            child: content,
          )
        : content;
  }
}

// ---------------------------------------------------------------- small pieces

class _Header extends StatelessWidget {
  const _Header({
    required this.type,
    required this.title,
    required this.subtitle,
    this.faded = false,
  });

  final String type;
  final String title;
  final String subtitle;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final interior = GameArt.buildingInterior(type);

    if (interior != null && !faded) {
      final spritePath = CityIsoLayout.spriteAsset(type);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 132,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GameAssetImage(
                    assetPath: interior,
                    fit: BoxFit.cover,
                    decodeWidth: MediaQuery.sizeOf(context).width,
                    fallback: const ColoredBox(color: Color(0xFF1A2A3B)),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x28000000), Color(0xDF0A121C)],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: GameAssetImage(
                        assetPath: spritePath,
                        width: 96,
                        height: 96,
                        decodeWidth: 160,
                        fallback: const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    bottom: 8,
                    start: 12,
                    end: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: Kit2Colors.title,
                            fontWeight: FontWeight.w900,
                            shadows: const [
                              Shadow(color: Colors.black, blurRadius: 5),
                            ],
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.description(type),
            style: const TextStyle(color: AppTheme.sand, fontSize: 12.5),
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 104,
          height: 92,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF3CF7A), Color(0xFFD9A441), Color(0xFF7D5413)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x88000000),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const RadialGradient(
                center: Alignment(0, -0.2),
                radius: 0.9,
                colors: [Color(0xFF8AA558), Color(0xFF4F6B30)],
              ),
            ),
            padding: const EdgeInsetsDirectional.all(5),
            child: BuildingSprite(type: type, faded: faded),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFFF3CF7A),
                  fontWeight: FontWeight.w800,
                  shadows: const [
                    Shadow(color: Colors.black, blurRadius: 4),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (!faded) ...[
                const SizedBox(height: 5),
                Text(
                  s.description(type),
                  style: const TextStyle(color: AppTheme.sand, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CostRow extends StatelessWidget {
  const _CostRow({required this.cost, required this.state});

  final Map<String, int> cost;
  final CityState state;

  void _showCostDetail(
    BuildContext context,
    String resource,
    int requiredAmount,
    double availableAmount,
  ) {
    final s = AppStrings.of(context);
    final enough = availableAmount >= requiredAmount;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => GameDialog(
        title: s.resource(resource),
        actions: [
          GameButton(
            label: s.ok,
            onTap: () => Navigator.of(dialogContext).pop(),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.exactCost,
                    style: const TextStyle(color: AppTheme.sand)),
                Text(
                  s.exactAmount(requiredAmount),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ivory,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.exactBalance,
                    style: const TextStyle(color: AppTheme.sand)),
                Text(
                  s.exactAmount(availableAmount.floor()),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: enough ? AppTheme.ivory : const Color(0xFFFF7A70),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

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
              final available = state.amountOfType(item.key);
              final enough = available >= item.value;
              return GestureDetector(
                onTap: () =>
                    _showCostDetail(context, item.key, item.value, available),
                child: Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.ink,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color:
                            enough ? AppTheme.line : const Color(0xFFD9534F)),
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
                ),
              );
            },
          ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(
      {required this.icon,
      required this.label,
      required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.sand),
          const SizedBox(width: 8),
          Expanded(
              child: Text(label, style: const TextStyle(color: AppTheme.sand))),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine({required this.text});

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
