import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Placeholder art for the city (milestone 2): every building is drawn with simple
/// Andalusian shapes — sandstone blocks, horseshoe arches, domes, crenellations.
/// Final art will replace this painter without touching the rest of the screen.
class BuildingPainter extends CustomPainter {
  const BuildingPainter(
      {required this.type, this.faded = false, this.scaffold = false});

  final String type;

  /// Locked or empty: drawn as a pale outline of what will stand here.
  final bool faded;

  /// First construction still running.
  final bool scaffold;

  static const sand = Color(0xFFE3C9A0);
  static const sandDark = Color(0xFFC4A274);
  static const sandTop = Color(0xFFF0DCB8);
  static const white = Color(0xFFF3EBDD);
  static const whiteDark = Color(0xFFD6C7AE);
  static const whiteTop = Color(0xFFFFF8EC);
  static const roof = Color(0xFFB5552F);
  static const roofDark = Color(0xFF8E3E20);
  static const gold = Color(0xFFD9A441);
  static const goldDark = Color(0xFFA97A22);
  static const tile = Color(0xFF2F6E8E);
  static const tileDark = Color(0xFF1F4E66);
  static const green = Color(0xFF4E8A4A);
  static const door = Color(0xFF3A2A1E);
  static const stone = Color(0xFF9C9A90);
  static const stoneDark = Color(0xFF75736B);
  static const wood = Color(0xFF8A5A33);
  static const woodDark = Color(0xFF65401F);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (faded || scaffold) {
      canvas.saveLayer(Offset.zero & size,
          Paint()..color = Color.fromRGBO(0, 0, 0, faded ? 0.32 : 0.6));
    }

