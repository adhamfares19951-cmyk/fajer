import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/art/game_art.dart';
import '../data/city.dart';
import 'world_map_iso.dart';

/// Where a march is on the map right now. Looks only: every time is the server's.
class MarchMotion {
  const MarchMotion({
    required this.start,
    required this.end,
    required this.progress,
  });

  factory MarchMotion.of(MarchInfo m, DateTime now) {
    final home = WorldMapIso.gridToIso(m.fromX.toDouble(), m.fromY.toDouble());
    final target = WorldMapIso.gridToIso(m.toX.toDouble(), m.toY.toDouble());
    if (m.status != 'returning') {
      return MarchMotion(
        start: home,
        end: target,
        progress: _share(m.departsAt, m.arrivesAt, now),
      );
    }
    final back = m.returnsAt ?? m.arrivesAt;
    // A recalled march turns round half-way through its time out, before the target.
    final half = m.departsAt.add(back.difference(m.departsAt) ~/ 2);
    final turned = half.isBefore(m.arrivesAt) ? half : m.arrivesAt;
    return MarchMotion(
      start:
          Offset.lerp(home, target, _share(m.departsAt, m.arrivesAt, turned))!,
      end: home,
      progress: _share(turned, back, now),
    );
  }

  static double _share(DateTime from, DateTime to, DateTime now) {
    final total = to.difference(from).inMilliseconds;
    if (total <= 0) return 1;
    return (now.difference(from).inMilliseconds / total).clamp(0.0, 1.0);
  }

  final Offset start;
  final Offset end;

  /// 0 to 1 of this leg.
  final double progress;

  Offset get position => Offset.lerp(start, end, progress)!;
}

/// Garrisoned armies and those waiting for a rally stand still in a city.
bool marchMoves(MarchInfo m) => !m.isGarrisoned && !m.isRallyWaiting;

/// Picture strip of a march: carts, rallies and scouts have their own, any other army
/// walks as its largest troop type.
String marchKind(MarchInfo m) => switch (m.purpose) {
      'gather' => 'gather',
      'rally' => 'rally',
      'scout' => 'scout',
      _ => m.mainTroop ?? 'infantry',
    };

/// Red to a fight, gold to a field, blue to an ally, green on the way home.
Color marchColor(MarchInfo m) => m.status == 'returning'
    ? const Color(0xFF7BE07F)
    : switch (m.purpose) {
        'gather' => const Color(0xFFFFD45E),
        'reinforce' => const Color(0xFF6DBDF5),
        _ => const Color(0xFFFF6A5C),
      };

/// Moves the armies on the map six times a second, between the server's own seconds.
class MarchClock extends ChangeNotifier {
  static const _step = Duration(milliseconds: 1000 ~/ 6);

  DateTime _base = DateTime.now().toUtc();
  final _since = Stopwatch()..start();
  Timer? _timer;

  /// Goes round with every step; the walk has four pictures.
  int frame = 0;

  DateTime get now => _base.add(_since.elapsed);

  /// Takes over the server's time, and runs only while something is walking.
  void sync(DateTime now, {required bool running}) {
    if (now != _base) {
      _base = now;
      _since.reset();
    }
    if (!running) {
      _timer?.cancel();
      _timer = null;
      _since.stop();
      _since.reset();
      return;
    }
    _since.start();
    _timer ??= Timer.periodic(_step, (_) {
      frame++;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Small arrows from an army to where it is going. With reduced motion: a plain line.
void paintMarchRoute(
  Canvas canvas, {
  required MarchInfo march,
  required MarchMotion motion,
  required Rect view,
  required double scale,
  required int frame,
  required bool still,
}) {
  final path = motion.end - motion.start;
  final length = path.distance;
  if (length < 1) return;
  final dir = path / length;
  final span = _inside(motion.start, dir, length, view.inflate(40 / scale));
  if (span == null) return;
  final color = marchColor(march);
  final walked = length * motion.progress;

  if (still) {
    canvas.drawLine(
      motion.start + dir * span.$1,
      motion.start + dir * span.$2,
      Paint()
        ..color = color
        ..strokeWidth = 3 / scale,
    );
    return;
  }

  // Sizes are on-screen ones, whatever the zoom.
  final gap = 17 / scale;
  final wing = 4.6 / scale;
  final side = Offset(-dir.dy, dir.dx);
  final ahead = Path();
  final behind = Path();
  final shift = (frame % 6) / 6 * gap;
  for (var at = (span.$1 / gap).floorToDouble() * gap + shift;
      at <= span.$2;
      at += gap) {
    if (at < span.$1) continue;
    final tip = motion.start + dir * at;
    final foot = tip - dir * (wing * 1.5);
    (at < walked ? behind : ahead)
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((foot + side * wing).dx, (foot + side * wing).dy)
      ..lineTo((tip - dir * (wing * .8)).dx, (tip - dir * (wing * .8)).dy)
      ..lineTo((foot - side * wing).dx, (foot - side * wing).dy)
      ..close();
  }
  final edge = Paint()
    ..color = const Color(0x99000000)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6 / scale;
  canvas
    ..drawPath(behind, Paint()..color = color.withValues(alpha: .35))
    ..drawPath(ahead, edge)
    ..drawPath(ahead, Paint()..color = color);
}

/// The stretch of a line inside a box, as distances from its start. A march can cross
/// the whole kingdom, and only what is on screen is drawn.
(double, double)? _inside(Offset from, Offset dir, double length, Rect box) {
  var lo = 0.0;
  var hi = length;
  for (final (p, d, min, max) in [
    (from.dx, dir.dx, box.left, box.right),
    (from.dy, dir.dy, box.top, box.bottom),
  ]) {
    if (d.abs() < 1e-9) {
      if (p < min || p > max) return null;
      continue;
    }
    final a = (min - p) / d;
    final b = (max - p) / d;
    lo = math.max(lo, math.min(a, b));
    hi = math.min(hi, math.max(a, b));
  }
  return lo < hi ? (lo, hi) : null;
}

/// Width of a walking army, in world units.
const marchSpriteSize = 92.0;

/// The strip an army walks with, and whether it is turned to the right.
({String asset, bool flip}) marchSprite(MarchInfo m, MarchMotion motion) {
  final way = motion.end - motion.start;
  return (
    asset: GameArt.march(marchKind(m), back: way.dy < 0),
    flip: way.dx > 0,
  );
}
