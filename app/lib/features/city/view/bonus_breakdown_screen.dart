import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../bloc/city_cubit.dart';

Future<void> showBonusBreakdownScreen(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: const BonusBreakdownScreen(),
      ),
    ),
  );
}

/// Read-only per-stat & per-source bonus breakdown sourced from BonusResolver (Milestone 15).
class BonusBreakdownScreen extends StatefulWidget {
  const BonusBreakdownScreen({super.key});

  @override
  State<BonusBreakdownScreen> createState() => _BonusBreakdownScreenState();
}

class _BonusBreakdownScreenState extends State<BonusBreakdownScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Why the last load failed.
  ApiException? _error;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<CityCubit>().fetchBonusBreakdown();
      if (!mounted) return;
      setState(() {
        _data = res;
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

  String _pct(num value) => '${(value.toDouble() * 100).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final stats = ((_data?['stats'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        backgroundColor: AppTheme.panel,
        foregroundColor: AppTheme.ivory,
        titleSpacing: 0,
        centerTitle: true,
        title: GameTitleRibbon(title: s.bonusBreakdownTitle),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.gold))
          : _error != null
              ? Kit2LoadError(
                  message: s.error(_error!.code, network: _error!.isNetwork),
                  onRetry: _load,
                )
              : stats.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.all(24),
                        child: Text(
                          s.bonusEmpty,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: AppTheme.sand, fontSize: 14),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsetsDirectional.all(14),
                      itemCount: stats.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final row = stats[index];
                        final statKey = (row['stat'] as String?) ?? '';
                        final total = (row['total'] as num?) ?? 0;
                        final globalCap = (row['global_cap'] as num?) ?? 1.0;
                        final sources = ((row['sources'] as List?) ?? const [])
                            .map((e) => Map<String, dynamic>.from(e as Map))
                            .toList();

                        return Container(
                          padding: const EdgeInsetsDirectional.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF152232),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0x55D9A441)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.stat(statKey),
                                      style: const TextStyle(
                                        color: AppTheme.ivory,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '+${_pct(total)} / ${_pct(globalCap)}',
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      color: Color(0xFF63BD69),
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(
                                  color: Color(0x33D9A441), height: 16),
                              for (final src in sources)
                                Padding(
                                  padding:
                                      const EdgeInsetsDirectional.symmetric(
                                          vertical: 3),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          s.bonusSourceName(
                                              (src['source'] as String?) ?? ''),
                                          style: const TextStyle(
                                            color: AppTheme.sand,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${AppStrings.ltr('+${_pct((src['effective'] as num?) ?? 0)}')} '
                                        '(${s.bonusCapLabel} ${AppStrings.ltr(_pct((src['cap'] as num?) ?? 0))})',
                                        style: TextStyle(
                                          color:
                                              (src['capped'] as bool? ?? false)
                                                  ? const Color(0xFFF3CF7A)
                                                  : AppTheme.ivory,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
    );
  }
}
