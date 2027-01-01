import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../bloc/city_cubit.dart';

Future<void> showPalaceMilestonesScreen(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const PalaceMilestonesScreen(),
      ),
    ),
  );
}

/// What every Palace level opens, what the player has reached, and the next
/// station with how many levels are left. Everything comes from the server
/// (`GET /city/palace-milestones`).
class PalaceMilestonesScreen extends StatefulWidget {
  const PalaceMilestonesScreen({super.key});

  @override
  State<PalaceMilestonesScreen> createState() => _PalaceMilestonesScreenState();
}

class _PalaceMilestonesScreenState extends State<PalaceMilestonesScreen> {
  List<Map<String, dynamic>> _rows = const [];
  int _palaceLevel = 0;
  ApiException? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<CityCubit>().fetchPalaceMilestones();
      if (!mounted) return;
      setState(() {
        _palaceLevel = (data['palace_level'] as num?)?.toInt() ?? 0;
        _rows = [
          for (final row in (data['milestones'] as List?) ?? const [])
            Map<String, dynamic>.from(row as Map),
        ];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.of(e);
        _loading = false;
      });
    }
  }

  static String openText(AppStrings s, Map<String, dynamic> open) {
    final key = open['key'] as String? ?? '';
    final value = (open['value'] as num?)?.toInt() ?? 0;
    return switch (open['kind']) {
      'building' => '${s.milestoneKindBuilding}: ${s.building(key)}',
      'plot' => '${s.milestoneKindPlot}: ${AppStrings.ltr('$key')}',
      'builder' => '${s.milestoneKindBuilder}: ${AppStrings.ltr('$value')}',
      'requires' =>
        '${s.milestoneKindRequires}: '
            '${key == 'any_camp' ? s.milestoneAnyCamp : s.building(key)} '
            '${s.level} ${AppStrings.ltr('$value')}',
      _ => key,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Screen(
      title: s.palaceMilestones,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : _rows.isEmpty
                  ? Kit2Empty(s.comingSoon)
                  : _list(s),
    );
  }

  Widget _list(AppStrings s) {
    final nextIndex = _rows.indexWhere(
      (row) => (row['reached'] as bool? ?? false) == false,
    );

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      itemCount: _rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final row = _rows[index];
        final level = (row['level'] as num?)?.toInt() ?? 0;
        final reached = row['reached'] as bool? ?? false;
        final next = index == nextIndex;
        final opens = [
          for (final open in (row['opens'] as List?) ?? const [])
            Map<String, dynamic>.from(open as Map),
        ];

        return Kit2Card(
          key: ValueKey('milestone_$level'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    reached ? Icons.check_circle : Icons.lock_outline,
                    size: 18,
                    color: reached
                        ? Kit2Colors.mine
                        : next
                            ? Kit2Colors.title
                            : AppTheme.sand,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${s.level} ${AppStrings.ltr('$level')}',
                    style: TextStyle(
                      color: next
                          ? Kit2Colors.title
                          : reached
                              ? AppTheme.ivory
                              : AppTheme.sand,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Spacer(),
                  if (reached)
                    Text(
                      s.milestoneReached,
                      style: const TextStyle(
                        color: Kit2Colors.mine,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  else if (next)
                    Text(
                      s.milestoneLevelsLeft(level - _palaceLevel),
                      key: const ValueKey('milestone_levels_left'),
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              for (final open in opens)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    openText(s, open),
                    style: const TextStyle(
                      color: AppTheme.ivory,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
