import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/clock/server_clock.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../city/view/army_sheet.dart';
import '../../city/view/troop_count_field.dart';
import '../../city/bloc/city_cubit.dart';
import '../../city/data/city.dart';
import '../data/rally_models.dart';
import '../data/rally_repository.dart';
import 'troop_selection.dart';

/// Opens a bottom sheet to start a new alliance rally against a player city or Big Raider Camp.
Future<RallyInfo?> showOpenRallySheet(
  BuildContext context, {
  required String targetType,
  required int toX,
  required int toY,
  required String targetTitle,
  int? targetLevel,
  RallyRepository? repository,
}) {
  final cityCubit = context.read<CityCubit>();
  final clock = context.read<ServerClock>();
  final repo = repository ?? context.read<RallyRepository>();

  return showModalBottomSheet<RallyInfo?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: clock),
        RepositoryProvider.value(value: repo),
      ],
      child: BlocProvider.value(
        value: cityCubit,
        child: OpenRallySheet(
          targetType: targetType,
          toX: toX,
          toY: toY,
          targetTitle: targetTitle,
          targetLevel: targetLevel,
        ),
      ),
    ),
  );
}

class OpenRallySheet extends StatefulWidget {
  const OpenRallySheet({
    super.key,
    required this.targetType,
    required this.toX,
    required this.toY,
    required this.targetTitle,
    this.targetLevel,
  });

  final String targetType;
  final int toX;
  final int toY;
  final String targetTitle;
  final int? targetLevel;

  @override
  State<OpenRallySheet> createState() => _OpenRallySheetState();
}

class _OpenRallySheetState extends State<OpenRallySheet> {
  final Map<String, int> _selected = {};
  late int _durationMinutes;
  String _formation = 'balanced';
  int? _heroId;
  bool _submitting = false;
  String? _errorText;

  bool get _isCamp => widget.targetType == 'big_raider_camp';

