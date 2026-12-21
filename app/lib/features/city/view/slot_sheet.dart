import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';
import 'army_sheet.dart';
import 'building_sprite.dart';
import 'city_scene.dart';
import 'emir_forge_screen.dart';
import 'heroes_screen.dart';
import 'pets_hunt_screen.dart';
import 'research_sheet.dart';

IconData resourceIcon(String type) => switch (type) {
      'wheat' => Icons.grass,
      'wood' => Icons.forest,
      'stone' => Icons.landscape,
      'dinar' => Icons.paid,
      _ => Icons.circle,
    };

/// 4,950 under 100k, then 120K / 1.2M.
String formatAmount(num value) => value.abs() < 100000
    ? NumberFormat.decimalPattern('en').format(value.floor())
    : NumberFormat.compact(locale: 'en').format(value);

/// Opens the sheet for one place of the city. It stays live: timers count down,
/// and after a build it turns into the new building's page.
Future<void> showSlotSheet(BuildContext context, CitySlot slot) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xF7162536), Color(0xF90C1520)],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: Color(0xBBD9A441), width: 1.8),
          ),
          boxShadow: [
            BoxShadow(color: Color(0xCC000000), blurRadius: 18, offset: Offset(0, -4)),
          ],
        ),
        child: Column(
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
            const SizedBox(height: 14),
            Flexible(child: SlotSheet(slot: slot, hostContext: context)),
          ],
        ),
      ),
    ),
  );
}

class SlotSheet extends StatelessWidget {
  const SlotSheet({super.key, required this.slot, required this.hostContext});

