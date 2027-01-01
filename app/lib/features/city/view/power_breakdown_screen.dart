import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/widgets/game_asset_image.dart';
import '../bloc/city_cubit.dart';

Future<void> showPowerBreakdownScreen(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const PowerBreakdownScreen(),
      ),
    ),
  );
}

/// Where the player's own power comes from. Every number is the server's (`GET /city/power`).
class PowerBreakdownScreen extends StatefulWidget {
  const PowerBreakdownScreen({super.key});

  @override
  State<PowerBreakdownScreen> createState() => _PowerBreakdownScreenState();
}

class _PowerBreakdownScreenState extends State<PowerBreakdownScreen> {
  Map<String, dynamic>? _data;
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
      final data = await context.read<CityCubit>().fetchPowerBreakdown();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  static String _picture(String key) => switch (key) {
        'buildings' => GameArt.menu('city'),
        'troops' => GameArt.menu('army'),
        'research' => GameArt.researchBranch('military'),
        'heroes' => GameArt.menu('heroes'),
        'emir' => GameArt.rank('commander'),
        'pets' => GameArt.pet('saker_falcon'),
        _ => GameArt.menu('power'),
      };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Screen(
      title: s.powerBreakdown,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : _list(s),
    );
  }

  Widget _list(AppStrings s) {
    final total = (_data?['total'] as num?)?.toInt() ?? 0;
    final parts = [
      for (final p in (_data?['parts'] as List?) ?? const [])
        (
          key: ((p as Map)['key'] as String?) ?? '',
          power: (p['power'] as num?)?.toInt() ?? 0,
        ),
    ]..sort((a, b) => b.power.compareTo(a.power));

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      children: [
        Text(
          s.exactAmount(total),
          key: const ValueKey('power_total'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Kit2Colors.title,
            fontSize: 26,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        for (final part in parts) ...[
          _PartCard(
            key: ValueKey('power_part_${part.key}'),
            picture: _picture(part.key),
            label: s.powerPart(part.key),
            power: part.power,
            share: total <= 0 ? 0 : part.power / total,
          ),
          const SizedBox(height: 8),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            s.powerBreakdownNote,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.sand,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _PartCard extends StatelessWidget {
  const _PartCard({
    super.key,
    required this.picture,
    required this.label,
    required this.power,
    required this.share,
  });

  final String picture;
  final String label;
  final int power;

  /// Part of the whole, 0 to 1.
  final double share;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Kit2Card(
      child: Row(
        children: [
          GameAssetImage(
            assetPath: picture,
            width: 40,
            height: 40,
            decodeWidth: 80,
            fallback: const Icon(Icons.shield, color: Kit2Colors.title),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.exactAmount(power),
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Kit2Bar(parts: [(share, Kit2Colors.title)]),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppStrings.ltr('${(share * 100).toStringAsFixed(1)}%'),
                      style:
                          const TextStyle(color: AppTheme.sand, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
