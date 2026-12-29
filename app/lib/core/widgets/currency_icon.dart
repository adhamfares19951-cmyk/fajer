import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../art/game_art.dart';
import '../theme/app_theme.dart';
import 'game_asset_image.dart';

/// The two currencies, never to be mixed up:
/// * [CurrencyIcon.gold]: premium gold, a stack of coins.
/// * [CurrencyIcon.dinar]: the dinar resource, a single coin.
///
/// If a picture is missing, a coin is drawn in code instead.
class CurrencyIcon extends StatelessWidget {
  const CurrencyIcon.gold({super.key, this.size = 18}) : _dinar = false;

  const CurrencyIcon.dinar({super.key, this.size = 18}) : _dinar = true;

  final double size;
  final bool _dinar;

  @override
  Widget build(BuildContext context) => GameAssetImage(
        assetPath: _dinar ? GameArt.dinar : GameArt.goldCoin,
        width: size,
        height: size,
        fallback: CustomPaint(
          size: Size.square(size),
          painter: _CoinPainter(dinar: _dinar),
        ),
      );
}

/// A resource by its key: the dinar coin, or the usual icon for the others.
class ResourceIcon extends StatelessWidget {
  const ResourceIcon(
    this.type, {
    super.key,
    this.size = 16,
    this.color = AppTheme.gold,
  });

  final String type;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => switch (type) {
        'dinar' => CurrencyIcon.dinar(size: size + 2),
        'wheat' => Icon(Icons.grass, size: size, color: color),
        'wood' => Icon(Icons.forest, size: size, color: color),
        'stone' => Icon(Icons.landscape, size: size, color: color),
        'iron' => size >= 24
            ? GameAssetImage(
                assetPath: GameArt.iron,
                width: size,
                height: size,
                fallback: Icon(Icons.hardware, size: size, color: color),
              )
            : Icon(Icons.hardware, size: size, color: color),
        _ => Icon(Icons.circle, size: size, color: color),
      };
}

class _CoinPainter extends CustomPainter {
  const _CoinPainter({required this.dinar});

  final bool dinar;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final (light, mid, dark) = dinar
        ? (
            const Color(0xFFF0B98A),
            const Color(0xFFC07A45),
            const Color(0xFF5E3014),
          )
        : (
            const Color(0xFFFFF3A8),
            const Color(0xFFFFC928),
            const Color(0xFF9A6200),
          );

    canvas.drawCircle(c, r, Paint()..color = dark);
    canvas.drawCircle(
      c,
      r * .92,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, mid],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );

    final line = Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .13;

    if (dinar) {
      canvas.drawRect(
          Rect.fromCenter(center: c, width: r * 1.08, height: r * 1.08), line);
      canvas.drawCircle(c, r * .2, Paint()..color = dark);
      return;
    }

    canvas.drawCircle(c, r * .74, line..strokeWidth = r * .1);
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final d = i.isEven ? r * .56 : r * .25;
      final p = c + Offset(math.cos(a), math.sin(a)) * d;
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(star..close(), Paint()..color = dark);
  }

  @override
  bool shouldRepaint(_CoinPainter old) => old.dinar != dinar;
}
