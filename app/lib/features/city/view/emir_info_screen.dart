import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../bloc/city_cubit.dart';
import 'bonus_breakdown_screen.dart';
import 'power_breakdown_screen.dart';

Future<void> showEmirInfoScreen(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const EmirInfoScreen(),
      ),
    ),
  );
}

/// Everything about the player's own Emir in one place: power, battle record,
/// economy and military bonuses (night 1, stage 3). The record is the server's
/// (`GET /city/record`); the economy numbers are the ones already in the city.
class EmirInfoScreen extends StatefulWidget {
  const EmirInfoScreen({super.key});

  @override
  State<EmirInfoScreen> createState() => _EmirInfoScreenState();
}

class _EmirInfoScreenState extends State<EmirInfoScreen> {
  Map<String, dynamic> _record = const {};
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
      final data = await context.read<CityCubit>().fetchCityRecord();
      if (!mounted) return;
      setState(() {
        _record = Map<String, dynamic>.from(
          (data['record'] as Map?) ?? const {},
        );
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

  int _count(String key) => (_record[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = context.watch<CityCubit>().state.city;

    return Kit2Screen(
      title: s.emirInfo,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                  children: [
                    _Section(
                      title: s.emirInfoPower,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            s.exactAmount(city?.power ?? 0),
                            key: const ValueKey('emir_power_total'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Kit2Colors.title,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _LinkButton(
                            key: const ValueKey('emir_power_button'),
                            label: s.emirOpenPower,
                            onTap: () => showPowerBreakdownScreen(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _Section(
                      title: s.emirInfoRecord,
                      child: _recordBody(s),
                    ),
                    const SizedBox(height: 8),
                    _Section(
                      title: s.emirInfoEconomy,
                      child: _economyBody(s, city),
                    ),
                    const SizedBox(height: 8),
                    _Section(
                      title: s.emirInfoMilitary,
                      child: _LinkButton(
                        key: const ValueKey('emir_bonus_button'),
                        label: s.emirOpenBonuses,
                        onTap: () => showBonusBreakdownScreen(context),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _recordBody(AppStrings s) {
    final rows = <(String, int)>[
      (s.recordAttackWins, _count('attack_wins')),
      (s.recordAttackLosses, _count('attack_losses')),
      (s.recordDefenseWins, _count('defense_wins')),
      (s.recordDefenseLosses, _count('defense_losses')),
      (s.recordPveWins, _count('pve_wins')),
      (s.recordPveLosses, _count('pve_losses')),
    ];
    final total = rows.fold<int>(0, (sum, row) => sum + row.$2);
    final wins = _count('attack_wins') +
        _count('defense_wins') +
        _count('pve_wins');

    if (total == 0) {
      return Text(
        s.emirNoBattles,
        key: const ValueKey('emir_no_battles'),
        style: const TextStyle(
          color: AppTheme.sand,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    row.$1,
                    style: const TextStyle(
                      color: AppTheme.sand,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  s.exactAmount(row.$2),
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                s.recordWinRate,
                style: const TextStyle(
                  color: AppTheme.sand,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              AppStrings.ltr('${(wins * 100 / total).toStringAsFixed(1)}%'),
              key: const ValueKey('emir_win_rate'),
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _economyBody(AppStrings s, dynamic city) {
    final resources = (city?.resources as List?) ?? const [];
    final warehouse = city?.warehouse;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final resource in resources)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.resource('${resource.type}'),
                    style: const TextStyle(
                      color: AppTheme.sand,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${s.compactAmount(resource.ratePerHour)}${s.perHour}',
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        if (warehouse != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.warehouseCapacity,
                  style: const TextStyle(
                    color: AppTheme.sand,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                s.compactAmount(warehouse.capacity),
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.warehouseProtected,
                  style: const TextStyle(
                    color: AppTheme.sand,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                s.compactAmount(warehouse.protectedPerResource),
                style: const TextStyle(
                  color: AppTheme.ivory,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Kit2Card(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Kit2Colors.title,
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      );
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.chevron_left, size: 18, color: Kit2Colors.title),
          label: Text(
            label,
            style: const TextStyle(
              color: Kit2Colors.title,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
}