  final CitySlot slot;
  final BuildContext hostContext;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) return const SizedBox(height: 120);

        final building = slot.isPlot
            ? city.buildingOnPlot(slot.plot!)
            : city.buildingOfType(slot.type!);

        final Widget body;
        if (building != null) {
          body = _BuildingDetails(
            building: building,
            state: state,
            hostContext: hostContext,
          );
        } else if (slot.isPlot) {
          body = _PlotChoices(plot: slot.plot!, state: state);
        } else {
          body = _NewBuilding(type: slot.type!, state: state);
        }

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .8),
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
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
            ),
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
  });

  final BuildingInfo building;
  final CityState state;
  final BuildContext hostContext;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = state.city!;
    final action = city.actionFor(building.id);
    final next = building.next;
    final cubit = context.read<CityCubit>();

    final children = <Widget>[
      _Header(
        type: building.type,
        title: s.building(building.type),
        subtitle: building.level == 0
            ? s.underConstruction
            : '${s.level} ${building.level} / ${building.maxLevel}',
        scaffold: building.level == 0,
      ),
      if (building.productionPerHour > 0) ...[
        const SizedBox(height: 8),
        _InfoRow(
          icon: Icons.trending_up,
          label: s.production,
          value: '+${formatAmount(building.productionPerHour)}${s.perHour}',
        ),
      ],
      if (building.type == 'barracks' && building.level > 0) ...[
        const SizedBox(height: 12),
        _OrnateButton(
          onPressed: () {
            Navigator.of(context).pop();
            showArmySheet(hostContext, initialTab: ArmyTab.train);
          },
          icon: Icons.military_tech,
          label: s.trainTroops,
          gradient: const [Color(0xFFB54135), Color(0xFF7B241B)],
          foreground: Colors.white,
        ),
      ],
      if (building.type == 'hospital' && building.level > 0) ...[
        const SizedBox(height: 12),
        _OrnateButton(
          onPressed: () {
            Navigator.of(context).pop();
            showArmySheet(hostContext, initialTab: ArmyTab.heal);
          },
          icon: Icons.local_hospital,
          label: s.healTroops,
          gradient: const [Color(0xFF56AD5E), Color(0xFF2F6F36)],
          foreground: Colors.white,
        ),
      ],
      if (building.type == 'house_of_wisdom' && building.level > 0) ...[
        const SizedBox(height: 12),
        _OrnateButton(
          onPressed: () {
            Navigator.of(context).pop();
            showResearchSheet(hostContext);
          },
          icon: Icons.menu_book,
          label: s.researchTree,
          gradient: const [Color(0xFF3E7CB1), Color(0xFF214A6E)],
          foreground: Colors.white,
        ),
      ],
      if (building.type == 'hero_hall' && building.level > 0) ...[
        const SizedBox(height: 12),
        _OrnateButton(
          onPressed: () {
            Navigator.of(context).pop();
            showHeroesScreen(hostContext);
          },
          icon: Icons.military_tech,
          label: s.menu('heroes'),
          gradient: const [Color(0xFF8A54C9), Color(0xFF4F2B7F)],
          foreground: Colors.white,
        ),
      ],
      if (building.type == 'forge' && building.level > 0) ...[
        const SizedBox(height: 12),
        _OrnateButton(
          onPressed: () {
            Navigator.of(context).pop();
            showEmirForgeScreen(hostContext, initialTab: EmirForgeTab.forge);
          },
          icon: Icons.handyman,
          label: s.forgeTab,
          gradient: const [Color(0xFFC97A2B), Color(0xFF7D4512)],
          foreground: Colors.white,
        ),
      ],
      if (building.type == 'mews' && building.level > 0) ...[
        const SizedBox(height: 12),
        _OrnateButton(
          onPressed: () {
            Navigator.of(context).pop();
            showPetsHuntScreen(hostContext);
          },
          icon: Icons.pets,
          label: s.petsHuntTitle,
          gradient: const [Color(0xFF2E8B6E), Color(0xFF195240)],
          foreground: Colors.white,
        ),
      ],
      const SizedBox(height: 16),
    ];

    if (action != null) {
      final now = state.now ?? DateTime.now().toUtc();
      final left = action.leftAt(now);
      final price = city.rules.speedupPrice(left);

      children.addAll([
        Text(
          building.level == 0
              ? s.underConstruction
              : '${s.upgrading} → ${s.level} ${action.toLevel}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Container(
          height: 14,
          decoration: BoxDecoration(
            color: const Color(0xFF0A121B),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x99D9A441), width: 1.1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: LinearProgressIndicator(
              value: action.progressAt(now),
              minHeight: 14,
              backgroundColor: Colors.transparent,
              color: const Color(0xFF63BD69),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          AppStrings.clock(left),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Color(0xFFF3CF7A),
            shadows: [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        const SizedBox(height: 12),
        if (price == 0)
          _OrnateButton(
            onPressed: state.busy
                ? null
                : () => cubit.speedup(action, withGold: false),
            icon: Icons.bolt,
            label: s.finishFree,
            gradient: const [Color(0xFF56AD5E), Color(0xFF2F6F36)],
            foreground: Colors.white,
          )
        else
          _OrnateButton(
            onPressed: state.busy || city.gold < price
                ? null
                : () => cubit.speedup(action, withGold: true),
            icon: Icons.monetization_on,
            label: s.finishGold(price),
            gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
            foreground: const Color(0xFF241704),
          ),
      ]);
    } else if (next == null) {
      children.add(Text(s.maxLevel,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.gold)));
    } else {
      final palaceOk = next.requiresPalace == null ||
          city.palaceLevel >= next.requiresPalace!;
      final afford = state.canAfford(next.cost);
      final enabled = palaceOk && afford && !city.builderBusy && !state.busy;

      children.addAll([
        Text(s.upgradeTo(next.level),
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        _CostRow(cost: next.cost, state: state),
        const SizedBox(height: 10),
        _InfoRow(
            icon: Icons.schedule,
            label: s.duration,
            value: (next.baseSeconds != null && next.baseSeconds! > next.seconds)
                ? '${AppStrings.clock(Duration(seconds: next.baseSeconds!))} → ${AppStrings.clock(Duration(seconds: next.seconds))}'
                : AppStrings.clock(Duration(seconds: next.seconds)),
            ltr: true),
        _InfoRow(
            icon: Icons.shield,
            label: s.powerGain,
            value: '+${formatAmount(next.powerGain)}'),
        if (!palaceOk) _Warning(text: s.needsPalace(next.requiresPalace!)),
        if (palaceOk && city.builderBusy) _Warning(text: s.buildersBusy),
        if (palaceOk && !afford) _Warning(text: s.notEnough),
        const SizedBox(height: 14),
        _OrnateButton(
          onPressed: enabled ? () => cubit.upgrade(building) : null,
          icon: Icons.upgrade,
          label: s.upgrade,
          busy: state.busy,
          gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
          foreground: const Color(0xFF241704),
        ),
      ]);
    }

    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children);
  }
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
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${s.emptyPlot} · $plot',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(s.chooseBuilding, style: const TextStyle(color: AppTheme.sand)),
        const SizedBox(height: 12),
        for (final entry in city.catalog.where((e) => e.onPlot))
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
          _Warning(text: s.opensAtPalace(entry.unlockPalace))
        else ...[
          _CostRow(cost: entry.buildCost, state: state),
          const SizedBox(height: 6),
          _InfoRow(
            icon: Icons.schedule,
            label: s.duration,
            value: (entry.buildBaseSeconds != null &&
                    entry.buildBaseSeconds! > entry.buildSeconds)
                ? '${AppStrings.clock(Duration(seconds: entry.buildBaseSeconds!))} → ${AppStrings.clock(Duration(seconds: entry.buildSeconds))}'
                : AppStrings.clock(Duration(seconds: entry.buildSeconds)),
            ltr: true,
          ),
          if (city.builderBusy) _Warning(text: s.buildersBusy),
          if (!afford) _Warning(text: s.notEnough),
          const SizedBox(height: 10),
          _OrnateButton(
            onPressed: enabled
                ? () => context.read<CityCubit>().build(entry.type, plot: plot)
                : null,
            icon: Icons.construction,
            label: s.build,
            busy: state.busy,
            gradient: const [Color(0xFFE9BA58), Color(0xFFA86F16)],
            foreground: const Color(0xFF241704),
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
    this.scaffold = false,
  });

  final String type;
  final String title;
  final String subtitle;
  final bool faded;
  final bool scaffold;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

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
            child: BuildingSprite(type: type, faded: faded, scaffold: scaffold),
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
                      color: enough ? AppTheme.line : const Color(0xFFD9534F)),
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

class _InfoRow extends StatelessWidget {
  const _InfoRow(
      {required this.icon,
      required this.label,
      required this.value,
      this.ltr = false});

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
          Icon(icon, size: 18, color: AppTheme.sand),
          const SizedBox(width: 8),
          Expanded(
              child: Text(label, style: const TextStyle(color: AppTheme.sand))),
          Text(
            value,
            textDirection: ltr ? TextDirection.ltr : null,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning({required this.text});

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
              child: Text(text,
                  style:
                      const TextStyle(color: Color(0xFFE0A85A), fontSize: 13))),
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

class _OrnateButton extends StatelessWidget {
  const _OrnateButton({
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
          height: 48,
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
                const _Spinner()
              else
                Icon(icon, size: 20, color: foreground),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: foreground,
                  fontSize: 15.5,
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

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
}
