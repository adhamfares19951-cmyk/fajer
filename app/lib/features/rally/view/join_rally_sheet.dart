import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/api/api_exception.dart';
import '../../../core/art/game_art.dart';
import '../../../core/clock/server_clock.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../city/view/army_sheet.dart';
import '../../city/view/troop_count_field.dart';
import '../../city/bloc/city_cubit.dart';
import '../../city/data/city.dart';
import '../data/rally_models.dart';
import '../data/rally_repository.dart';
import 'troop_selection.dart';

/// Opens a bottom sheet to join an existing alliance rally with live server preview.
Future<bool> showJoinRallySheet(
  BuildContext context, {
  required RallyInfo rally,
  RallyRepository? repository,
}) async {
  final cityCubit = context.read<CityCubit>();
  final clock = context.read<ServerClock>();
  final repo = repository ?? context.read<RallyRepository>();

  final joined = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: clock),
        RepositoryProvider.value(value: repo),
      ],
      child: BlocProvider.value(
        value: cityCubit,
        child: JoinRallySheet(rally: rally),
      ),
    ),
  );
  return joined == true;
}

class JoinRallySheet extends StatefulWidget {
  const JoinRallySheet({super.key, required this.rally});

  final RallyInfo rally;

  @override
  State<JoinRallySheet> createState() => _JoinRallySheetState();
}

class _JoinRallySheetState extends State<JoinRallySheet> {
  final Map<String, int> _selected = {};
  Timer? _previewDebounce;
  RallyJoinPreview? _preview;
  /// Bumped on every change of the troops, so an answer about older troops is dropped.
  int _previewSeq = 0;
  bool _loadingPreview = false;
  String? _previewError;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final city = context.read<CityCubit>().state.city;
    if (city != null) {
      final first = city.troops.where((t) => t.count > 0).firstOrNull;
      if (first != null) {
        final cap = city.army.marchCap;
        final rem = widget.rally.remainingCapacity;
        final initial = [first.count, cap, if (rem > 0) rem]
            .reduce((a, b) => a < b ? a : b);
        if (initial > 0) {
          _selected['${first.type}:${first.tier}'] = initial;
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchPreview();
      _refreshTroops();
    });
  }

  /// The army may have changed since the city was last loaded (an attack, a march home).
  Future<void> _refreshTroops() async {
    final cubit = context.read<CityCubit>();
    await cubit.load();
    final city = cubit.state.city;
    if (!mounted || city == null) return;
    if (clampTroopSelection(_selected, city)) await _fetchPreview();
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    super.dispose();
  }

  int get _selectedTotal =>
      _selected.values.fold(0, (sum, value) => sum + value);

  List<Map<String, dynamic>> _troopPayload() {
    final out = <Map<String, dynamic>>[];
    for (final entry in _selected.entries) {
      if (entry.value <= 0) continue;
      final parts = entry.key.split(':');
      out.add({
        'type': parts[0],
        'tier': int.parse(parts[1]),
        'count': entry.value,
      });
    }
    return out;
  }

  void _schedulePreview() {
    _previewDebounce?.cancel();
    setState(() {
      _previewSeq++;
      _loadingPreview = true;
      _previewError = null;
      _errorText = null;
    });
    _previewDebounce = Timer(const Duration(milliseconds: 220), _fetchPreview);
  }

