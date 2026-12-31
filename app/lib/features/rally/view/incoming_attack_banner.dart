import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/game_kit2.dart';
import '../../city/bloc/city_cubit.dart';
import '../../city/data/city.dart';
import '../data/rally_models.dart';
import 'war_screen.dart';

List<IncomingAttackInfo> activeIncomingAttacksFor(City city, DateTime now) {
  final active = city.incomingAttacks
      .where((a) =>
          a.targetCityId == city.id &&
          a.countdownTarget != null &&
          a.countdownTarget!.isAfter(now))
      .toList()
    ..sort((a, b) => a.countdownTarget!.compareTo(b.countdownTarget!));
  return active;
}

/// Red alert bar shown on the City and World Map whenever an enemy attack
/// (solo march or enemy rally) is heading toward the player's own city.
///
/// Reads directly from [City.incomingAttacks] (populated by `GET /api/v1/city`),
/// working for both allied and non-allied players without polling `war/overview`.
class IncomingAttackBanner extends StatelessWidget {
  const IncomingAttackBanner({
    super.key,
    required this.city,
    required this.now,
    this.onTap,
  });

  final City city;
  final DateTime now;
  final VoidCallback? onTap;

  String _formatCountdown(Duration d) {
    final ms = d.inMilliseconds;
    final total = ms <= 0 ? 0 : (ms + 999) ~/ 1000;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _handleTap(BuildContext context) {
    if (onTap != null) {
      onTap!();
      return;
    }
    if (city.alliance != null) {
      showWarScreen(context, initialTab: 1);
    } else {
      showIncomingAttacksSheet(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = activeIncomingAttacksFor(city, now);
    if (active.isEmpty) return const SizedBox.shrink();

    final soonest = active.first;
    final remaining =
        _formatCountdown(soonest.countdownTarget!.difference(now));
    final s = AppStrings.of(context);
    final label = s.incomingAttackBanner(active.length, remaining);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('incoming_attack_banner'),
          onTap: () => _handleTap(context),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xF0A61C1C), Color(0xF07A1212)],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFF9B93), width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Kit2Colors.title,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right,
                  color: Kit2Colors.title,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Simple bottom sheet showing incoming attack details and live countdowns for
/// players who are NOT in an alliance (instead of opening the "join an alliance" screen).
Future<void> showIncomingAttacksSheet(BuildContext context) {
  final cubit = context.read<CityCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: const _IncomingAttacksSheet(),
    ),
  );
}

class _IncomingAttacksSheet extends StatelessWidget {
  const _IncomingAttacksSheet();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final state = context.watch<CityCubit>().state;
    final city = state.city;
    final now = state.now ?? DateTime.now().toUtc();
    final incoming =
        city == null ? const <IncomingAttackInfo>[] : activeIncomingAttacksFor(city, now);

    return SafeArea(
      top: false,
      child: Container(
        key: const ValueKey('incoming_attacks_sheet'),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Kit2Colors.top, Kit2Colors.bottom],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          border: Border(
            top: BorderSide(color: Color(0xFFFF9B93), width: 1.5),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Kit2Colors.theirs,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.incomingAttacksSheetTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Kit2Colors.title,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('incoming_attacks_sheet_close'),
                    tooltip: s.get('close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: AppTheme.ivory),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0x33D9A441)),
            Flexible(
              child: incoming.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: Kit2Empty(s.incomingAttacksSheetEmpty),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                      itemCount: incoming.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _IncomingAttackRow(
                        attack: incoming[i],
                        now: now,
                        s: s,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IncomingAttackRow extends StatelessWidget {
  const _IncomingAttackRow({
    required this.attack,
    required this.now,
    required this.s,
  });

  final IncomingAttackInfo attack;
  final DateTime now;
  final AppStrings s;

  @override
  Widget build(BuildContext context) {
    final targetTime = attack.countdownTarget;
    final left = targetTime == null
        ? Duration.zero
        : targetTime.difference(now).isNegative
            ? Duration.zero
            : targetTime.difference(now);
    final attackerLabel = attack.attackerAllianceTag != null &&
            attack.attackerAllianceTag!.isNotEmpty
        ? '[${attack.attackerAllianceTag}] ${attack.attackerName}'
        : attack.attackerName;
    final kindLabel = attack.isRally ? s.warIncomingRally : s.warIncomingSolo;

    return Kit2Card(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '$kindLabel: $attackerLabel',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Kit2Colors.theirs,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Kit2Badge(s.formatClock(left), color: Kit2Colors.title),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '${s.warTargetLabel}: ${attack.targetCityName} ${AppStrings.coords(attack.targetX, attack.targetY)}',
                style: const TextStyle(color: AppTheme.ivory, fontSize: 12.5),
              ),
              if (attack.isRally && attack.status != null)
                Text(
                  s.rallyStatusLabel(attack.status!),
                  style: const TextStyle(color: AppTheme.sand, fontSize: 12),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
