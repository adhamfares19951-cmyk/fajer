import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/audio/game_audio.dart';
import '../../../core/ui/game_kit2.dart';

/// Two carved gates that close over the city and open on the map. The map is already
/// built and asking the server behind them, so nothing waits for them.
class MapCurtainRoute<T> extends PageRouteBuilder<T> {
  MapCurtainRoute({required WidgetBuilder builder})
      : super(
          pageBuilder: (context, _, __) => builder(context),
          transitionDuration: _time,
          reverseTransitionDuration: _time,
          transitionsBuilder: (_, animation, __, child) => AnimatedBuilder(
            animation: animation,
            child: child,
            builder: (_, child) {
              final t = animation.value;
              // Shut in the middle, when the screens are swapped.
              final shut = t <= 0 || t >= 1
                  ? 0.0
                  : math.min(1.0, (1 - (2 * t - 1).abs()) * 1.35);
              return Stack(
                fit: StackFit.expand,
                children: [
                  Opacity(opacity: t < .5 ? 0 : 1, child: child),
                  if (shut > 0)
                    IgnorePointer(
                      child: CustomPaint(
                        key: const Key('map_curtain'),
                        painter: _GatePainter(shut),
                      ),
                    ),
                ],
              );
            },
          ),
        );

  static Duration get _time => GameAudio.instance.reducedMotion
      ? Duration.zero
      : const Duration(milliseconds: 620);
}

class _GatePainter extends CustomPainter {
  const _GatePainter(this.shut);

  /// 0 open, 1 shut.
  final double shut;

  static const _cell = 46.0;

  @override
  void paint(Canvas canvas, Size size) {
    final wing = size.width / 2;
    canvas.clipRect(Offset.zero & size);
    for (final left in [true, false]) {
      canvas.save();
      canvas.translate(left ? -wing * (1 - shut) : wing + wing * (1 - shut), 0);
      _paintGate(canvas, Size(wing, size.height), left);
      canvas.restore();
    }
  }

  void _paintGate(Canvas canvas, Size size, bool left) {
    final box = Offset.zero & size;
    canvas.save();
    canvas.clipRect(box);
    canvas.drawRect(
      box,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1C2F52), Color(0xFF0B1424)],
        ).createShader(box),
    );
    // Eight-pointed stars, as in the tiles of the Alhambra.
    final stars = Path();
    for (var y = _cell / 2; y < size.height + _cell; y += _cell) {
      for (var x = _cell / 2; x < size.width + _cell; x += _cell) {
        final at = Offset(x, y);
        for (final turn in [0.0, math.pi / 4]) {
          stars.addPolygon([
            for (var i = 0; i < 4; i++)
              at + Offset.fromDirection(turn + i * math.pi / 2, _cell * .46),
          ], true);
        }
      }
    }
    canvas.drawPath(
      stars,
      Paint()
        ..color = const Color(0x59D9A441)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
    canvas.restore();
    // Gold edge where the gates meet.
    canvas.drawRect(
      Rect.fromLTWH(left ? size.width - 5 : 0, 0, 5, size.height),
      Paint()..color = Kit2Colors.line,
    );
  }

  @override
  bool shouldRepaint(_GatePainter old) => old.shut != shut;
}
