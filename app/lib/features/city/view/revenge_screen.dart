import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../bloc/city_cubit.dart';
import '../data/social.dart';

/// Who attacked my city in the last three days (night 3, stage 4). No bonus, only a way there.
class RevengeScreen extends StatefulWidget {
  const RevengeScreen({super.key, this.onShowOnMap});

  /// Called with the attacker's coordinates when the player taps "show on map".
  final void Function(int x, int y)? onShowOnMap;

  @override
  State<RevengeScreen> createState() => _RevengeScreenState();
}

class _RevengeScreenState extends State<RevengeScreen> {
  List<RevengeTarget> _attackers = const [];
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
      final attackers = await context.read<CityCubit>().fetchRevenge();
      if (!mounted) return;
      setState(() {
        _attackers = attackers;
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

  String? _reason(AppStrings s, String? code) => switch (code) {
        'shielded' => s.revengeShielded,
        'palace_gap' => s.revengePalaceGap,
        'same_alliance' => s.revengeSameAlliance,
        null => null,
        _ => s.revengeBlocked,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Screen(
      title: s.revengeTitle,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : _attackers.isEmpty
                  ? Center(
                      key: const ValueKey('revenge_empty'),
                      child: Text(
                        s.revengeEmpty,
                        style: const TextStyle(color: AppTheme.sand, fontSize: 13),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                      itemCount: _attackers.length,
                      separatorBuilder: (_, __) =>
                          const Divider(color: Color(0x226B7C93)),
                      itemBuilder: (context, i) {
                        final target = _attackers[i];
                        final loot = target.loot.entries
                            .where((e) => e.value > 0)
                            .map((e) => '${s.resource(e.key)} ${s.compactAmount(e.value)}')
                            .join(' · ');
                        final reason = _reason(s, target.blockedReason);

                        return Padding(
                          key: ValueKey('revenge_row_${target.cityId}'),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      target.allianceTag == null
                                          ? target.name
                                          : '${target.name} [${target.allianceTag}]',
                                      style: const TextStyle(
                                        color: AppTheme.ivory,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${s.revengeAttacks(target.attacks)} · (${target.x}, ${target.y})',
                                      style: const TextStyle(
                                          color: AppTheme.sand, fontSize: 11),
                                    ),
                                    if (loot.isNotEmpty)
                                      Text(
                                        '${s.revengeTook}: $loot',
                                        style: const TextStyle(
                                            color: AppTheme.sand, fontSize: 11),
                                      ),
                                    if (reason != null)
                                      Text(
                                        reason,
                                        key: ValueKey(
                                            'revenge_blocked_${target.cityId}'),
                                        style: const TextStyle(
                                          color: Color(0xFFE05246),
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              TextButton(
                                key: ValueKey('revenge_map_${target.cityId}'),
                                onPressed: target.canAttack
                                    ? () => widget.onShowOnMap
                                        ?.call(target.x, target.y)
                                    : null,
                                child: Text(s.revengeShowOnMap),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
    );
  }
}
