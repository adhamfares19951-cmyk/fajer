import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../audio/game_audio.dart';
import '../theme/app_theme.dart';

/// Smoothly counts an integer value up or down when it changes, and gives a
/// subtle scale pulse on gains. Respects `GameAudio.instance.reducedMotion`.
class AnimatedCounter extends StatefulWidget {
  const AnimatedCounter({
    super.key,
    required this.value,
    required this.formatter,
    required this.style,
    this.duration = const Duration(milliseconds: 420),
    this.pulseOnIncrease = true,
  });

  final int value;
  final String Function(int value) formatter;
  final TextStyle style;
  final Duration duration;
  final bool pulseOnIncrease;

  @override
  State<AnimatedCounter> createState() => _AnimatedCounterState();
}

class _AnimatedCounterState extends State<AnimatedCounter>
    with SingleTickerProviderStateMixin {
  late int _from = widget.value;
  late int _to = widget.value;
  bool _pulsing = false;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didUpdateWidget(covariant AnimatedCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (GameAudio.instance.reducedMotion) {
        _from = widget.value;
        _to = widget.value;
        _pulsing = false;
        _controller.value = 1.0;
        return;
      }
      _from = _currentValue;
      _to = widget.value;
      _pulsing = widget.pulseOnIncrease && widget.value > oldWidget.value;
      _controller
        ..duration = widget.duration
        ..forward(from: 0.0);
    }
  }

  int get _currentValue {
    final t = Curves.easeOutCubic.transform(_controller.value);
    return (_from + (_to - _from) * t).round();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        final shown = _controller.isAnimating ? _currentValue : _to;
        final text = Text(
          widget.formatter(shown),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: widget.style,
        );
        if (!_pulsing || !_controller.isAnimating) return text;
        final bump = 1.0 + math.sin(_controller.value * math.pi) * 0.14;
        return Transform.scale(scale: bump, child: text);
      },
    );
  }
}

/// Smooth fade + gentle scale route transition between screens.
/// Falls back to instant transition when `reducedMotion` is enabled.
PageRoute<T> gamePageRoute<T>({required WidgetBuilder builder}) {
  if (GameAudio.instance.reducedMotion) {
    return PageRouteBuilder<T>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, _, __) => builder(context),
    );
  }

  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, _, __) => builder(context),
    transitionsBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Wraps a dialog widget in a soft scale-in / fade-in entrance with zero
/// dangling timers in widget tests.
class GameDialogEntrance extends StatelessWidget {
  const GameDialogEntrance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (GameAudio.instance.reducedMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      builder: (_, t, inner) => Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.92 + 0.08 * t, child: inner),
      ),
      child: child,
    );
  }
}

/// Lightweight golden sparks burst displayed behind "مبروك" reward dialogs.
class GoldSparksBurst extends StatefulWidget {
  const GoldSparksBurst({super.key, this.sparkCount = 14});

  final int sparkCount;

  @override
  State<GoldSparksBurst> createState() => _GoldSparksBurstState();
}

class _GoldSparksBurstState extends State<GoldSparksBurst>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (!GameAudio.instance.reducedMotion) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 950),
      )..forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (GameAudio.instance.reducedMotion || controller == null) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: controller,
        builder: (_, __) => CustomPaint(
          painter: _GoldSparksPainter(
            progress: controller.value,
            count: widget.sparkCount,
          ),
        ),
      ),
    );
  }
}

class _GoldSparksPainter extends CustomPainter {
  const _GoldSparksPainter({required this.progress, required this.count});

  final double progress;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height * 0.35);
    final maxR = math.min(size.width, size.height) * 0.45;
    final eased = Curves.easeOutCubic.transform(progress);
    final alpha = ((1.0 - progress) * 235).round().clamp(0, 255);

    for (var i = 0; i < count; i++) {
      final angle = (i / count) * math.pi * 2 + (i.isEven ? 0.15 : -0.1);
      final dist = maxR * (0.45 + 0.55 * ((i * 37) % 10) / 10.0) * eased;
      final pos = center + Offset(math.cos(angle) * dist, math.sin(angle) * dist);
      final r = (2.2 + (i % 3) * 1.1) * (1.0 - progress * 0.5);
      final paint = Paint()
        ..color = (i.isEven ? AppTheme.gold : const Color(0xFFFFF3C4))
            .withAlpha(alpha);
      canvas.drawCircle(pos, r, paint);
    }
  }

  @override
  bool shouldRepaint(_GoldSparksPainter old) => old.progress != progress;
}

/// Spawns lightweight flying resource/gold icons from [origin] (default: center)
/// up to the top resource bar when the player claims rewards.
void showRewardFlyBurst(
  BuildContext context, {
  required List<IconData> icons,
  Offset? origin,
}) {
  if (GameAudio.instance.reducedMotion || icons.isEmpty) return;
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;

  final size = MediaQuery.sizeOf(context);
  final start = origin ?? Offset(size.width / 2, size.height * 0.52);
  final target = Offset(size.width * 0.5, MediaQuery.paddingOf(context).top + 48);

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _RewardFlyLayer(
      icons: icons.take(6).toList(),
      start: start,
      target: target,
      onDone: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
}

class _RewardFlyLayer extends StatefulWidget {
  const _RewardFlyLayer({
    required this.icons,
    required this.start,
    required this.target,
    required this.onDone,
  });

  final List<IconData> icons;
  final Offset start;
  final Offset target;
  final VoidCallback onDone;

  @override
  State<_RewardFlyLayer> createState() => _RewardFlyLayerState();
}

class _RewardFlyLayerState extends State<_RewardFlyLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          final t = _controller.value;
          return Stack(
            children: [
              for (var i = 0; i < widget.icons.length; i++) _buildChip(i, t),
            ],
          );
        },
      ),
    );
  }

  Widget _buildChip(int index, double rawT) {
    final delay = index * 0.07;
    final localT = ((rawT - delay) / (1.0 - delay)).clamp(0.0, 1.0);
    if (localT <= 0.0 || localT >= 1.0) return const SizedBox.shrink();

    final eased = Curves.easeInOutCubic.transform(localT);
    final spreadX = (index - (widget.icons.length - 1) / 2) * 26.0;
    final start = widget.start + Offset(spreadX, 0);
    final pos = Offset.lerp(start, widget.target, eased)! +
        Offset(0, -math.sin(eased * math.pi) * 34.0);
    final opacity = localT < 0.8 ? 1.0 : (1.0 - localT) / 0.2;

    return Positioned(
      left: pos.dx - 14,
      top: pos.dy - 14,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xDD182C3F),
            border: Border.all(color: AppTheme.gold, width: 1.4),
          ),
          child: Icon(widget.icons[index], size: 16, color: AppTheme.gold),
        ),
      ),
    );
  }
}
