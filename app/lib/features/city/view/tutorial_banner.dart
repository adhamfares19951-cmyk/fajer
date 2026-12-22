import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';

/// Floating, skippable new-player tutorial banner shown over the city HUD (Milestone 13).
///
/// Collapsed by default to one line (≤ 56dp) so it never hides the city; tapping it
/// expands the full step text with the Go / Claim / Skip actions.
class TutorialBanner extends StatefulWidget {
  const TutorialBanner({
    super.key,
    required this.tutorial,
    required this.busy,
    required this.onClaim,
    required this.onSkip,
    required this.onNavigateHint,
  });

  static const collapsedHeight = 48.0;

  final Map<String, dynamic> tutorial;
  final bool busy;
  final void Function(String stepKey) onClaim;
  final VoidCallback onSkip;
  final void Function(String targetHint) onNavigateHint;

  @override
  State<TutorialBanner> createState() => _TutorialBannerState();
}

class _TutorialBannerState extends State<TutorialBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tutorial = widget.tutorial;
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
    final accent = ready ? const Color(0xFF63BD69) : AppTheme.gold;

    final claimButton = ElevatedButton(
      onPressed: widget.busy ? null : () => widget.onClaim(key),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF2E8B6E),
        foregroundColor: Colors.white,
        padding:
            const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 4),
        minimumSize: const Size(0, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(s.tutClaim,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
    );

    // One compact line: icon · progress chip · title · (claim | chevron).
    final headerLine = SizedBox(
      height: TutorialBanner.collapsedHeight - 12,
      child: Row(
        children: [
          Icon(ready ? Icons.check_circle : Icons.explore,
              color: accent, size: 20),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: const Color(0x33D9A441),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$claimedCount/$totalSteps',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: Color(0xFFF3CF7A),
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.tutorialStepTitle(key),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.ivory,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (ready && !_expanded) claimButton,
          Icon(_expanded ? Icons.expand_less : Icons.expand_more,
              color: AppTheme.sand, size: 20),
        ],
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 180),
        alignment: Alignment.topCenter,
        child: Container(
          margin: const EdgeInsetsDirectional.symmetric(horizontal: 10),
          padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 8, 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xEE182C3F), Color(0xEE0F1D2B)],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent, width: 1.4),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x88000000),
                  blurRadius: 8,
                  offset: Offset(0, 3)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              headerLine,
              if (_expanded) ...[
                const SizedBox(height: 4),
                Text(
                  s.tutHeader,
                  style: const TextStyle(
                    color: Color(0xFFF3CF7A),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.tutorialStepTitle(key),
                  style: const TextStyle(
                    color: AppTheme.ivory,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (ready)
                      claimButton
                    else if (targetHint != 'city')
                      OutlinedButton(
                        onPressed: () => widget.onNavigateHint(targetHint),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.gold,
                          side: const BorderSide(color: AppTheme.gold),
                          padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 12, vertical: 4),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(s.tutGo,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    const Spacer(),
                    if (skippable)
                      TextButton(
                        onPressed: widget.busy ? null : widget.onSkip,
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.sand,
                          padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 8),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(s.tutSkip,
                            style: const TextStyle(fontSize: 11)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
