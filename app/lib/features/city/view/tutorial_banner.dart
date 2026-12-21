import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';

/// Floating, skippable new-player tutorial banner shown over the city HUD (Milestone 13).
class TutorialBanner extends StatelessWidget {
  const TutorialBanner({
    super.key,
    required this.tutorial,
    required this.busy,
    required this.onClaim,
    required this.onSkip,
    required this.onNavigateHint,
  });

  final Map<String, dynamic> tutorial;
  final bool busy;
  final void Function(String stepKey) onClaim;
  final VoidCallback onSkip;
  final void Function(String targetHint) onNavigateHint;

  @override
  Widget build(BuildContext context) {
    final active = (tutorial['active'] as bool?) ?? false;
    final current = tutorial['current_step'] as Map<String, dynamic>?;
    if (!active || current == null) return const SizedBox.shrink();

    final s = AppStrings.of(context);
    final key = (current['key'] as String?) ?? '';
    final ready = (current['ready'] as bool?) ?? false;
    final targetHint = (current['target_hint'] as String?) ?? 'city';
    final claimedCount = (tutorial['claimed_count'] as num?)?.toInt() ?? 0;
    final totalSteps = (tutorial['total_steps'] as num?)?.toInt() ?? 6;
    final skippable = (tutorial['skippable'] as bool?) ?? true;

    return Container(
      margin: const EdgeInsetsDirectional.symmetric(horizontal: 10),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 10, 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xEE182C3F), Color(0xEE0F1D2B)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ready ? const Color(0xFF63BD69) : AppTheme.gold,
          width: 1.4,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x88000000), blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        children: [
          Icon(
            ready ? Icons.check_circle : Icons.explore,
            color: ready ? const Color(0xFF63BD69) : AppTheme.gold,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${s.tutHeader} ($claimedCount/$totalSteps)',
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.tutorialStepTitle(key),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (ready)
            ElevatedButton(
              onPressed: busy ? null : () => onClaim(key),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E8B6E),
                foregroundColor: Colors.white,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
              ),
              child: Text(s.tutClaim, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
            )
          else if (targetHint != 'city')
            OutlinedButton(
              onPressed: () => onNavigateHint(targetHint),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.gold,
                side: const BorderSide(color: AppTheme.gold),
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
              ),
              child: Text(s.tutGo, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          if (skippable)
            TextButton(
              onPressed: busy ? null : onSkip,
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.sand,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
                minimumSize: Size.zero,
              ),
              child: Text(s.tutSkip, style: const TextStyle(fontSize: 11)),
            ),
        ],
      ),
    );
  }
}
