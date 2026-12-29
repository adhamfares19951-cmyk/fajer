import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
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
Future<void> showBattleScreen(BuildContext context) {
  final cubit = context.read<CityCubit>()..clearActionError();

  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const BattleScreen(),
      ),
    ),
  );
}

class BattleScreen extends StatefulWidget {
  const BattleScreen({super.key});

  @override
  State<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends State<BattleScreen> {
  int _tab = 0; // 0 = simulator, 1 = reports
  String _formation = 'shield_wall';
  String _preset = 'bandits_1';
  int? _heroId;
  List<Map<String, dynamic>> _reports = const [];
  bool _loadingReports = false;

  Future<void> _loadReports() async {
    setState(() => _loadingReports = true);
    try {
      final list = await context.read<CityCubit>().fetchBattleReports();
      if (mounted) setState(() => _reports = list);
    } catch (_) {}
    if (mounted) setState(() => _loadingReports = false);
  }

  List<Map<String, dynamic>> _cityTroopPayload(City city) => city.troops
      .where((t) => t.count > 0)
      .map((t) => {'type': t.type, 'tier': t.tier, 'count': t.count})
      .toList();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);

    return GameScreenScaffold(
      bgKey: 'battle',
      scrimOpacity: 0.34,
      useSafeArea: false,
      body: BlocBuilder<CityCubit, CityState>(
        builder: (context, state) {
          final city = state.city;
          if (city == null) {
            return const Center(child: CircularProgressIndicator());
          }

          final recruitedHeroes = city.heroes.roster
              .where((h) => h.recruited && h.id != null)
              .toList();
          final troopsPayload = _cityTroopPayload(city);
          final cubit = context.read<CityCubit>();

          return SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
                  decoration: const BoxDecoration(
                    border:
                        Border(bottom: BorderSide(color: Color(0x44D9A441))),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_ios_new,
                            color: Color(0xFFF3CF7A), size: 18),
                      ),
                      Expanded(
                        child: Center(
                          child: GameTitleRibbon(title: s.battleSim),
                        ),
                      ),
                      const SizedBox(width: 48), // balances the back button
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.all(12),
                  child: GameTabs<int>(
                    current: _tab,
                    items: [
                      (0, s.battleSim, Icons.play_arrow),
                      (1, s.battleReports, Icons.military_tech),
                    ],
                    onChanged: (tab) {
                      setState(() => _tab = tab);
                      if (tab == 1) _loadReports();
                    },
                  ),
                ),
                if (state.actionError != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 8),
                    child: Text(
                      s.error(state.actionError!.code,
                          network: state.actionError!.isNetwork),
                      style: const TextStyle(color: Color(0xFFFF9A90)),
                    ),
                  ),
                Expanded(
                  child: _tab == 0
                      ? ListView(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                              14, 0, 14, 24),
                          children: [
                            // Target preset
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final p in _presets)
                                  GameChip(
                                    label: s.presetName(p),
                                    selected: _preset == p,
                                    onTap: () => setState(() => _preset = p),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            // Formation selector
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final f in _formations)
                                  GameChip(
                                    label: s.formationName(f),
                                    selected: _formation == f,
                                    onTap: () => setState(() => _formation = f),
                                    leading: GameAssetImage(
                                      assetPath: GameArt.formation(f),
                                      width: 26,
                                      height: 26,
                                      borderRadius: BorderRadius.circular(6),
                                      fallback: const Icon(Icons.shield,
                                          size: 15, color: AppTheme.gold),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            // The chosen formation, seen from above
                            Center(
                              child: GameAssetImage(
                                assetPath: GameArt.formation(_formation),
                                width: 150,
                                height: 150,
                                borderRadius: BorderRadius.circular(14),
                                fallback: const SizedBox.shrink(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            // Hero picker
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                GameChip(
                                  label: s.noHeroSelected,
                                  selected: _heroId == null,
                                  onTap: () => setState(() => _heroId = null),
                                ),
                                for (final h in recruitedHeroes)
                                  GameChip(
                                    label:
                                        '${s.hero(h.key)} (${s.level} ${h.level})',
                                    selected: _heroId == h.id,
                                    onTap: () => setState(() => _heroId = h.id),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            // Army summary
                            GamePanel.card(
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
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: GameButton(
                                    label: s.runSimulation,
                                    icon: Icons.play_arrow,
                                    onTap: state.busy || troopsPayload.isEmpty
                                        ? null
                                        : () async {
                                            final sim =
                                                await cubit.simulateBattle(
                                              troops: troopsPayload,
                                              formation: _formation,
                                              presetKey: _preset,
                                              heroId: _heroId,
                                            );
                                            if (sim != null &&
                                                context.mounted) {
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
                                    onTap: state.busy || troopsPayload.isEmpty
                                        ? null
                                        : () async {
                                            final rep =
                                                await cubit.practiceBattle(
                                              troops: troopsPayload,
                                              formation: _formation,
                                              presetKey: _preset,
                                              heroId: _heroId,
                                            );
                                            if (rep != null &&
                                                context.mounted) {
                                              _showPlaybackDialog(context, rep);
                                            }
                                          },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      : _loadingReports
                          ? const Center(child: CircularProgressIndicator())
                          : _reports.isEmpty
                              ? Center(
                                  child: Text(
                                    s.noReportsYet,
                                    style:
                                        const TextStyle(color: AppTheme.sand),
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsetsDirectional.fromSTEB(
                                      14, 0, 14, 24),
                                  itemCount: _reports.length,
                                  itemBuilder: (context, i) {
                                    final r = _reports[i];
                                    final report = BattleReportView(r);
                                    final target = report.opponent ??
                                        s.battleTarget(report.targetLabel);
                                    return GameListCard(
                                      leading: GameAssetImage(
                                        assetPath:
                                            GameArt.reportBannerFor(
                                          outcome: report.outcome,
                                          isDefender: report.isDefender,
                                        ),
                                        width: 84,
                                        height: 52,
                                        fit: BoxFit.cover,
                                        borderRadius: BorderRadius.circular(8),
                                        fallback: Icon(
                                          report.won
                                              ? Icons.emoji_events
                                              : Icons.shield_outlined,
                                          color: report.won
                                              ? const Color(0xFFF3CF7A)
                                              : const Color(0xFFFF7A70),
                                        ),
                                      ),
                                      title: Text(
                                        '${s.get(report.outcome)} · $target',
                                        style: const TextStyle(
                                          color: AppTheme.ivory,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${report.isDefender ? s.reportDefended : s.reportAttacked}\n${s.woundedLabel}: ${s.compactAmount(report.myWounded)} · ${s.deadLabel}: ${s.compactAmount(report.myDead)}',
                                        style: const TextStyle(
                                            color: AppTheme.sand),
                                      ),
                                      onTap: () =>
                                          _showPlaybackDialog(context, r),
                                    );
                                  },
                                ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showPlaybackDialog(BuildContext context, Map<String, dynamic> data) =>
      showBattlePlaybackDialog(context, data);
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