  @override
  void initState() {
    super.initState();
    final durations = context
            .read<CityCubit>()
            .state
            .city
            ?.rules
            .rallyDurationsMinutes ??
        const [5, 10, 15];
    _durationMinutes = durations.isNotEmpty ? durations.first : 5;
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshTroops());
  }

  /// The army may have changed since the city was last loaded (an attack, a march home).
  Future<void> _refreshTroops() async {
    final cubit = context.read<CityCubit>();
    await cubit.load();
    final city = cubit.state.city;
    if (!mounted || city == null) return;
    if (clampTroopSelection(_selected, city)) setState(() {});
  }

  int get _selectedTotal =>
      _selected.values.fold(0, (sum, value) => sum + value);

  String? _blockReason(City city, AppStrings s) {
    if (city.marches.length >= city.maxMarches) {
      return s.error('march_slots_full');
    }
    if (_isCamp && city.emir.energy < city.rules.rallyCampEnergyCost) {
      return s.error('not_enough_energy');
    }
    if (_selectedTotal > city.army.marchCap) {
      return s.error('march_cap_exceeded');
    }
    return null;
  }

  Future<void> _submit(City city) async {
    final s = AppStrings.of(context);
    final clock = context.read<ServerClock>();
    final repo = context.read<RallyRepository>();

    final payload = <Map<String, dynamic>>[];
    for (final entry in _selected.entries) {
      if (entry.value <= 0) continue;
      final parts = entry.key.split(':');
      payload.add({
        'type': parts[0],
        'tier': int.parse(parts[1]),
        'count': entry.value,
      });
    }
    if (payload.isEmpty) return;

    // Rule 3: PvP city rally warns when player has an active shield; PvE camp rally does NOT.
    final hasActiveShield =
        city.shieldUntil != null && city.shieldUntil!.isAfter(clock.now());
    if (!_isCamp && hasActiveShield) {
      final ok = await confirmAction(
        context,
        title: s.rallyShieldWarningTitle,
        message: s.rallyShieldWarningBody,
        confirmLabel: s.rallyOpenButton,
      );
      if (!ok || !mounted) return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final rally = await repo.openRally(
        targetType: widget.targetType,
        toX: widget.toX,
        toY: widget.toY,
        durationMinutes: _durationMinutes,
        troops: payload,
        formation: _formation,
        heroId: _heroId,
      );
      if (!mounted) return;
      await context.read<CityCubit>().load();
      if (!mounted) return;
      Navigator.of(context).pop(rally);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = s.error(e.code, network: e.isNetwork);
      });
      if (!e.isNetwork) await _refreshTroops();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = s.error(null, network: true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = context.select((CityCubit c) => c.state.city);
    final fmt = NumberFormat.decimalPattern('en');

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF7162536), Color(0xF90C1520)],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Color(0xBBD9A441), width: 1.8)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.86,
          ),
          child: city == null
              ? const SizedBox(height: 120)
              : SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: const Color(0x99D9A441),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${s.rallyOpenTitle} · ${widget.targetTitle}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.gold,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            '${s.rallyMarchCapLabel}: ${AppStrings.ltr('${fmt.format(_selectedTotal)} / ${fmt.format(city.army.marchCap)}')}',
                            style: const TextStyle(
                              color: AppTheme.sand,
                              fontSize: 12.5,
                            ),
                          ),
                          if (_isCamp)
                            Text(
                              '${s.energy}: ${AppStrings.ltr('${city.rules.rallyCampEnergyCost}')}',
                              style: const TextStyle(
                                color: Color(0xFF7BD389),
                                fontSize: 12.5,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Kit2Section(s.rallyDurationLabel),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final mins in city.rules.rallyDurationsMinutes)
                            _Kit2ChoicePill(
                              key: ValueKey('rally_dur_$mins'),
                              label: s.rallyMinutes(mins),
                              selected: _durationMinutes == mins,
                              onTap: () =>
                                  setState(() => _durationMinutes = mins),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Kit2Section(s.formation),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final f in const [
                            'balanced',
                            'shield_wall',
                            'spearhead',
                            'skirmish',
                          ])
                            _Kit2ChoicePill(
                              label: s.formationName(f),
                              selected: _formation == f,
                              onTap: () => setState(() => _formation = f),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildHeroPicker(city, s),
                      const SizedBox(height: 12),
                      _buildTroopSliders(city, s, fmt),
                      if (_blockReason(city, s) case final String block) ...[
                        const SizedBox(height: 10),
                        Text(
                          block,
                          key: const ValueKey('open_rally_block_reason'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF8E80),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (_errorText != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _errorText!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF8E80),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      if (city.rules.rallyMinParticipants > 1) ...[
                        const SizedBox(height: 8),
                        Text(
                          s.rallyMinParticipants(
                              city.rules.rallyMinParticipants),
                          key: const ValueKey('open_rally_min_participants'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.sand,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      GameButton(
                        key: const ValueKey('open_rally_submit_btn'),
                        label: s.rallyOpenButton,
                        variant: GameButtonVariant.gold,
                        busy: _submitting,
                        onTap: _submitting ||
                                _selectedTotal <= 0 ||
                                _blockReason(city, s) != null
                            ? null
                            : () => _submit(city),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildHeroPicker(City city, AppStrings s) {
    final heroes = city.heroes.roster
        .where((h) => h.recruited && h.id != null)
        .toList();
    if (heroes.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Kit2Section(s.rallyLeaderHeroLabel),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _Kit2ChoicePill(
              label: s.noHero,
              selected: _heroId == null,
              onTap: () => setState(() => _heroId = null),
            ),
            for (final h in heroes)
              _Kit2ChoicePill(
                label: s.hero(h.key),
                selected: _heroId == h.id,
                onTap: () => setState(() => _heroId = h.id),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTroopSliders(City city, AppStrings s, NumberFormat fmt) {
    final troops = city.troops.where((t) => t.count > 0).toList();
    if (troops.isEmpty) {
      return Text(
        s.noTroopsAvailable,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.sand, fontSize: 13),
      );
    }

    return Column(
      children: [
        for (final stack in troops)
          Builder(
            builder: (_) {
              final key = '${stack.type}:${stack.tier}';
              final current = _selected[key] ?? 0;
              final maxForRow = stack.count;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Kit2Card(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: ItemTile(
                              picture:
                                  GameArt.troopTier(stack.type, stack.tier),
                              name: s.troop(stack.type),
                              rarity: GameArt.gradeRarity(stack.tier),
                              cornerBadge: '${stack.tier}',
                              fallbackIcon: troopIcon(stack.type),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${s.troop(stack.type)} T${stack.tier}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          TroopCountField(
                            key: ValueKey('open_rally_count_$key'),
                            value: current,
                            max: maxForRow,
                            onChanged: (v) =>
                                setState(() => _selected[key] = v),
                          ),
                        ],
                      ),
                      Slider(
                        key: ValueKey('open_rally_slider_$key'),
                        value: current.toDouble().clamp(0, maxForRow.toDouble()),
                        min: 0,
                        max: maxForRow.toDouble(),
                        activeColor: Kit2Colors.line,
                        onChanged: (v) =>
                            setState(() => _selected[key] = v.round()),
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

class _Kit2ChoicePill extends StatelessWidget {
  const _Kit2ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFF2B4166)
                  : const Color(0xCC0D1626),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? Kit2Colors.line : const Color(0x55D9A441),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Kit2Colors.title : AppTheme.ivory,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
}
