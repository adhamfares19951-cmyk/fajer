import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/clock/server_clock.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/ui/game_kit2.dart';
import '../../city/bloc/city_cubit.dart';
import '../data/rally_models.dart';
import '../data/rally_repository.dart';
import 'war_screen.dart';

/// Red alert bar shown on the City and World Map whenever an enemy attack
/// (solo march or enemy rally) is heading toward the player's own city.
///
/// Uses existing `/api/v1/war/overview` data when the player is in an alliance
/// and opens the War Hall Defense tab directly when tapped.
class IncomingAttackBanner extends StatefulWidget {
  const IncomingAttackBanner({
    super.key,
    required this.cityId,
    required this.inAlliance,
    this.enablePolling = true,
    this.onTap,
  });

  final int cityId;
  final bool inAlliance;
  final bool enablePolling;
  final VoidCallback? onTap;

  @override
  State<IncomingAttackBanner> createState() => _IncomingAttackBannerState();
}

class _IncomingAttackBannerState extends State<IncomingAttackBanner> {
  static const _pollInterval = Duration(seconds: 15);

  List<IncomingAttackInfo> _attacks = const [];
  Timer? _pollTimer;
  Timer? _tickTimer;
  bool _fetching = false;

  @override
  void initState() {
    super.initState();
    _syncTimers();
    if (widget.inAlliance) {
      unawaited(_refresh());
    }
  }

  @override
  void didUpdateWidget(covariant IncomingAttackBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.inAlliance != widget.inAlliance ||
        oldWidget.cityId != widget.cityId) {
      if (!widget.inAlliance) {
        _attacks = const [];
      } else {
        unawaited(_refresh());
      }
      _syncTimers();
    }
  }

  void _syncTimers() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (widget.inAlliance && widget.enablePolling) {
      _pollTimer = Timer.periodic(_pollInterval, (_) => unawaited(_refresh()));
    }
    _syncTickTimer();
  }

  void _syncTickTimer() {
    final active = _activeForMe(_now());
    if (active.isEmpty) {
      _tickTimer?.cancel();
      _tickTimer = null;
    } else if (_tickTimer == null) {
      _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final remaining = _activeForMe(_now());
        if (remaining.isEmpty) {
          _tickTimer?.cancel();
          _tickTimer = null;
          if (widget.inAlliance) unawaited(_refresh());
        }
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }

  DateTime _now() {
    try {
      return context.read<ServerClock>().now();
    } catch (_) {
      try {
        return context.read<CityCubit>().state.now ?? DateTime.now().toUtc();
      } catch (_) {
        return DateTime.now().toUtc();
      }
    }
  }

  RallyRepository? _repoOrNull() {
    try {
      return context.read<RallyRepository>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _refresh() async {
    if (_fetching || !widget.inAlliance || !mounted) return;
    final repo = _repoOrNull();
    if (repo == null) return;
    _fetching = true;
    try {
      final overview = await repo.getWarOverview();
      if (!mounted) return;
      final mine = overview.incomingAttacks
          .where((a) =>
              a.targetCityId == widget.cityId && a.countdownTarget != null)
          .toList()
        ..sort((a, b) => a.countdownTarget!.compareTo(b.countdownTarget!));
      setState(() {
        _attacks = mine;
      });
      _syncTickTimer();
    } catch (_) {
      // Keep last known state silently when offline or unavailable.
    } finally {
      _fetching = false;
    }
  }

  List<IncomingAttackInfo> _activeForMe(DateTime now) => _attacks
      .where((a) =>
          a.targetCityId == widget.cityId &&
          a.countdownTarget != null &&
          a.countdownTarget!.isAfter(now))
      .toList();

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

  @override
  Widget build(BuildContext context) {
    if (!widget.inAlliance) return const SizedBox.shrink();
    final now = _now();
    final active = _activeForMe(now);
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
          onTap: widget.onTap ?? () => showWarScreen(context, initialTab: 1),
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
