import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/art/game_art.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../city/view/army_sheet.dart';
import '../../city/view/troop_count_field.dart';
import '../../city/bloc/city_cubit.dart';
import '../../city/data/city.dart';
import '../bloc/reinforcement_cubit.dart';
import '../data/reinforcement_repository.dart';

/// Opens a bottom sheet to send troop-only (no hero, no siege) reinforcements to an ally city.
Future<bool> showSendReinforcementSheet(
  BuildContext context, {
  required int targetCityId,
  required String targetCityName,
  ReinforcementRepository? repository,
}) async {
  final cityCubit = context.read<CityCubit>();
  final repo = repository ?? context.read<ReinforcementRepository>();

  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: cityCubit),
        BlocProvider(
          create: (_) => SendReinforcementCubit(repo)..loadTarget(targetCityId),
        ),
      ],
      child: SendReinforcementSheet(
        targetCityId: targetCityId,
        targetCityName: targetCityName,
      ),
    ),
  );
  return sent == true;
}

class SendReinforcementSheet extends StatefulWidget {
  const SendReinforcementSheet({
    super.key,
    required this.targetCityId,
    required this.targetCityName,
  });

  final int targetCityId;
  final String targetCityName;

  @override
  State<SendReinforcementSheet> createState() => _SendReinforcementSheetState();
}

class _SendReinforcementSheetState extends State<SendReinforcementSheet> {
  final Map<String, int> _selected = {};

  /// Why the server refused the last send; cleared once the army changes.
  /// Shown inside the sheet, which would cover a snack bar.
  String? _sendError;

  void _select(String key, int count) => setState(() {
        _selected[key] = count;
        _sendError = null;
      });

  int get _selectedTotal =>
      _selected.values.fold(0, (sum, value) => sum + value);

  List<TroopStack> _eligibleTroops(City city) => city.troops
      .where((t) => t.count > 0 && t.type != 'siege')
      .toList();

  Future<void> _submit(BuildContext context) async {
    final s = AppStrings.of(context);
    final payload = <Map<String, dynamic>>[];
    for (final entry in _selected.entries) {
      if (entry.value <= 0) continue;
      final parts = entry.key.split(':');
      payload.add({
        'type': parts[0],
        'tier': int.parse(parts[1]),
        'count': entry.value,
      });
    }
    if (payload.isEmpty) return;

    final ok = await context.read<SendReinforcementCubit>().send(
          targetCityId: widget.targetCityId,
          troops: payload,
        );
    if (!context.mounted) return;
    if (ok) {
      await context.read<CityCubit>().load();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.reinforceSent)));
      Navigator.of(context).pop(true);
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
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: BlocConsumer<SendReinforcementCubit, SendReinforcementState>(
            listenWhen: (a, b) =>
                b.actionError != null && b.actionError != a.actionError,
            listener: (context, state) {
              final err = state.actionError;
              if (err != null) {
                setState(() =>
                    _sendError = s.error(err.code, network: err.isNetwork));
                context.read<SendReinforcementCubit>().clearActionError();
              }
            },
            builder: (context, state) {
              final target = state.target;
              final troops =
                  city == null ? const <TroopStack>[] : _eligibleTroops(city);

              return SingleChildScrollView(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 18, 18),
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
                      '${s.reinforceTitle} · ${widget.targetCityName}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppTheme.gold,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.reinforceTroopsOnlyNote,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppTheme.sand,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (state.loading && target == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child:
                              CircularProgressIndicator(color: AppTheme.gold),
                        ),
                      )
                    else if (state.error != null && target == null)
                      Kit2Card(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              s.error(
                                state.error!.code,
                                network: state.error!.isNetwork,
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.ivory,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            GameButton(
                              key: const ValueKey('send_reinforce_retry_btn'),
                              label: s.retry,
                              icon: Icons.refresh,
                              onTap: () => context
                                  .read<SendReinforcementCubit>()
                                  .loadTarget(widget.targetCityId),
                            ),
                          ],
                        ),
                      )
                    else if (target != null) ...[
                      Kit2Card(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${s.building('embassy')} (${s.level} ${target.embassyLevel})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppTheme.ivory,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  AppStrings.ltr(
                                    '${fmt.format(target.used)} / ${fmt.format(target.capacity)}',
                                  ),
                                  style: TextStyle(
                                    color: target.remaining > 0
                                        ? Kit2Colors.title
                                        : Kit2Colors.theirs,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Kit2Bar(
                              parts: [
                                (
                                  target.capacity > 0
                                      ? (target.used / target.capacity)
                                          .clamp(0.0, 1.0)
                                      : 0.0,
                                  Kit2Colors.line,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (target.embassyLevel == 0)
                        Text(
                          s.error('no_embassy'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF9A90),
                            fontSize: 13,
                          ),
                        )
                      else if (target.remaining <= 0)
                        Text(
                          s.error('reinforce_capacity_exceeded'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFFF9A90),
                            fontSize: 13,
                          ),
                        )
                      else if (troops.isEmpty)
                        Text(
                          s.noTroopsYet,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.sand,
                            fontSize: 13,
                          ),
                        )
                      else ...[
                        for (final stack in troops)
                          Builder(
                            builder: (_) {
                              final key = '${stack.type}:${stack.tier}';
                              final cur = _selected[key] ?? 0;
                              final otherSelected = _selectedTotal - cur;
                              final maxForStack = math.max(
                                0,
                                math.min(
                                  stack.count,
                                  target.remaining - otherSelected,
                                ),
                              );
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Kit2Card(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          SizedBox(
                                            width: 44,
                                            height: 44,
                                            child: ItemTile(
                                              picture: GameArt.troopTier(
                                                  stack.type, stack.tier),
                                              name: s.troop(stack.type),
                                              rarity: GameArt.gradeRarity(
                                                  stack.tier),
                                              cornerBadge: '${stack.tier}',
                                              fallbackIcon:
                                                  troopIcon(stack.type),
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
                                            key: ValueKey(
                                                'reinforce_count_$key'),
                                            value: cur,
                                            max: maxForStack,
                                            total: stack.count,
                                            onChanged: (v) => _select(key, v),
                                          ),
                                        ],
                                      ),
                                      Slider(
                                        value: cur
                                            .clamp(0, math.max(1, maxForStack))
                                            .toDouble(),
                                        min: 0,
                                        max: math
                                            .max(1, maxForStack)
                                            .toDouble(),
                                        activeColor: Kit2Colors.line,
                                        inactiveColor: const Color(0xFF24384D),
                                        onChanged: maxForStack == 0
                                            ? null
                                            : (v) => _select(key, v.round()),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        const SizedBox(height: 8),
                        if (_sendError != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              _sendError!,
                              key: const ValueKey('reinforce_send_error'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFFF9A90),
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        GameButton(
                          key: const ValueKey('send_reinforce_submit_btn'),
                          label:
                              '${s.reinforceSend} (${fmt.format(_selectedTotal)})',
                          icon: Icons.shield,
                          variant: GameButtonVariant.green,
                          height: 46,
                          busy: state.sending,
                          onTap: state.sending || _selectedTotal <= 0
                              ? null
                              : () => _submit(context),
                        ),
                      ],
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
