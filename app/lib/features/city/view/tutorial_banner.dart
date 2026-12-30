import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../../../core/audio/game_audio.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/game_ui_kit.dart';
import '../../../core/widgets/currency_icon.dart';
import 'guide_spotlight.dart';

/// Floating, skippable new-player tutorial banner shown over the city HUD (Batch 11 / UI-6).
///
/// Collapsed by default to one line (≤ 56dp) with the Advisor's miniature portrait so it
/// never hides the city or covers the target button; tapping expands the Advisor's full pose
/// (`welcome` at start, `point` during step, `celebrate` on ready reward), reward chips, and
/// Go/Claim/Skip controls.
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

  /// Picks the advisor pose for the current guide step:
  /// - `celebrate` when the current step's reward is ready to claim,
  /// - `welcome` at the beginning of the guide (no claimed steps yet),
  /// - `point` during active guide steps.
  static String advisorPoseFor({
    required int claimedCount,
    required bool ready,
  }) {
    if (ready) return 'celebrate';
    if (claimedCount == 0) return 'welcome';
    return 'point';
  }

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

  Future<void> _confirmSkip(BuildContext context, AppStrings s) async {
    final ok = await confirmAction(
      context,
      title: s.tutSkipConfirmTitle,
      message: s.tutSkipConfirmBody,
      confirmLabel: s.tutSkip,
    );
    if (ok && mounted) {
      widget.onSkip();
    }
  }

  List<Widget> _rewardChips(AppStrings s, Map<String, dynamic> reward) {
    final chips = <Widget>[];
    for (final res in const ['wheat', 'wood', 'stone', 'dinar', 'iron']) {
      final qty = (reward[res] as num?)?.toInt() ?? 0;
      if (qty > 0) {
        chips.add(_RewardMiniChip(
          icon: ResourceIcon(res, size: 13),
          text: '+${s.exactAmount(qty)}',
        ));
      }
    }
    final gold = (reward['gold'] as num?)?.toInt() ?? 0;
    if (gold > 0) {
      chips.add(_RewardMiniChip(
        icon: const CurrencyIcon.gold(size: 13),
        text: '+${s.exactAmount(gold)}',
      ));
    }
    final seals = (reward['summon_seals'] as num?)?.toInt() ?? 0;
    if (seals > 0) {
      chips.add(_RewardMiniChip(
        icon: const Icon(Icons.auto_awesome, size: 13, color: AppTheme.gold),
        text: '+${s.exactAmount(seals)}',
      ));
    }
    return chips;
  }

  @override
  Widget build(BuildContext context) {
    final tutorial = widget.tutorial;
    final active = (tutorial['active'] as bool?) ?? false;
    final current = tutorial['current_step'] as Map<String, dynamic>?;
    if (!active || current == null) return const SizedBox.shrink();

    final s = AppStrings.of(context);
    final key = (current['key'] as String?) ?? '';
    final ready = (current['ready'] as bool?) ?? false;
    final targetHint = (current['target_hint'] as String?) ?? 'palace';
    final reward = (current['reward'] as Map<String, dynamic>?) ?? const {};
    final claimedCount = (tutorial['claimed_count'] as num?)?.toInt() ?? 0;
    final totalSteps = (tutorial['total_steps'] as num?)?.toInt() ?? 10;
    final skippable = (tutorial['skippable'] as bool?) ?? true;
    final accent = ready ? const Color(0xFF63BD69) : AppTheme.gold;
    final pose = TutorialBanner.advisorPoseFor(
      claimedCount: claimedCount,
      ready: ready,
    );
    final reduced = GameAudio.instance.reducedMotion;

    final claimButton = GuideSpotlight(
      active: ready,
      circular: false,
      arrowOnTop: false,
      child: GameButton(
        label: s.tutClaim,
        variant: GameButtonVariant.green,
        height: 30,
        onTap: widget.busy ? null : () => widget.onClaim(key),
      ),
    );

    // One compact line: advisor avatar · progress chip · title · (claim | chevron).
    final headerLine = SizedBox(
      height: TutorialBanner.collapsedHeight - 12,
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF0A1420),
              border: Border.all(color: accent, width: 1.2),
            ),
            child: ClipOval(
              child: Image.asset(
                GameArt.advisor(pose),
                key: ValueKey('tutorial_advisor_$pose'),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                cacheWidth: 96,
                errorBuilder: (_, __, ___) => Icon(
                  ready ? Icons.check_circle : Icons.explore,
                  color: accent,
                  size: 18,
                ),
              ),
            ),
          ),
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

    final rewardChips = _rewardChips(s, reward);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      child: AnimatedSize(
        duration:
            reduced ? Duration.zero : const Duration(milliseconds: 180),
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 40,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A1420),
                          border: Border.all(
                              color: accent.withValues(alpha: 0.7), width: 1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Image.asset(
                          GameArt.advisor(pose),
                          key: ValueKey('tutorial_advisor_expanded_$pose'),
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          cacheWidth: 120,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.person,
                            color: accent,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.ivory,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (rewardChips.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: rewardChips,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (ready)
                      claimButton
                    else
                      GameButton(
                        label: s.tutGo,
                        height: 30,
                        onTap: () => widget.onNavigateHint(targetHint),
                      ),
                    const Spacer(),
                    if (skippable)
                      TextButton(
                        onPressed: widget.busy
                            ? null
                            : () => _confirmSkip(context, s),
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

class _RewardMiniChip extends StatelessWidget {
  const _RewardMiniChip({required this.icon, required this.text});

  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0x990A131D),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x55D9A441)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 3),
          Text(
            text,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              color: Color(0xFFF3CF7A),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