  Future<void> _fetchPreview() async {
    if (!mounted) return;
    final seq = ++_previewSeq;
    final payload = _troopPayload();
    if (payload.isEmpty) {
      setState(() {
        _preview = null;
        _previewError = null;
        _loadingPreview = false;
      });
      return;
    }

    setState(() {
      _loadingPreview = true;
      _previewError = null;
    });
    try {
      final res = await context.read<RallyRepository>().previewJoin(
            rallyId: widget.rally.id,
            troops: payload,
          );
      if (!mounted || seq != _previewSeq) return;
      setState(() {
        _preview = res;
        _loadingPreview = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _previewSeq) return;
      setState(() {
        _loadingPreview = false;
        _previewError =
            AppStrings.of(context).error(e.code, network: e.isNetwork);
      });
    } catch (_) {
      if (!mounted || seq != _previewSeq) return;
      setState(() {
        _loadingPreview = false;
        _previewError = AppStrings.of(context).error(null, network: true);
      });
    }
  }

  /// Rule 4: Pre-disable Join with a clear translated reason for every preventable block.
  String? _blockReason(City city, AppStrings s) {
    final p = _preview;
    final marchCap = p?.marchCap ?? city.army.marchCap;
    final remainingCap =
        p?.rallyRemainingCapacity ?? widget.rally.remainingCapacity;
    final participantsCount =
        p?.participantsCount ?? widget.rally.participantsCount;
    final maxParticipants = p?.maxParticipants ?? widget.rally.maxParticipants;
    final energyCost = p?.energyCost ??
        (widget.rally.isBigRaiderCamp ? city.rules.rallyCampEnergyCost : 0);

    if (p?.palaceGapBlocked == true) {
      return s.error('target_palace_too_low');
    }
    if (p?.tooFar == true) {
      return s.error('too_far_for_rally');
    }
    if (participantsCount >= maxParticipants) {
      return s.error('rally_full');
    }
    if (city.marches.length >= city.maxMarches) {
      return s.error('march_slots_full');
    }
    if (energyCost > 0 && city.emir.energy < energyCost) {
      return s.error('not_enough_energy');
    }
    if (_selectedTotal > marchCap) {
      return s.error('march_cap_exceeded');
    }
    if (_selectedTotal > remainingCap) {
      return s.error('rally_capacity_exceeded');
    }
    return null;
  }

  Future<void> _submit(City city) async {
    final s = AppStrings.of(context);
    final clock = context.read<ServerClock>();
    final repo = context.read<RallyRepository>();
    final payload = _troopPayload();
    if (payload.isEmpty) return;

    // Rule 3: PvP city rally warns when player has an active shield; PvE camp rally does NOT.
    final hasActiveShield =
        city.shieldUntil != null && city.shieldUntil!.isAfter(clock.now());
    if (!widget.rally.isBigRaiderCamp && hasActiveShield) {
      final ok = await confirmAction(
        context,
        title: s.rallyShieldWarningTitle,
        message: s.rallyShieldWarningBody,
        confirmLabel: s.rallyJoinButton,
      );
      if (!ok || !mounted) return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await repo.joinRally(rallyId: widget.rally.id, troops: payload);
      if (!mounted) return;
      await context.read<CityCubit>().load();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = s.error(e.code, network: e.isNetwork);
      });
      if (!e.isNetwork) await _refreshTroops();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = s.error(null, network: true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final city = context.select((CityCubit c) => c.state.city);
    final fmt = NumberFormat.decimalPattern('en');

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF7162536), Color(0xF90C1520)],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Color(0xBBD9A441), width: 1.8)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: city == null
              ? const SizedBox(height: 120)
              : SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: const Color(0x99D9A441),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${s.rallyJoinTitle} · ${widget.rally.leaderName}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.gold,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Kit2Card(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              '${s.rallyTravelTimeLabel}: ${_loadingPreview ? '...' : _preview != null ? s.formatClock(Duration(seconds: _preview!.travelSeconds)) : '-'}',
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${s.rallyRemainingCapLabel}: ${AppStrings.ltr(fmt.format(_preview?.rallyRemainingCapacity ?? widget.rally.remainingCapacity))}',
                              style: const TextStyle(
                                color: AppTheme.sand,
                                fontSize: 12.5,
                              ),
                            ),
                            Text(
                              '${s.rallyMarchCapLabel}: ${AppStrings.ltr('${fmt.format(_selectedTotal)} / ${fmt.format(_preview?.marchCap ?? city.army.marchCap)}')}',
                              style: const TextStyle(
                                color: AppTheme.sand,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildTroopSliders(city, s, fmt),
                      if (_blockReason(city, s) case final String block) ...[
                        const SizedBox(height: 10),
                        Text(
                          block,
                          key: const ValueKey('join_rally_block_reason'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF8E80),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (_previewError case final String error) ...[
                        const SizedBox(height: 8),
                        Text(
                          error,
                          key: const ValueKey('join_rally_preview_error'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF8E80),
                            fontSize: 12.5,
                          ),
                        ),
                        Center(
                          child: TextButton.icon(
                            key: const ValueKey('join_rally_preview_retry'),
                            onPressed: _fetchPreview,
                            icon: const Icon(Icons.refresh,
                                size: 16, color: AppTheme.gold),
                            label: Text(
                              s.retry,
                              style: const TextStyle(color: AppTheme.gold),
                            ),
                          ),
                        ),
                      ],
                      if (_errorText != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _errorText!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF8E80),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      GameButton(
                        key: const ValueKey('join_rally_submit_btn'),
                        label: s.rallyJoinButton,
                        variant: GameButtonVariant.green,
                        busy: _submitting,
                        onTap: _submitting ||
                                _loadingPreview ||
                                _previewError != null ||
                                _preview == null ||
                                _selectedTotal <= 0 ||
                                _blockReason(city, s) != null
                            ? null
                            : () => _submit(city),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildTroopSliders(City city, AppStrings s, NumberFormat fmt) {
    final troops = city.troops.where((t) => t.count > 0).toList();
    if (troops.isEmpty) {
      return Text(
        s.noTroopsAvailable,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppTheme.sand, fontSize: 13),
      );
    }

    return Column(
      children: [
        for (final stack in troops)
          Builder(
            builder: (_) {
              final key = '${stack.type}:${stack.tier}';
              final current = _selected[key] ?? 0;
              final maxForRow = stack.count;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Kit2Card(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: ItemTile(
                              picture:
                                  GameArt.troopTier(stack.type, stack.tier),
                              name: s.troop(stack.type),
                              rarity: GameArt.gradeRarity(stack.tier),
                              cornerBadge: '${stack.tier}',
                              fallbackIcon: troopIcon(stack.type),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${s.troop(stack.type)} T${stack.tier}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          TroopCountField(
                            key: ValueKey('join_rally_count_$key'),
                            value: current,
                            max: maxForRow,
                            onChanged: (v) {
                              setState(() => _selected[key] = v);
                              _schedulePreview();
                            },
                          ),
                        ],
                      ),
                      Slider(
                        key: ValueKey('join_rally_slider_$key'),
                        value: current.toDouble().clamp(0, maxForRow.toDouble()),
                        min: 0,
                        max: maxForRow.toDouble(),
                        activeColor: Kit2Colors.line,
                        onChanged: (v) {
                          setState(() => _selected[key] = v.round());
                          _schedulePreview();
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