    // Soft shadow on the ground.
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w * .5, h * .9), width: w * .9, height: h * .16),
      Paint()..color = const Color(0x33000000),
    );

    switch (type) {
      case 'palace':
        _palace(canvas, w, h);
      case 'farm':
        _farm(canvas, w, h);
      case 'sawmill':
        _sawmill(canvas, w, h);
      case 'quarry':
        _quarry(canvas, w, h);
      case 'iron_mine':
        _ironMine(canvas, w, h);
      case 'market':
        _market(canvas, w, h);
      case 'warehouse':
        _gabled(canvas, w, h,
            body: wood,
            bodyDark: woodDark,
            bodyTop: const Color(0xFFA4734A),
            crates: true);
      case 'barracks':
      case 'infantry_camp':
      case 'archery_camp':
      case 'cavalry_camp':
      case 'siege_workshop':
        _fort(canvas, w, h, flag: const Color(0xFFB23A2E));
      case 'drill_ground':
        _drillGround(canvas, w, h);
      case 'hospital':
        _domed(canvas, w, h,
            domeColor: white, domeDark: whiteDark, band: green);
      case 'house_of_wisdom':
        _domed(canvas, w, h, domeColor: tile, domeDark: tileDark, band: gold);
      case 'wall':
        _gate(canvas, w, h);
      case 'hero_hall':
        _fort(canvas, w, h, white: true, banners: true);
      case 'forge':
        _forge(canvas, w, h);
      case 'embassy':
        _gabled(canvas, w, h,
            body: sand, bodyDark: sandDark, bodyTop: sandTop, flags: true);
      case 'watchtower':
        _tower(canvas, w, h, slim: false);
      case 'mews':
        _tower(canvas, w, h, slim: true);
      default:
        _block(canvas, Rect.fromLTWH(w * .2, h * .4, w * .6, h * .45), w * .07,
            sand, sandDark, sandTop);
    }

    if (faded || scaffold) {
      canvas.restore();
    }
    if (scaffold) {
      const ScaffoldingPainter().paint(canvas, size);
    }
  }

  // ---------------------------------------------------------------- shapes

  /// A 2.5D box: front face, top face and right side, [depth] pixels deep.
  void _block(
      Canvas c, Rect r, double depth, Color front, Color side, Color top) {
    final topFace = Path()
      ..moveTo(r.left, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right + depth, r.top - depth * .7)
      ..lineTo(r.left + depth, r.top - depth * .7)
      ..close();
    final sideFace = Path()
      ..moveTo(r.right, r.top)
      ..lineTo(r.right + depth, r.top - depth * .7)
      ..lineTo(r.right + depth, r.bottom - depth * .7)
      ..lineTo(r.right, r.bottom)
      ..close();
    c.drawPath(sideFace, Paint()..color = side);
    c.drawRect(r, Paint()..color = front);
    c.drawPath(topFace, Paint()..color = top);
    c.drawRect(
      r,
      Paint()
        ..color = const Color(0x22000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  /// Horseshoe-arch opening, the signature shape of al-Andalus.
  void _arch(Canvas c, Rect r, {Color color = door}) {
    final radius = r.width / 2;
    final path = Path()
      ..moveTo(r.left + r.width * .08, r.bottom)
      ..lineTo(r.left + r.width * .08, r.top + radius)
      ..arcTo(
        Rect.fromCircle(
            center: Offset(r.center.dx, r.top + radius), radius: radius),
        math.pi * .82,
        math.pi * 1.36,
        false,
      )
      ..lineTo(r.right - r.width * .08, r.bottom)
      ..close();
    c.drawPath(path, Paint()..color = color);
    c.drawPath(
      path,
      Paint()
        ..color = const Color(0x55D9A441)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _crenels(Canvas c, Rect r, double depth, Color color, {int count = 6}) {
    final step = r.width / (count * 2 - 1);
    final paint = Paint()..color = color;
    for (var i = 0; i < count; i++) {
      final x = r.left + i * step * 2;
      c.drawRect(
          Rect.fromLTWH(
              x + depth * .5, r.top - depth * .7 - step * .9, step, step),
          paint);
    }
  }

  void _dome(Canvas c, Offset base, double radius, Color color, Color dark) {
    final rect = Rect.fromCircle(center: base, radius: radius);
    c.drawArc(rect, math.pi, math.pi, true, Paint()..color = color);
    c.drawArc(
      Rect.fromCircle(center: base, radius: radius),
      math.pi * 1.5,
      math.pi * .5,
      true,
      Paint()..color = dark.withValues(alpha: .45),
    );
    c.drawRect(
        Rect.fromLTWH(base.dx - radius * 1.05, base.dy - 2, radius * 2.1, 4),
        Paint()..color = dark);
    // Finial.
    final tip = Offset(base.dx, base.dy - radius);
    c.drawLine(
      tip,
      tip.translate(0, -radius * .35),
      Paint()
        ..color = gold
        ..strokeWidth = 2,
    );
    c.drawCircle(
        tip.translate(0, -radius * .4), radius * .09, Paint()..color = gold);
  }

  void _flag(Canvas c, Offset base, double height, Color color) {
    final top = base.translate(0, -height);
    c.drawLine(
      base,
      top,
      Paint()
        ..color = const Color(0xFF4A3A2A)
        ..strokeWidth = 1.6,
    );
    final cloth = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(top.dx + height * .55, top.dy + height * .14)
      ..lineTo(top.dx, top.dy + height * .3)
      ..close();
    c.drawPath(cloth, Paint()..color = color);
  }

  // ---------------------------------------------------------------- buildings

  void _palace(Canvas c, double w, double h) {
    final d = w * .05;
    // Side towers.
    for (final x in [w * .05, w * .8]) {
      final tower = Rect.fromLTWH(x, h * .3, w * .14, h * .58);
      _block(c, tower, d * .6, white, whiteDark, whiteTop);
      _dome(c, Offset(tower.center.dx + d * .3, tower.top - d * .4),
          tower.width * .48, gold, goldDark);
      _arch(
          c,
          Rect.fromLTWH(
              tower.left + tower.width * .3,
              tower.top + tower.height * .2,
              tower.width * .4,
              tower.height * .18));
    }
    // Main hall.
    final hall = Rect.fromLTWH(w * .2, h * .5, w * .6, h * .38);
    _block(c, hall, d, white, whiteDark, whiteTop);
    _crenels(c, hall, d, whiteDark, count: 7);
    _dome(
        c, Offset(w * .5 + d * .5, hall.top - d * .7), w * .17, gold, goldDark);
    // Gate and windows.
    _arch(c, Rect.fromLTWH(w * .43, h * .64, w * .14, h * .24));
    for (final x in [w * .26, w * .64]) {
      _arch(c, Rect.fromLTWH(x, h * .6, w * .08, h * .12), color: tileDark);
    }
    // Tiled band.
    c.drawRect(
        Rect.fromLTWH(hall.left, hall.top + h * .04, hall.width, h * .018),
        Paint()..color = tile);
  }

  void _fort(Canvas c, double w, double h,
      {Color? flag, bool white = false, bool banners = false}) {
    final body = Rect.fromLTWH(w * .14, h * .42, w * .66, h * .46);
    final d = w * .08;
    _block(
      c,
      body,
      d,
      white ? BuildingPainter.white : sand,
      white ? whiteDark : sandDark,
      white ? whiteTop : sandTop,
    );
    _crenels(c, body, d, white ? whiteDark : sandDark);
    _arch(c, Rect.fromLTWH(w * .38, h * .6, w * .18, h * .28));
    if (flag != null) {
      _flag(c, Offset(w * .74, body.top - d * .7), h * .3, flag);
    }
    if (banners) {
      for (final (x, color) in [(w * .2, green), (w * .62, gold)]) {
        c.drawRect(Rect.fromLTWH(x, body.top + h * .05, w * .08, h * .2),
            Paint()..color = color);
      }
      _dome(c, Offset(w * .47 + d * .5, body.top - d * .7), w * .12, gold,
          goldDark);
    }
  }

  void _domed(Canvas c, double w, double h,
      {required Color domeColor,
      required Color domeDark,
      required Color band}) {
    final body = Rect.fromLTWH(w * .16, h * .46, w * .64, h * .42);
    final d = w * .08;
    _block(c, body, d, white, whiteDark, whiteTop);
    _dome(c, Offset(w * .48 + d * .5, body.top - d * .7), w * .2, domeColor,
        domeDark);
    c.drawRect(
        Rect.fromLTWH(body.left, body.top + h * .04, body.width, h * .025),
        Paint()..color = band);
    for (var i = 0; i < 3; i++) {
      _arch(
          c,
          Rect.fromLTWH(body.left + body.width * (.1 + i * .3), h * .62,
              body.width * .18, h * .24));
    }
  }

  void _gabled(
    Canvas c,
    double w,
    double h, {
    required Color body,
    required Color bodyDark,
    required Color bodyTop,
    bool crates = false,
    bool flags = false,
  }) {
    final r = Rect.fromLTWH(w * .14, h * .5, w * .6, h * .38);
    final d = w * .08;
    _block(c, r, d, body, bodyDark, bodyTop);
    final roofPath = Path()
      ..moveTo(r.left - w * .04, r.top)
      ..lineTo(r.center.dx + d * .4, r.top - h * .22)
      ..lineTo(r.right + d + w * .03, r.top - d * .7)
      ..lineTo(r.right + w * .04, r.top)
      ..close();
    c.drawPath(roofPath, Paint()..color = roof);
    c.drawLine(
      Offset(r.left - w * .04, r.top),
      Offset(r.right + w * .04, r.top),
      Paint()
        ..color = roofDark
        ..strokeWidth = 2,
    );
    _arch(c, Rect.fromLTWH(w * .36, h * .64, w * .16, h * .24));
    if (crates) {
      for (final (x, y) in [
        (w * .74, h * .74),
        (w * .84, h * .76),
        (w * .79, h * .64)
      ]) {
        _block(c, Rect.fromLTWH(x, y, w * .1, h * .1), w * .02,
            const Color(0xFFB98A55), woodDark, const Color(0xFFCFA370));
      }
    }
    if (flags) {
      _flag(c, Offset(r.left + w * .02, r.top), h * .28, green);
      _flag(c, Offset(r.right, r.top), h * .28, gold);
    }
  }

  void _tower(Canvas c, double w, double h, {required bool slim}) {
    final tw = slim ? w * .26 : w * .32;
    final r = Rect.fromLTWH(w * .5 - tw / 2, h * .14, tw, h * .74);
    final d = w * .06;
    _block(c, r, d, sand, sandDark, sandTop);
    for (var i = 0; i < 3; i++) {
      _arch(
        c,
        Rect.fromLTWH(r.left + tw * .32, r.top + r.height * (.15 + i * .25),
            tw * .36, r.height * .13),
        color: i == 2 ? door : tileDark,
      );
    }
    if (slim) {
      _dome(c, Offset(r.center.dx + d * .5, r.top - d * .7), tw * .55, tile,
          tileDark);
      // Perch with falcons.
      final perch = Paint()
        ..color = woodDark
        ..strokeWidth = 2;
      c.drawLine(Offset(r.right + d, h * .42), Offset(w * .92, h * .42), perch);
      for (final x in [w * .8, w * .9]) {
        final bird = Path()
          ..moveTo(x - 6, h * .36)
          ..quadraticBezierTo(x - 2, h * .32, x, h * .38)
          ..quadraticBezierTo(x + 2, h * .32, x + 6, h * .36);
        c.drawPath(
          bird,
          Paint()
            ..color = door
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    } else {
      _crenels(c, r, d, sandDark, count: 3);
      _flag(c, Offset(r.center.dx + d * .5, r.top - d * .7 - 4), h * .2,
          const Color(0xFFB23A2E));
    }
  }

  void _forge(Canvas c, double w, double h) {
    final r = Rect.fromLTWH(w * .14, h * .48, w * .62, h * .4);
    final d = w * .08;
    _block(c, r, d, stone, stoneDark, const Color(0xFFB4B2A8));
    // Chimney and smoke.
    final chimney = Rect.fromLTWH(w * .6, h * .24, w * .1, h * .26);
    _block(c, chimney, d * .4, stoneDark, const Color(0xFF5E5C56), stone);
    for (var i = 0; i < 3; i++) {
      c.drawCircle(
        Offset(w * (.68 + i * .05), h * (.18 - i * .06)),
        w * (.04 + i * .015),
        Paint()..color = const Color(0x55CCCCCC),
      );
    }
    // Glowing furnace.
    _arch(c, Rect.fromLTWH(w * .32, h * .62, w * .2, h * .26),
        color: const Color(0xFFE2752B));
    c.drawCircle(Offset(w * .42, h * .8), w * .05,
        Paint()..color = const Color(0xFFFFC15A));
  }

  void _market(Canvas c, double w, double h) {
    for (final (x, y, color) in [
      (w * .08, h * .5, const Color(0xFFB23A2E)),
      (w * .48, h * .44, tile),
      (w * .3, h * .62, green),
    ]) {
      final width = w * .42;
      final stall = Rect.fromLTWH(x, y + h * .14, width * .9, h * .2);
      c.drawRect(stall, Paint()..color = sand);
      c.drawRect(
        Rect.fromLTWH(stall.left + 4, stall.top + 4, stall.width - 8, h * .06),
        Paint()..color = const Color(0xFFCB8B3E),
      ); // goods
      final canopy = Path()
        ..moveTo(x - 4, y + h * .15)
        ..lineTo(x + width * .45, y)
        ..lineTo(x + width * .9 + 4, y + h * .15)
        ..close();
      c.drawPath(canopy, Paint()..color = color);
      // Stripes.
      for (var i = 1; i < 4; i++) {
        c.drawLine(
          Offset(x + width * .45, y),
          Offset(x - 4 + (width * .9 + 8) * i / 4, y + h * .15),
          Paint()
            ..color = const Color(0x88FFFFFF)
            ..strokeWidth = 2,
        );
      }
    }
  }

  void _drillGround(Canvas c, double w, double h) {
    final yard = Rect.fromLTWH(w * .06, h * .4, w * .88, h * .5);
    c.drawOval(yard, Paint()..color = const Color(0xFFD8BE8C));
    c.drawOval(
      yard,
      Paint()
        ..color = woodDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    // Fence posts.
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi * 2 / 12;
      final p = Offset(yard.center.dx + yard.width / 2 * math.cos(a),
          yard.center.dy + yard.height / 2 * math.sin(a));
      c.drawLine(
        p,
        p.translate(0, -8),
        Paint()
          ..color = woodDark
          ..strokeWidth = 3,
      );
    }
    // Targets.
    for (final x in [w * .32, w * .66]) {
      final center = Offset(x, h * .58);
      for (final (r, color) in [
        (w * .09, Colors.white),
        (w * .06, const Color(0xFFB23A2E)),
        (w * .03, Colors.white)
      ]) {
        c.drawCircle(center, r, Paint()..color = color);
      }
      c.drawLine(
        center.translate(0, w * .09),
        center.translate(0, h * .2),
        Paint()
          ..color = woodDark
          ..strokeWidth = 3,
      );
    }
  }

  void _gate(Canvas c, double w, double h) {
    final d = w * .05;
    final wall = Rect.fromLTWH(w * .02, h * .42, w * .96, h * .46);
    _block(c, wall, d, sand, sandDark, sandTop);
    _crenels(c, wall, d, sandDark, count: 9);
    for (final x in [w * .18, w * .66]) {
      final tower = Rect.fromLTWH(x, h * .2, w * .16, h * .68);
      _block(c, tower, d, sand, sandDark, sandTop);
      _crenels(c, tower, d, sandDark, count: 2);
    }
    _arch(c, Rect.fromLTWH(w * .38, h * .46, w * .22, h * .42));
    c.drawRect(Rect.fromLTWH(w * .4, h * .44, w * .18, h * .025),
        Paint()..color = tile);
  }

  void _farm(Canvas c, double w, double h) {
    final field = Rect.fromLTWH(w * .04, h * .34, w * .92, h * .56);
    c.drawRRect(RRect.fromRectAndRadius(field, const Radius.circular(10)),
        Paint()..color = const Color(0xFF7A9A3C));
    final rows = Paint()
      ..color = const Color(0xFFE2C35A)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 5; i++) {
      final y = field.top + field.height * (.15 + i * .18);
      c.drawLine(Offset(field.left + 10, y), Offset(field.right - 10, y), rows);
    }
    // Small hut at the field's far corner.
    c.save();
    c.translate(w * .56, 0);
    _gabled(c, w * .42, h * .62,
        body: sand, bodyDark: sandDark, bodyTop: sandTop);
    c.restore();
  }

  void _sawmill(Canvas c, double w, double h) {
    _gabled(c, w * .8, h,
        body: wood, bodyDark: woodDark, bodyTop: const Color(0xFFA4734A));
    // Log pile.
    final logPaint = Paint()..color = const Color(0xFFB9824E);
    final ring = Paint()
      ..color = woodDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final (x, y) in [
      (w * .74, h * .82),
      (w * .86, h * .82),
      (w * .8, h * .72)
    ]) {
      c.drawCircle(Offset(x, y), w * .06, logPaint);
      c.drawCircle(Offset(x, y), w * .06, ring);
      c.drawCircle(Offset(x, y), w * .025, ring);
    }
  }

  void _quarry(Canvas c, double w, double h) {
    final rocks = [
      [
        Offset(w * .08, h * .88),
        Offset(w * .2, h * .52),
        Offset(w * .42, h * .4),
        Offset(w * .56, h * .6),
        Offset(w * .6, h * .88)
      ],
      [
        Offset(w * .4, h * .88),
        Offset(w * .55, h * .48),
        Offset(w * .76, h * .42),
        Offset(w * .92, h * .7),
        Offset(w * .94, h * .88)
      ],
    ];
    for (final points in rocks) {
      final path = Path()..addPolygon(points, true);
      c.drawPath(path, Paint()..color = stone);
      c.drawPath(
        path,
        Paint()
          ..color = stoneDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    // Cut blocks.
    _block(c, Rect.fromLTWH(w * .22, h * .74, w * .14, h * .12), w * .03,
        const Color(0xFFC9C6BA), stoneDark, Colors.white70);
    _block(c, Rect.fromLTWH(w * .66, h * .76, w * .12, h * .1), w * .03,
        const Color(0xFFC9C6BA), stoneDark, Colors.white70);
  }

  void _ironMine(Canvas c, double w, double h) {
    final rocks = [
      [
        Offset(w * .08, h * .88),
        Offset(w * .22, h * .46),
        Offset(w * .5, h * .34),
        Offset(w * .78, h * .46),
        Offset(w * .92, h * .88),
      ],
    ];
    for (final points in rocks) {
      final path = Path()..addPolygon(points, true);
      c.drawPath(path, Paint()..color = const Color(0xFF5D646E));
      c.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF3E444D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    _arch(c, Rect.fromLTWH(w * .36, h * .56, w * .28, h * .32), color: door);
    _block(c, Rect.fromLTWH(w * .18, h * .76, w * .14, h * .1), w * .03,
        const Color(0xFF8C97A4), const Color(0xFF4F5761), const Color(0xFFB5C0CD));
  }

  @override
  bool shouldRepaint(BuildingPainter old) =>
      old.type != type || old.faded != faded || old.scaffold != scaffold;
}

/// Wooden scaffolding drawn over a building whose first construction is running.
class ScaffoldingPainter extends CustomPainter {
  const ScaffoldingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final pole = Paint()
      ..color = const Color(0xFF8A5A33)
      ..strokeWidth = 2.5;
    for (var i = 0; i < 4; i++) {
      final x = w * (.18 + i * .21);
      canvas.drawLine(Offset(x, h * .3), Offset(x, h * .9), pole);
    }
    for (var j = 0; j < 3; j++) {
      final y = h * (.42 + j * .17);
      canvas.drawLine(Offset(w * .15, y), Offset(w * .85, y), pole);
    }
    canvas.drawLine(Offset(w * .18, h * .9), Offset(w * .81, h * .42), pole);
  }

  @override
  bool shouldRepaint(ScaffoldingPainter oldDelegate) => false;
}
