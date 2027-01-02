import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../data/city.dart';

/// "Your city is exposed" line (night 3, stage 4).
///
/// Everything here comes from GET /city: no shield, no soldier at home, and resources above the
/// Warehouse's protected amount. It can be put away for the day.
class ExposedBanner extends StatefulWidget {
  const ExposedBanner({
    super.key,
    required this.city,
    required this.now,
    this.onShield,
    this.onRecall,
  });

  final City city;
  final DateTime now;
  final VoidCallback? onShield;
  final VoidCallback? onRecall;

  /// True when the city really is exposed right now.
  static bool isExposed(City city, DateTime now) {
    // A player still in the opening guide is not nagged: the guide arrow owns the top of the screen.
    final tutorial = city.tutorial;
    if (tutorial != null && (tutorial['active'] as bool? ?? false)) return false;

    final shielded = city.shieldUntil != null && city.shieldUntil!.isAfter(now);
    if (shielded) return false;

    final soldiersHome = city.troops.fold<int>(0, (sum, t) => sum + t.count);
    if (soldiersHome > 0) return false;

    final protected = city.warehouse?.protectedPerResource ?? 0;
    return city.resources.any((r) => r.amount > protected);
  }

  /// Forgets the "put away for the day" choice. Tests only.
  @visibleForTesting
  static void resetDismissed() => _ExposedBannerState._dismissedOn = null;

  @override
  State<ExposedBanner> createState() => _ExposedBannerState();
}

class _ExposedBannerState extends State<ExposedBanner> {
  /// Put away for the rest of the day, in memory only.
  static DateTime? _dismissedOn;

  bool get _dismissed {
    final at = _dismissedOn;
    if (at == null) return false;
    return at.year == widget.now.year &&
        at.month == widget.now.month &&
        at.day == widget.now.day;
  }

  @override
  Widget build(BuildContext context) {
    if (!ExposedBanner.isExposed(widget.city, widget.now) || _dismissed) {
      return const SizedBox.shrink();
    }

    final s = AppStrings.of(context);
    return Container(
      key: const ValueKey('city_exposed_banner'),
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: const Color(0x33E05246),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x99E05246)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded,
              size: 16, color: Color(0xFFE05246)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              s.exposedLine,
              style: const TextStyle(color: AppTheme.ivory, fontSize: 11),
            ),
          ),
          TextButton(
            key: const ValueKey('city_exposed_shield'),
            onPressed: widget.onShield,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 26),
            ),
            child: Text(s.exposedShield, style: const TextStyle(fontSize: 11)),
          ),
          TextButton(
            key: const ValueKey('city_exposed_recall'),
            onPressed: widget.onRecall,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 26),
            ),
            child: Text(s.exposedRecall, style: const TextStyle(fontSize: 11)),
          ),
          IconButton(
            key: const ValueKey('city_exposed_dismiss'),
            icon: const Icon(Icons.close, size: 14, color: AppTheme.sand),
            onPressed: () => setState(() => _dismissedOn = widget.now),
          ),
        ],
      ),
    );
  }
}
