import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../bloc/city_cubit.dart';
import '../data/affordability.dart';
import '../data/city_destination.dart';

/// Small "Go" button that closes what is open and leads to where a requirement is met.
class GoButton extends StatelessWidget {
  const GoButton({super.key, required this.to});

  final CityDestination to;

  @override
  Widget build(BuildContext context) => _SmallGoButton(
        onPressed: () => context.read<CityCubit>().goTo(to),
      );
}

class _SmallGoButton extends StatelessWidget {
  const _SmallGoButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF1A140B),
          backgroundColor: const Color(0xFFF3CF7A),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          minimumSize: const Size(48, 34),
          textStyle: const TextStyle(
            fontFamily: AppTheme.fontFamily,
            fontWeight: FontWeight.w900,
            fontSize: 13,
          ),
        ),
        child: Text(AppStrings.of(context).goButton),
      );
}

/// Something the player still needs, with a way to go and get it.
class RequirementLine extends StatelessWidget {
  const RequirementLine({
    super.key,
    required this.text,
    this.to,
    this.onGo,
    this.icon = Icons.lock_outline,
  });

  final String text;
  final CityDestination? to;

  /// Used instead of [to] when the way there stays inside the same screen.
  final VoidCallback? onGo;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: const Color(0xFFE0A85A)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Color(0xFFE0A85A),
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ),
            if (onGo != null) ...[
              const SizedBox(width: 8),
              _SmallGoButton(onPressed: onGo!),
            ] else if (to != null) ...[
              const SizedBox(width: 8),
              GoButton(to: to!),
            ],
          ],
        ),
      );
}

/// Under a price the city cannot pay yet: "ready in…" when the income covers it, else what blocks it.
class MissingResources extends StatelessWidget {
  const MissingResources({super.key, required this.cost, required this.state});

  final Map<String, int> cost;
  final CityState state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final shortages = state.shortages(cost);
    if (shortages.isEmpty) return const SizedBox.shrink();

    final blocked =
        shortages.where((m) => m.kind != ShortageKind.waiting).toList();
    if (blocked.isEmpty) {
      final slowest = shortages.reduce((a, b) => a.wait >= b.wait ? a : b);
      return RequirementLine(
        icon: Icons.hourglass_bottom,
        text: s.readyAfter(slowest.wait),
        to: CityDestination.building(slowest.building),
      );
    }

    return Column(
      children: [
        if (blocked.any((m) => m.kind == ShortageKind.storageTooSmall))
          RequirementLine(
            icon: Icons.warehouse_outlined,
            text: s.storageTooSmall,
            to: const CityDestination.building('warehouse'),
          ),
        for (final m in blocked)
          if (m.kind == ShortageKind.noIncome)
            RequirementLine(
              icon: Icons.trending_flat,
              text: s.noIncome(m.resource),
              to: CityDestination.building(m.building),
            ),
      ],
    );
  }
}
