import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../bloc/city_cubit.dart';
import '../data/city_destination.dart';
import '../data/next_step.dart';

/// Where a suggestion's "go" leads (night 3, stage 5).
CityDestination destinationForStep(NextStep step) => switch (step.place) {
      'building' => CityDestination.building(step.key ?? 'palace'),
      'builder' => CityDestination.builder,
      'upgradeAny' => CityDestination.upgradeAny,
      'army' => CityDestination.army,
      'train' => CityDestination.train,
      'heal' => CityDestination.heal,
      'research' => CityDestination.research,
      'heroes' => CityDestination.heroes,
      'forge' => CityDestination.forge,
      'inventory' => CityDestination.inventory,
      'map' => CityDestination.map,
      'alliance' => CityDestination.alliance,
      'quests' => CityDestination.quests,
      'tutorial' => CityDestination.tutorial(step.key ?? ''),
      _ => CityDestination.upgradeAny,
    };

Future<void> showNextStepsSheet(
  BuildContext context, {
  required void Function(CityDestination) onGo,
}) {
  final cubit = context.read<CityCubit>();
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _NextStepsSheet(onGo: onGo),
    ),
  );
}

class _NextStepsSheet extends StatefulWidget {
  const _NextStepsSheet({required this.onGo});

  final void Function(CityDestination) onGo;

  @override
  State<_NextStepsSheet> createState() => _NextStepsSheetState();
}

class _NextStepsSheetState extends State<_NextStepsSheet> {
  List<NextStep> _steps = const [];
  bool _loading = true;
  ApiException? _error;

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
      final steps = await context.read<CityCubit>().fetchNextSteps();
      if (!mounted) return;
      setState(() {
        _steps = steps;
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

  String _sentence(AppStrings s, NextStep step) {
    final building = step.buildingType == null
        ? null
        : s.building(step.buildingType!);

    if (step.kind == 'upgrade_building' && step.forPalace) {
      return s.nextStepPalaceSentence(building ?? '', step.level);
    }

    return s.nextStepSentence(step.kind, building: building, number: step.count > 0 ? step.count : step.level);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Sheet(
      title: s.nextStepsTitle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (_error != null)
              Column(
                children: [
                  Text(
                    s.nextStepsFailed,
                    style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                  ),
                  TextButton(onPressed: _load, child: Text(s.retry)),
                ],
              )
            else if (_steps.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  s.nextStepsEmpty,
                  style: const TextStyle(color: AppTheme.ivory, fontSize: 12),
                ),
              )
            else
              ..._steps.map(
                (step) => Padding(
                  key: ValueKey('next_step_${step.kind}'),
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _sentence(s, step),
                          style: const TextStyle(
                            color: AppTheme.ivory,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        key: ValueKey('next_step_go_${step.kind}'),
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onGo(destinationForStep(step));
                        },
                        child: Text(s.nextStepsGo),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
