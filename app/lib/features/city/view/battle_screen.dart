import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/battle_report_view.dart';
import '../data/city.dart';

const _formations = ['balanced', 'shield_wall', 'spearhead', 'skirmish'];
const _presets = ['bandits_1', 'bandits_5', 'bandits_10'];

/// Opens the interactive 6-round animated battle playback dialog for any report payload.
Future<void> showBattlePlaybackDialog(
  BuildContext context,
  Map<String, dynamic> data,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _BattlePlaybackDialog(data: data),
    );

/// Opens the Battle Simulator & Interactive 6-Round Reports screen.
Future<void> showBattleScreen(BuildContext context, {bool reports = false}) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: BattleScreen(reports: reports),
      ),
    ),
  );
}

class BattleScreen extends StatefulWidget {
  const BattleScreen({super.key, this.reports = false});

  /// Opens on the reports instead of the simulator.
  final bool reports;

  @override
  State<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends State<BattleScreen> {
  late int _tab = widget.reports ? 1 : 0; // 0 = simulator, 1 = reports
  String _formation = 'shield_wall';
  String _preset = 'bandits_1';
  int? _heroId;
  List<Map<String, dynamic>> _reports = const [];
  bool _loadingReports = false;

  /// Why the reports could not be loaded.
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    if (widget.reports) _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() {
      _loadingReports = true;
      _error = null;
    });
    try {
      final list = await context.read<CityCubit>().fetchBattleReports();
      if (mounted) setState(() => _reports = list);
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.of(e));
    }
    if (mounted) setState(() => _loadingReports = false);
  }

  List<Map<String, dynamic>> _cityTroopPayload(City city) => city.troops
      .where((t) => t.count > 0)
      .map((t) => {'type': t.type, 'tier': t.tier, 'count': t.count})
      .toList();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return BlocBuilder<CityCubit, CityState>(
      builder: (context, state) {
        final city = state.city;
        if (city == null) {
          return Kit2Screen(
            title: s.battleSim,
            body: const Center(
              child: CircularProgressIndicator(color: Kit2Colors.title),
            ),
          );
        }

        final recruitedHeroes = city.heroes.roster
            .where((h) => h.recruited && h.id != null)
            .toList();
        final troopsPayload = _cityTroopPayload(city);
        final cubit = context.read<CityCubit>();

        return Kit2Screen(
          title: s.battleSim,
          tabs: Kit2Tabs<int>(
            current: _tab,
            items: [
              (value: 0, label: s.battleSim, count: 0),
              (value: 1, label: s.battleReports, count: 0),
            ],
            onChanged: (tab) {
              setState(() => _tab = tab);
              if (tab == 1) _loadReports();
            },
          ),
          body: Stack(
            fit: StackFit.expand,
            children: [
              GameAssetImage(
                assetPath: GameArt.uiBg('battle'),
                fit: BoxFit.cover,
                decodeWidth: MediaQuery.sizeOf(context).width,
                fallback: const SizedBox.shrink(),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x990B1526), Color(0xF20A1220)],
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.actionError != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xE63D1214),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE06D6D)),
                        ),
                        child: Text(
                          s.error(state.actionError!.code,
                              network: state.actionError!.isNetwork),
                          style: const TextStyle(
                            color: Color(0xFFFFD0CC),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: _tab == 0
                        ? ListView(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                                12, 8, 12, 16),
                            children: [
                              // Target preset
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  for (final p in _presets)
                                    _BattleChoicePill(
                                      label: s.presetName(p),
                                      selected: _preset == p,
                                      onTap: () => setState(() => _preset = p),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // Formation selector
                              Kit2Section(s.formation),
                              TileGrid(
                                columns: 4,
                                gap: 8,
                                children: [
                                  for (final f in _formations)
                                    Semantics(
                                      button: true,
                                      selected: _formation == f,
                                      label: s.formationName(f),
                                      excludeSemantics: true,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () =>
                                            setState(() => _formation = f),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ItemTile(
                                              picture: GameArt.formation(f),
                                              name: s.formationName(f),
                                              rarity: _formation == f
                                                  ? GameRarity.legendary
                                                  : GameRarity.rare,
                                              selected: _formation == f,
                                              fallbackIcon: Icons.shield,
                                            ),
                                            const SizedBox(height: 3),
                                            TwoLineName(
                                              s.formationName(f),
                                              fontSize: 11.5,
                                              color: _formation == f
                                                  ? Kit2Colors.title
                                                  : AppTheme.ivory,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              // Chosen formation preview
                              Center(
                                child: GameAssetImage(
                                  assetPath: GameArt.formation(_formation),
                                  width: 140,
                                  height: 140,
                                  decodeWidth: 280,
                                  borderRadius: BorderRadius.circular(14),
                                  fallback: const SizedBox.shrink(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              // Hero picker
                              Kit2Section(s.get('hero')),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _BattleChoicePill(
                                    label: s.noHeroSelected,
                                    selected: _heroId == null,
                                    onTap: () => setState(() => _heroId = null),
                                  ),
                                  for (final h in recruitedHeroes)
                                    _BattleChoicePill(
                                      label:
                                          '${s.hero(h.key)} (${s.level} ${h.level})',
                                      selected: _heroId == h.id,
                                      onTap: () =>
                                          setState(() => _heroId = h.id),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              // Army summary
                              Kit2Card(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                child: Text(
                                  troopsPayload.isEmpty
                                      ? s.noTroopsYet
                                      : '${s.totalTroops}: ${s.compactAmount(city.totalTroops)}',
                                  style: const TextStyle(
                                    color: AppTheme.ivory,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : _loadingReports
                            ? const Center(
                                child: CircularProgressIndicator(
                                    color: Kit2Colors.title))
                            : _error != null
                                ? Kit2LoadError(
                                    message: s.error(_error!.code,
                                        network: _error!.isNetwork),
                                    onRetry: _loadReports,
                                  )
                                : _reports.isEmpty
                                    ? Kit2Empty(s.noReportsYet)
                                    : ListView.separated(
                                        padding: const EdgeInsetsDirectional
                                            .fromSTEB(12, 8, 12, 16),
                                        itemCount: _reports.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 8),
                                        itemBuilder: (context, i) {
                                          final r = _reports[i];
                                          final report = BattleReportView(r);
                                          final target = report.opponent ??
                                              s.battleTarget(
                                                  report.targetLabel);
                                          return PictureCard(
                                            picture: GameArt.reportBannerFor(
                                              outcome: report.outcome,
                                              isDefender: report.isDefender,
                                            ),
                                            title:
                                                '${s.get(report.outcome)} · $target',
                                            titleColor: report.won
                                                ? Kit2Colors.title
                                                : Kit2Colors.theirs,
                                            accent: report.won
                                                ? Kit2Colors.line
                                                : Kit2Colors.theirs,
                                            lines: [
                                              report.isDefender
                                                  ? s.reportDefended
                                                  : s.reportAttacked,
                                              '${s.woundedLabel}: ${s.compactAmount(report.myWounded)} · ${s.deadLabel}: ${s.compactAmount(report.myDead)}',
                                            ],
                                            onTap: () =>
                                                _showPlaybackDialog(context, r),
                                          );
                                        },
                                      ),
                  ),
                ],
              ),
            ],
          ),
          bottom: _tab == 0
              ? Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  decoration: const BoxDecoration(
                    color: Color(0xF2080E18),
                    border: Border(top: BorderSide(color: Color(0x88D9A441))),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: GameButton(
                            label: s.runSimulation,
                            icon: Icons.play_arrow,
                            variant: GameButtonVariant.gold,
                            height: 44,
                            onTap: state.busy || troopsPayload.isEmpty
                                ? null
                                : () async {
                                    final sim = await cubit.simulateBattle(
                                      troops: troopsPayload,
                                      formation: _formation,
                                      presetKey: _preset,
                                      heroId: _heroId,
                                    );
                                    if (sim != null && context.mounted) {
                                      _showPlaybackDialog(context, sim);
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GameButton(
                            label: s.runPractice,
                            icon: Icons.flash_on,
                            variant: GameButtonVariant.green,
                            height: 44,
                            onTap: state.busy || troopsPayload.isEmpty
                                ? null
                                : () async {
                                    final rep = await cubit.practiceBattle(
                                      troops: troopsPayload,
                                      formation: _formation,
                                      presetKey: _preset,
                                      heroId: _heroId,
                                    );
                                    if (rep != null && context.mounted) {
                                      _showPlaybackDialog(context, rep);
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  void _showPlaybackDialog(BuildContext context, Map<String, dynamic> data) =>
      showBattlePlaybackDialog(context, data);
}

class _BattleChoicePill extends StatelessWidget {
  const _BattleChoicePill({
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
              color:
                  selected ? const Color(0xFF2B4166) : const Color(0xCC0D1626),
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

/// Interactive 6-round animated battle playback (bars shrinking per round, then final summary).
class _BattlePlaybackDialog extends StatefulWidget {
  const _BattlePlaybackDialog({required this.data});

  final Map<String, dynamic> data;

  @override
  State<_BattlePlaybackDialog> createState() => _BattlePlaybackDialogState();
}

class _BattlePlaybackDialogState extends State<_BattlePlaybackDialog> {
  Timer? _timer;
  int _roundIdx = 0;

  late final BattleReportView _report = BattleReportView(widget.data);
  late final List<Map<String, dynamic>> _rounds = _report.rounds;

  @override
  void initState() {
    super.initState();
    if (_rounds.length > 1) {
      _timer = Timer.periodic(const Duration(milliseconds: 900), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        if (_roundIdx < _rounds.length - 1) {
          setState(() => _roundIdx++);
        } else {
          t.cancel();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final myStart = _report.myStartPower;
    final theirStart = _report.theirStartPower;
    final current = _rounds.isEmpty ? null : _rounds[_roundIdx];
    final myPower =
        current == null ? _report.myEndPower : _report.myPowerIn(current);
    final theirPower =
        current == null ? _report.theirEndPower : _report.theirPowerIn(current);
    final loot = _report.loot;
    final done = _rounds.isEmpty || _roundIdx >= _rounds.length - 1;

    return GameDialog(
      title: done ? s.get(_report.outcome) : s.roundLabel(_roundIdx + 1),
      actions: [
        GameButton(
          label: s.ok,
          variant: GameButtonVariant.green,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (done) ...[
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GameAssetImage(
                      assetPath: GameArt.reportBannerFor(
                        outcome: _report.outcome,
                        isDefender: _report.isDefender,
                      ),
                      fit: BoxFit.cover,
                      decodeWidth: MediaQuery.sizeOf(context).width,
                      fallback: Icon(
                        _report.won
                            ? Icons.emoji_events
                            : Icons.shield_outlined,
                        size: 64,
                        color: AppTheme.gold,
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0xB8091018)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Text(s.myCity, style: const TextStyle(color: AppTheme.sand)),
          const SizedBox(height: 4),
          GameProgressBar(
            value: myStart <= 0 ? 0 : (myPower / myStart).clamp(0.0, 1.0),
            fillColor: const Color(0xFF56AD5E),
          ),
          const SizedBox(height: 12),
          Text(_report.opponent ?? s.enemySide,
              style: const TextStyle(color: AppTheme.sand)),
          const SizedBox(height: 4),
          GameProgressBar(
            value:
                theirStart <= 0 ? 0 : (theirPower / theirStart).clamp(0.0, 1.0),
            fillColor: const Color(0xFFD9534F),
          ),
          if (done) ...[
            const SizedBox(height: 14),
            Text(
              '${s.woundedLabel}: ${s.compactAmount(_report.myWounded)}  ·  ${s.deadLabel}: ${s.compactAmount(_report.myDead)}',
              style: const TextStyle(
                color: AppTheme.ivory,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (loot.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _report.isDefender ? s.lootLost : s.lootGained,
                    style: const TextStyle(color: AppTheme.sand),
                  ),
                  for (final e in loot.entries)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ResourceIcon(e.key),
                        const SizedBox(width: 4),
                        Text(
                          AppStrings.ltr(
                              '${_report.isDefender ? '−' : '+'}${s.compactAmount(e.value)}'),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _report.isDefender
                                ? const Color(0xFFFF9A90)
                                : const Color(0xFF8FCB92),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
            if (_report.xpGained > 0)
              Text(
                AppStrings.ltr('+${s.exactAmount(_report.xpGained)} XP'),
                style: const TextStyle(
                  color: Color(0xFF8FCB92),
                  fontWeight: FontWeight.w900,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
