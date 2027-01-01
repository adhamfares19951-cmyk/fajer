import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../bloc/city_cubit.dart';

Future<void> showBuildingLevelsScreen(
  BuildContext context, {
  required String type,
  required int myLevel,
}) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: BuildingLevelsScreen(type: type, myLevel: myLevel),
      ),
    ),
  );
}

/// Every level of one building, from 1 to its max, with the player's own level
/// highlighted. Every number is the server's (`GET /buildings/{type}/levels`).
class BuildingLevelsScreen extends StatefulWidget {
  const BuildingLevelsScreen({
    super.key,
    required this.type,
    required this.myLevel,
  });

  final String type;
  final int myLevel;

  @override
  State<BuildingLevelsScreen> createState() => _BuildingLevelsScreenState();
}

class _BuildingLevelsScreenState extends State<BuildingLevelsScreen> {
  final ScrollController _scroll = ScrollController();

  /// The player's own level card, so the list can open exactly on it.
  final GlobalKey _myLevelKey = GlobalKey();
  List<Map<String, dynamic>> _rows = const [];
  ApiException? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data =
          await context.read<CityCubit>().fetchBuildingLevels(widget.type);
      if (!mounted) return;
      setState(() {
        _rows = [
          for (final row in (data['levels'] as List?) ?? const [])
            Map<String, dynamic>.from(row as Map),
        ];
        _loading = false;
      });
      _openAtMyLevel();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.of(e);
        _loading = false;
      });
    }
  }

  /// Puts the player's own level card fully on screen as soon as it is laid out.
  ///
  /// A ListView only builds the rows near the viewport, so the player's row may
  /// not exist yet. Jump by the average row height first, then centre the card
  /// once it is really in the tree.
  void _openAtMyLevel() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final index = _rows.indexWhere(
        (row) => ((row['level'] as num?)?.toInt() ?? 0) == widget.myLevel,
      );
      if (index > 0) {
        final position = _scroll.position;
        final content = position.maxScrollExtent + position.viewportDimension;
        final perRow = content / _rows.length;
        final target = (index * perRow).clamp(0.0, position.maxScrollExtent);
        _scroll.jumpTo(target);
        // The row is laid out on the next frame; centre it once it exists.
        WidgetsBinding.instance.addPostFrameCallback((_) => _centreOnMyLevel());
        return;
      }
      _centreOnMyLevel();
    });
  }

  void _centreOnMyLevel() {
    if (!mounted) return;
    final cardContext = _myLevelKey.currentContext;
    if (cardContext == null) return;
    Scrollable.ensureVisible(
      cardContext,
      alignment: 0.5,
      duration: Duration.zero,
    );
  }

  Widget _card(Map<String, dynamic> row, int index) {
    final level = (row['level'] as num?)?.toInt() ?? index + 1;
    final mine = level == widget.myLevel;

    final card = _LevelCard(
      key: ValueKey('level_row_$level'),
      row: row,
      mine: mine,
    );
    return mine ? KeyedSubtree(key: _myLevelKey, child: card) : card;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Screen(
      title: '${s.buildingLevels} · ${s.building(widget.type)}',
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : _rows.isEmpty
                  ? Kit2Empty(s.comingSoon)
                  : ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                      children: [
                        for (var index = 0; index < _rows.length; index++) ...[
                          if (index > 0) const SizedBox(height: 8),
                          _card(_rows[index], index),
                        ],
                      ],
                    ),
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({super.key, required this.row, required this.mine});

  final Map<String, dynamic> row;
  final bool mine;

  static String _effectValue(AppStrings s, String key, num value) {
    if (key == 'training_speed') {
      return AppStrings.ltr('${(value * 100).round()}%');
    }
    if (key == 'top_tier') {
      return AppStrings.ltr('T${value.toInt()}');
    }
    if (key == 'production_per_hour') {
      return '${s.compactAmount(value)}${s.perHour}';
    }
    return s.compactAmount(value);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final level = (row['level'] as num?)?.toInt() ?? 0;
    final power = (row['power'] as num?)?.toInt() ?? 0;
    final cost = (row['cost'] as Map?) ?? const {};
    final seconds = (row['base_seconds'] as num?)?.toInt() ?? 0;
    final palace = (row['requires_palace'] as num?)?.toInt();
    final effects = [
      for (final e in (row['effects'] as List?) ?? const [])
        Map<String, dynamic>.from(e as Map),
    ];

    return Kit2Card(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '${s.level} ${AppStrings.ltr('$level')}',
                style: TextStyle(
                  color: mine ? Kit2Colors.mine : AppTheme.ivory,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (mine) ...[
                const SizedBox(width: 8),
                Container(
                  key: ValueKey('level_mine_$level'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Kit2Colors.mine.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    s.levelsMyLevel,
                    style: const TextStyle(
                      color: Kit2Colors.mine,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                s.compactAmount(power),
                style: const TextStyle(
                  color: Kit2Colors.title,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              for (final entry in cost.entries)
                if ((entry.value as num? ?? 0) > 0)
                  Text(
                    '${s.resource(entry.key)} ${s.compactAmount(entry.value as num)}',
                    style: const TextStyle(
                      color: AppTheme.sand,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              Text(
                s.formatClock(Duration(seconds: seconds)),
                style: const TextStyle(
                  color: AppTheme.sand,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (palace != null && palace > 0)
                Text(
                  s.needsPalace(palace),
                  style: const TextStyle(
                    color: Kit2Colors.wounded,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          if (effects.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 3,
              children: [
                for (final effect in effects)
                  Text(
                    '${s.effectLabel(effect['key'] as String? ?? '')}: '
                    '${_effectValue(s, effect['key'] as String? ?? '', (effect['value'] as num?) ?? 0)}',
                    style: const TextStyle(
                      color: Kit2Colors.info,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
