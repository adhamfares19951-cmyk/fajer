import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';
import '../data/city.dart';

const _formations = ['balanced', 'shield_wall', 'spearhead', 'skirmish'];
const _presets = ['bandits_1', 'bandits_5', 'bandits_10'];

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

          final recruitedHeroes =
              city.heroes.roster.where((h) => h.recruited && h.id != null).toList();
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
                    border: Border(bottom: BorderSide(color: Color(0x44D9A441))),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_ios_new,
                            color: Color(0xFFF3CF7A), size: 18),
                      ),
                      Expanded(
                        child: Text(
                          s.battleSim,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFF3CF7A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          selected: _tab == 0,
                          onSelected: (_) => setState(() => _tab = 0),
                          label: Center(
                            child: Text(s.battleSim,
                                style: const TextStyle(color: AppTheme.ivory)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          selected: _tab == 1,
                          onSelected: (_) {
                            setState(() => _tab = 1);
                            _loadReports();
                          },
                          label: Center(
                            child: Text(s.battleReports,
                                style: const TextStyle(color: AppTheme.ivory)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.actionError != null)
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 8),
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
                                  ChoiceChip(
                                    selected: _preset == p,
                                    onSelected: (_) =>
                                        setState(() => _preset = p),
                                    label: Text(
                                      s.presetName(p),
                                      style: const TextStyle(
                                          color: AppTheme.ivory, fontSize: 12),
                                    ),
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
                                  ChoiceChip(
                                    selected: _formation == f,
                                    onSelected: (_) =>
                                        setState(() => _formation = f),
                                    avatar: GameAssetImage(
                                      assetPath: GameAssetImage.formation(f),
                                      width: 20,
                                      height: 20,
                                      fallback: const Icon(Icons.shield,
                                          size: 15, color: AppTheme.gold),
                                    ),
                                    label: Text(
                                      s.formationName(f),
                                      style: const TextStyle(
                                          color: AppTheme.ivory, fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            // Hero picker
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ChoiceChip(
                                  selected: _heroId == null,
                                  onSelected: (_) =>
                                      setState(() => _heroId = null),
                                  label: Text(
                                    s.noHeroSelected,
                                    style: const TextStyle(
                                        color: AppTheme.ivory, fontSize: 12),
                                  ),
                                ),
                                for (final h in recruitedHeroes)
                                  ChoiceChip(
                                    selected: _heroId == h.id,
                                    onSelected: (_) =>
                                        setState(() => _heroId = h.id),
                                    label: Text(
                                      '${s.hero(h.key)} (${s.level} ${h.level})',
                                      style: const TextStyle(
                                          color: AppTheme.ivory, fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            // Army summary
                            Container(
                              padding: const EdgeInsetsDirectional.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0E1A28),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: const Color(0x44D9A441)),
                              ),
                              child: Text(
                                troopsPayload.isEmpty
                                    ? s.noTroopsYet
                                    : '${s.totalTroops}: ${city.totalTroops}',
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
                                  child: FilledButton.icon(
                                    onPressed: state.busy ||
                                            troopsPayload.isEmpty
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
                                    icon: const Icon(Icons.play_arrow),
                                    label: Text(s.runSimulation),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: state.busy ||
                                            troopsPayload.isEmpty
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
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFFB54135),
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(Icons.flash_on),
                                    label: Text(s.runPractice),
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
                                    final winner = r['winner'] as String?;
                                    final won = winner == 'attacker';
                                    final draw = winner == 'draw';
                                    final outcomeKey = won
                                        ? 'victory'
                                        : draw
                                            ? 'draw'
                                            : 'defeat';
                                    final target =
                                        (r['target_label'] as String?) ??
                                            'bandits_1';
                                    return Card(
                                      color: const Color(0xFF0E1A28),
                                      child: ListTile(
                                        leading: GameAssetImage(
                                          assetPath: GameAssetImage.battleReport(
                                              outcomeKey),
                                          width: 32,
                                          height: 32,
                                          fallback: Icon(
                                            won
                                                ? Icons.emoji_events
                                                : Icons.shield_outlined,
                                            color: won
                                                ? const Color(0xFFF3CF7A)
                                                : const Color(0xFFFF7A70),
                                          ),
                                        ),
                                        title: Text(
                                          '${won ? s.victory : s.defeat} · ${s.presetName(target)}',
                                          style: const TextStyle(
                                            color: AppTheme.ivory,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        subtitle: Text(
                                          '${s.woundedLabel}: ${(r['attacker'] as Map?)?['wounded_total'] ?? 0} · ${s.deadLabel}: ${(r['attacker'] as Map?)?['dead_total'] ?? 0}',
                                          style: const TextStyle(
                                              color: AppTheme.sand),
                                        ),
                                        onTap: () =>
                                            _showPlaybackDialog(context, r),
                                      ),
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

  void _showPlaybackDialog(BuildContext context, Map<String, dynamic> data) {
    showDialog<void>(
      context: context,
      builder: (_) => _BattlePlaybackDialog(data: data),
    );
  }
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

  List<Map<String, dynamic>> get _rounds =>
      ((widget.data['round_log'] as List?) ?? const [])
          .map((e) => e as Map<String, dynamic>)
          .toList();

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
    final won = widget.data['winner'] == 'attacker';
    final atk = (widget.data['attacker'] as Map?) ?? const {};
    final def = (widget.data['defender'] as Map?) ?? const {};
    final initAtk = ((atk['initial_power'] as num?) ?? 1).toDouble();
    final initDef = ((def['initial_power'] as num?) ?? 1).toDouble();
    final current = _rounds.isEmpty ? null : _rounds[_roundIdx];
    final curAtk = current == null
        ? ((atk['remaining_power'] as num?) ?? 0).toDouble()
        : ((current['attacker_power'] as num?) ?? 0).toDouble();
    final curDef = current == null
        ? ((def['remaining_power'] as num?) ?? 0).toDouble()
        : ((current['defender_power'] as num?) ?? 0).toDouble();
    final done = _rounds.isEmpty || _roundIdx >= _rounds.length - 1;

    return AlertDialog(
      backgroundColor: const Color(0xFF0E1A28),
      title: Text(
        done ? (won ? s.victory : s.defeat) : s.roundLabel(_roundIdx + 1),
        style: TextStyle(
          color: done
              ? (won ? const Color(0xFFF3CF7A) : const Color(0xFFFF7A70))
              : AppTheme.ivory,
          fontWeight: FontWeight.w900,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.myCity, style: const TextStyle(color: AppTheme.sand)),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: initAtk <= 0 ? 0 : (curAtk / initAtk).clamp(0.0, 1.0),
              minHeight: 12,
              backgroundColor: const Color(0xFF081018),
              color: const Color(0xFF56AD5E),
            ),
          ),
          const SizedBox(height: 12),
          const Text('العدو', style: TextStyle(color: AppTheme.sand)),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: initDef <= 0 ? 0 : (curDef / initDef).clamp(0.0, 1.0),
              minHeight: 12,
              backgroundColor: const Color(0xFF081018),
              color: const Color(0xFFD9534F),
            ),
          ),
          if (done) ...[
            const SizedBox(height: 14),
            Text(
              '${s.woundedLabel}: ${atk['wounded_total'] ?? 0}  ·  ${s.deadLabel}: ${atk['dead_total'] ?? 0}',
              style: const TextStyle(
                color: AppTheme.ivory,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (((widget.data['xp_gained'] as num?) ?? 0) > 0)
              Text(
                '+${widget.data['xp_gained']} XP',
                style: const TextStyle(
                  color: Color(0xFF8FCB92),
                  fontWeight: FontWeight.w900,
                ),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
