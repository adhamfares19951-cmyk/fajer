import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Rebuilds [builder] with a value that swings between 0 and 1 while it is on screen.
class _GuidePulse extends StatefulWidget {
  const _GuidePulse({required this.builder, this.child});

  final Widget Function(double t, Widget? child) builder;
  final Widget? child;

  @override
  State<_GuidePulse> createState() => _GuidePulseState();
}

class _GuidePulseState extends State<_GuidePulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (_, child) => widget.builder(
          Curves.easeInOut.transform(_controller.value),
          child,
        ),
        child: widget.child,
      );
}

/// Glow and arrow on the button the new-player guide is waiting for.
class GuideSpotlight extends StatelessWidget {
  const GuideSpotlight({
    super.key,
    required this.active,
    required this.child,
    this.arrowOnTop = true,
    this.circular = true,
  });

  final bool active;
  final Widget child;
  final bool arrowOnTop;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    if (!active) return child;

    return _GuidePulse(
      builder: (t, child) {
        final bob = (t - 0.5) * 6.0;
        return Stack(
          key: const Key('guide_spotlight_active'),
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          // Keeps full-width buttons full width.
          fit: StackFit.passthrough,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: circular ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: circular ? null : BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.gold.withValues(alpha: 0.35 + 0.45 * t),
                    blurRadius: 12 + 8 * t,
                    spreadRadius: 2 + 2.5 * t,
                  ),
                ],
              ),
              child: child,
            ),
            Positioned(
              top: arrowOnTop ? -26 + bob : null,
              bottom: arrowOnTop ? null : -26 - bob,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: GuideArrow(angle: arrowOnTop ? 0 : math.pi),
                ),
              ),
            ),
          ],
        );
      },
      child: child,
    );
  }
}

/// The round arrow itself; points down at angle 0 and turns clockwise.
class GuideArrow extends StatelessWidget {
  const GuideArrow({super.key, this.angle = 0, this.size = 16});

  final double angle;
  final double size;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: Container(
          padding: EdgeInsets.all(size / 8),
          decoration: BoxDecoration(
            color: const Color(0xEE182C3F),
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.gold, width: 1.5),
            boxShadow: const [
              BoxShadow(color: Color(0xAA000000), blurRadius: 6),
            ],
          ),
          child: Icon(
            Icons.arrow_downward_rounded,
            size: size,
            color: const Color(0xFFF3CF7A),
          ),
        ),
      );
}

/// A big arrow that keeps nudging towards what it points at.
class BouncingGuideArrow extends StatelessWidget {
  const BouncingGuideArrow({super.key, this.angle = 0, this.size = 30});

  final double angle;
  final double size;

  @override
  Widget build(BuildContext context) => _GuidePulse(
        builder: (t, child) => Transform.translate(
          offset: Offset(-math.sin(angle), math.cos(angle)) * (t * 9 - 4.5),
          child: child,
        ),
        child: GuideArrow(angle: angle, size: size),
      );
}

/// Pulsing golden oval on the ground under a place of the city or the map.
class GuideGroundGlow extends StatelessWidget {
  const GuideGroundGlow({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: _GuidePulse(
          builder: (t, _) => DecoratedBox(
            decoration: ShapeDecoration(
              shape: OvalBorder(
                side: BorderSide(
                  color:
                      const Color(0xFFFFE08A).withValues(alpha: 0.5 + 0.5 * t),
                  width: 2.5,
                ),
              ),
              color: AppTheme.gold.withValues(alpha: 0.10 + 0.18 * t),
              shadows: [
                BoxShadow(
                  color: AppTheme.gold.withValues(alpha: 0.20 + 0.25 * t),
                  blurRadius: 14 + 8 * t,
                ),
              ],
            ),
            child: const SizedBox.expand(),
          ),
        ),
      );
}
