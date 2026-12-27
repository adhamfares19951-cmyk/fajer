import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../core/widgets/game_asset_image.dart';
import '../data/city.dart';
import 'world_map_iso.dart';

/// Pure viewport geometry for the isometric 500×500 world map.
///
/// "World" units are the 2:1 projection at zoom 1; the camera is a map coordinate.
class WorldMapViewport {
  const WorldMapViewport._();

  static const double minScale = 0.4;
  static const double maxScale = 1.4;
  static const double startScale = 0.62;

  /// The part of the projected world shown on screen.
  static Rect worldRect({
    required Size viewport,
    required double cameraX,
    required double cameraY,
    required double scale,
  }) =>
      Rect.fromCenter(
        center: WorldMapIso.gridToIso(cameraX, cameraY),
        width: viewport.width / scale,
        height: viewport.height / scale,
      );

  static Offset toScreen({
    required double x,
    required double y,
    required Size viewport,
    required double cameraX,
    required double cameraY,
    required double scale,
  }) =>
      viewport.center(Offset.zero) +
      (WorldMapIso.gridToIso(x, y) - WorldMapIso.gridToIso(cameraX, cameraY)) *
          scale;

  static Offset toGrid({
    required Offset point,
    required Size viewport,
    required double cameraX,
    required double cameraY,
    required double scale,
  }) =>
      WorldMapIso.isoToGrid(
        WorldMapIso.gridToIso(cameraX, cameraY) +
            (point - viewport.center(Offset.zero)) / scale,
      );

  /// Smallest block of tiles that covers [world]. Its corners are off screen: the
  /// screen is a diamond on the grid.
  static ({int minX, int maxX, int minY, int maxY}) tilesCovering(
    Rect world,
    int mapSize,
  ) {
    final corners = [
      for (final c in [
        world.topLeft,
        world.topRight,
        world.bottomLeft,
        world.bottomRight,
      ])
        WorldMapIso.isoToGrid(c),
    ];
    final xs = corners.map((c) => c.dx);
    final ys = corners.map((c) => c.dy);
    final last = math.max(0, mapSize - 1);
    return (
      minX: xs.reduce(math.min).round().clamp(0, last),
      maxX: xs.reduce(math.max).round().clamp(0, last),
      minY: ys.reduce(math.min).round().clamp(0, last),
      maxY: ys.reduce(math.max).round().clamp(0, last),
    );
  }

  /// Centers of the server chunks that show at least one tile inside [world].
  static List<(int, int)> chunkCentersFor({
    required Rect world,
    required int radius,
    required int mapSize,
  }) {
    final bounds = tilesCovering(world, mapSize);
    final stride = radius * 2 + 1;
    final maxCenter = math.max(radius, mapSize - 1 - radius);
    final seen = world.inflate(WorldMapIso.tileHeight / 2);

    final out = <(int, int)>[];
    for (var gy = bounds.minY ~/ stride; gy <= bounds.maxY ~/ stride; gy++) {
      for (var gx = bounds.minX ~/ stride; gx <= bounds.maxX ~/ stride; gx++) {
        final cx = (gx * stride + radius).clamp(radius, maxCenter);
        final cy = (gy * stride + radius).clamp(radius, maxCenter);
        var visible = false;
        for (var y = cy - radius; y <= cy + radius && !visible; y++) {
          for (var x = cx - radius; x <= cx + radius && !visible; x++) {
            visible = seen.contains(
              WorldMapIso.gridToIso(x.toDouble(), y.toDouble()),
            );
          }
        }
        if (visible && !out.contains((cx, cy))) out.add((cx, cy));
      }
    }
    return out;
  }

  /// Andalusian region of a tile, matching `MapService::regionAt`.
  static String regionAt(int x, int y, int size) {
    final centre = size ~/ 2;
    final dx = x - centre;
    final dy = y - centre;
    if (dx * dx + dy * dy <= 65 * 65) return 'cordoba';
    if (y < size ~/ 3) return 'mountains';
    if (y > (size * 2) ~/ 3) return 'coasts';
    return 'plains';
  }
}

enum MapItemKind { deco, resource, enemy, city }

/// One picture standing on the map: a target the player can tap, or scenery.
class MapSceneItem {
  MapSceneItem({
    required this.x,
    required this.y,
    required this.kind,
    required this.asset,
    this.tile,
  }) : rect = _rectFor(x, y, kind);

  final int x;
  final int y;
  final MapItemKind kind;
  final String asset;

  /// The server's tile, or null for scenery.
  final Map<String, dynamic>? tile;

  /// Where the square picture goes, in world units.
  final Rect rect;

  /// Targets are drawn twice as wide as their tile.
  static const targetSize = WorldMapIso.tileWidth * 2;
  static const decoSize = WorldMapIso.tileWidth * 1.35;

  /// The pictures stand on an oval whose centre is this far down the image.
  static const _footing = 0.76;

  static Rect _rectFor(int x, int y, MapItemKind kind) {
    final size = kind == MapItemKind.deco ? decoSize : targetSize;
    final at = WorldMapIso.gridToIso(x.toDouble(), y.toDouble());
    return Rect.fromLTWH(at.dx - size / 2, at.dy - size * _footing, size, size);
  }

  Offset get ground => WorldMapIso.gridToIso(x.toDouble(), y.toDouble());

  /// The painted part of the picture, without its empty corners.
  Rect get body => Rect.fromLTRB(
        rect.left + rect.width * 0.12,
        rect.top + rect.height * 0.22,
        rect.right - rect.width * 0.12,
        rect.bottom - rect.height * 0.04,
      );

  int get level => (tile?['level'] as num?)?.toInt() ?? 1;

  Map<String, dynamic>? get city => tile?['city'] as Map<String, dynamic>?;

  bool get isMine => city?['is_mine'] == true;

  static MapSceneItem forTile(Map<String, dynamic> tile) {
    final data = (tile['data'] as Map?) ?? const {};
    final city = tile['city'] as Map?;
    final (kind, asset) = switch (tile['type']) {
      'resource' => (
          MapItemKind.resource,
          GameAssetImage.mapTile('${data['resource'] ?? 'wheat'}'),
        ),
      'enemy' => (
          MapItemKind.enemy,
          GameAssetImage.mapEnemy('${data['enemy_key'] ?? 'bandits'}'),
        ),
      'big_raider_camp' => (
          MapItemKind.enemy,
          GameAssetImage.mapEnemy('rebel_fortresses'),
        ),
      _ => (
          MapItemKind.city,
          WorldMapIso.castleAsset(
              (city?['palace_level'] as num?)?.toInt() ?? 1),
        ),
    };
    return MapSceneItem(
      x: (tile['x'] as num).toInt(),
      y: (tile['y'] as num).toInt(),
      kind: kind,
      asset: asset,
      tile: tile,
    );
  }
}

/// Everything standing in a block of tiles, sorted from the back to the front.
List<MapSceneItem> buildMapScene({
  required ({int minX, int maxX, int minY, int maxY}) bounds,
  required Map<String, dynamic>? Function(int x, int y) tileAt,
  required int mapSize,
}) {
  final items = <MapSceneItem>[];

  bool nearTarget(int x, int y) {
    // Wider behind than in front: tall scenery covers what stands behind it.
    for (var dy = -2; dy <= 1; dy++) {
      for (var dx = -2; dx <= 1; dx++) {
        if (tileAt(x + dx, y + dy) != null) return true;
      }
    }
    return false;
  }

  for (var y = bounds.minY; y <= bounds.maxY; y++) {
    for (var x = bounds.minX; x <= bounds.maxX; x++) {
      final tile = tileAt(x, y);
      if (tile != null) {
        items.add(MapSceneItem.forTile(tile));
        continue;
      }
      final deco =
          WorldMapIso.decoAsset(x, y, WorldMapViewport.regionAt(x, y, mapSize));
      // Scenery never stands against a target, so it can't hide one.
      if (deco != null && !nearTarget(x, y)) {
        items
            .add(MapSceneItem(x: x, y: y, kind: MapItemKind.deco, asset: deco));
      }
    }
  }
  return WorldMapIso.sortByDepth(items, xOf: (i) => i.x, yOf: (i) => i.y);
}

/// The target under a finger: the picture nearest to the player, else the tile itself.
MapSceneItem? mapItemAt(List<MapSceneItem> scene, Offset world) {
  for (final item in scene.reversed) {
    if (item.kind != MapItemKind.deco && item.body.contains(world)) return item;
  }
  final grid = WorldMapIso.isoToGrid(world);
  return scene
      .where((i) =>
          i.kind != MapItemKind.deco &&
          i.x == grid.dx.round() &&
          i.y == grid.dy.round())
      .firstOrNull;
}

/// Decoded map pictures and laid-out labels, kept while the map is open.
class MapArtCache extends ChangeNotifier {
  final Map<String, ui.Image?> _images = {};
  final Map<String, ui.ImageShader> _grounds = {};
  final Map<(String, double, Color), TextPainter> _labels = {};
  final List<(ImageStream, ImageStreamListener)> _streams = [];
  bool _disposed = false;

  /// The picture, or null while it loads (listeners hear about it) or when it is missing.
  ui.Image? image(String asset, {int? width}) {
    if (_images.containsKey(asset)) return _images[asset];
    _images[asset] = null;
    final ImageProvider provider = width == null
        ? AssetImage(asset)
        : ResizeImage(AssetImage(asset), width: width);
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, alreadyLoaded) {
        final copy = info.image.clone();
        info.dispose();
        if (_disposed) {
          copy.dispose();
          return;
        }
        _images[asset]?.dispose();
        _images[asset] = copy;
        // An image that was ready arrives in the middle of painting: it is drawn right away.
        if (!alreadyLoaded) notifyListeners();
      },
      onError: (_, __) {},
    );
    _streams.add((stream, listener));
    stream.addListener(listener);
    return _images[asset];
  }

  /// How many tiles one ground texture spreads over before it repeats.
  static const tilesPerTexture = 8;

  /// Ground of a region laid flat on the diamond grid and repeated without end.
  ui.ImageShader? ground(String region) {
    final ready = _grounds[region];
    if (ready != null) return ready;
    final texture = image(WorldMapIso.groundAsset(region));
    if (texture == null) return null;
    final k = tilesPerTexture / texture.width;
    const hw = WorldMapIso.tileWidth / 2;
    const hh = WorldMapIso.tileHeight / 2;
    final matrix = Matrix4.identity()
      ..setEntry(0, 0, hw * k)
      ..setEntry(1, 0, hh * k)
      ..setEntry(0, 1, -hw * k)
      ..setEntry(1, 1, hh * k);
    return _grounds[region] = ui.ImageShader(
      texture,
      TileMode.repeated,
      TileMode.repeated,
      matrix.storage,
      filterQuality: FilterQuality.medium,
    );
  }

  TextPainter label(String text, double size, Color color) {
    // Zooming asks for many sizes: whole pixels are enough.
    final px = size.roundToDouble();
    if (_labels.length > 400) _clearLabels();
    return _labels.putIfAbsent(
      (text, px, color),
      () => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: px,
            height: 1.15,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        textDirection: TextDirection.rtl,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 150),
    );
  }

  void _clearLabels() {
    for (final painter in _labels.values) {
      painter.dispose();
    }
    _labels.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    for (final shader in _grounds.values) {
      shader.dispose();
    }
    for (final image in _images.values) {
      image?.dispose();
    }
    _clearLabels();
    super.dispose();
  }
}

/// Draws the ground, the scenery and the targets that are on screen, back to front.
class WorldMapPainter extends CustomPainter {
  WorldMapPainter({
    required this.art,
    required this.scene,
    required this.cameraX,
    required this.cameraY,
    required this.scale,
    required this.mapSize,
    required this.selected,
    required this.describe,
    required this.onSelect,
    this.marches = const [],
    this.now,
    this.reducedMotion = false,
  }) : super(repaint: art);

  final MapArtCache art;
  final List<MapSceneItem> scene;
  final double cameraX;
  final double cameraY;
  final double scale;
  final int mapSize;
  final (int, int)? selected;
  final List<MarchInfo> marches;
  final DateTime? now;
  final bool reducedMotion;

  /// Spoken name of a target, for screen readers.
  final String Function(MapSceneItem item) describe;
  final void Function(MapSceneItem item) onSelect;

  static const _enemy = Color(0xFFF0574A);
  static const _resource = Color(0xFF5DBB63);
  static const _gold = Color(0xFFF3CF7A);

  /// Pictures are decoded no larger than they are ever shown.
  static const _spriteWidth = 384;

  Rect _world(Size size) => WorldMapViewport.worldRect(
        viewport: size,
        cameraX: cameraX,
        cameraY: cameraY,
        scale: scale,
      );

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final world = _world(size);

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-world.center.dx, -world.center.dy);

    _paintGround(canvas, world);
    if (selected case (final x, final y)) {
      _paintSelection(canvas, x, y);
    }
    if (marches.isNotEmpty) {
      _paintMarches(canvas);
    }

    final sprite = Paint()..filterQuality = FilterQuality.medium;
    final shown = [
      for (final item in scene)
        if (item.rect.overlaps(world)) item,
    ];
    for (final item in shown) {
      _paintFooting(canvas, item);
      final image = art.image(item.asset, width: _spriteWidth);
      if (image != null) {
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          item.rect,
          sprite,
        );
      }
      if (item.city?['shielded'] == true) _paintShield(canvas, item);
    }
    canvas.restore();

    // Names and levels go last so no picture hides them, and stay readable at any zoom.
    for (final item in shown) {
      if (item.kind == MapItemKind.deco) continue;
      final at = size.center(Offset.zero) +
          (item.ground +
                  const Offset(0, MapSceneItem.targetSize * 0.23) -
                  world.center) *
              scale;
      item.kind == MapItemKind.city
          ? _paintRibbon(canvas, at, item)
          : _paintLevel(canvas, at, item);
    }
  }

  void _paintGround(Canvas canvas, Rect world) {
    final tiles = WorldMapViewport.tilesCovering(world, mapSize);
    final base = WorldMapViewport.regionAt(
      cameraX.round().clamp(0, mapSize - 1),
      cameraY.round().clamp(0, mapSize - 1),
      mapSize,
    );
    canvas.drawRect(world, _groundPaint(base));

    // Other regions in view are laid over it with a soft edge.
    final others = <String, Path>{};
    for (var y = tiles.minY; y <= tiles.maxY; y++) {
      var from = tiles.minX;
      while (from <= tiles.maxX) {
        final region = WorldMapViewport.regionAt(from, y, mapSize);
        var to = from;
        while (to < tiles.maxX &&
            WorldMapViewport.regionAt(to + 1, y, mapSize) == region) {
          to++;
        }
        if (region != base) {
          (others[region] ??= Path())
              .addPolygon(_diamond(from, to, y, y), true);
        }
        from = to + 1;
      }
    }
    others.forEach((region, path) => canvas.drawPath(
          path,
          _groundPaint(region)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
        ));

    // Beyond the edge of the kingdom.
    final corners = [
      world.topLeft,
      world.topRight,
      world.bottomLeft,
      world.bottomRight,
    ].map(WorldMapIso.isoToGrid);
    if (corners.every((c) =>
        c.dx >= 0 && c.dy >= 0 && c.dx < mapSize - 1 && c.dy < mapSize - 1)) {
      return;
    }
    final kingdom = Path()
      ..addPolygon(_diamond(0, mapSize - 1, 0, mapSize - 1), true);
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(world.inflate(4)),
      kingdom,
    );
    canvas.drawPath(outside, Paint()..color = const Color(0xE60B1720));
  }

  Paint _groundPaint(String region) {
    final shader = art.ground(region);
    return shader == null
        ? (Paint()
          ..color = switch (region) {
            'mountains' => const Color(0xFF4F5A35),
            'coasts' => const Color(0xFFC79A5B),
            'cordoba' => const Color(0xFF4F7D1E),
            _ => const Color(0xFFBE9440),
          })
        : (Paint()..shader = shader);
  }

  /// Outline of a block of tiles, `x` from..to and `y` from..to.
  static List<Offset> _diamond(int x0, int x1, int y0, int y1) => [
        WorldMapIso.gridToIso(x0 - .5, y0 - .5),
        WorldMapIso.gridToIso(x1 + .5, y0 - .5),
        WorldMapIso.gridToIso(x1 + .5, y1 + .5),
        WorldMapIso.gridToIso(x0 - .5, y1 + .5),
      ];

  void _paintSelection(Canvas canvas, int x, int y) {
    final at = WorldMapIso.gridToIso(x.toDouble(), y.toDouble());
    const w = WorldMapIso.tileWidth * 1.3;
    const h = WorldMapIso.tileHeight * 1.3;
    final path = Path()
      ..addPolygon([
        at - const Offset(0, h),
        at + const Offset(w, 0),
        at + const Offset(0, h),
        at - const Offset(w, 0),
      ], true);
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = const Color(0xAAFFE08A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      )
      ..drawPath(path, Paint()..color = const Color(0x55FFE9A8))
      ..drawPath(
        path,
        Paint()
          ..color = const Color(0xFFFFE9A8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      );
  }

  /// Light red under enemies and green under resources.
  void _paintFooting(Canvas canvas, MapSceneItem item) {
    final color = switch (item.kind) {
      MapItemKind.enemy => _enemy,
      MapItemKind.resource => _resource,
      _ => null,
    };
    if (color == null) return;
    canvas.drawOval(
      Rect.fromCenter(
        center: item.ground,
        width: MapSceneItem.targetSize * 1.04,
        height: MapSceneItem.targetSize * 0.52,
      ),
      Paint()
        ..color = color.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
  }

  void _paintShield(Canvas canvas, MapSceneItem item) {
    final dome = item.body.inflate(14);
    canvas
      ..drawOval(dome, Paint()..color = const Color(0x265CE1E6))
      ..drawOval(
        dome,
        Paint()
          ..color = const Color(0xBB9FF3F6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  double get _labelSize => (17 * scale).clamp(10.0, 15.0);

  void _paintLevel(Canvas canvas, Offset at, MapSceneItem item) {
    final color = item.kind == MapItemKind.enemy ? _enemy : _resource;
    final text = art.label('${item.level}', _labelSize, Colors.white);
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: at,
        width: math.max(text.width + 14, text.height + 6),
        height: text.height + 3,
      ),
      const Radius.circular(20),
    );
    canvas
      ..drawRRect(box, Paint()..color = Color.lerp(color, Colors.black, .42)!)
      ..drawRRect(
        box,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
  }

  /// City name on a ribbon with swallow-tail ends, and its palace level in front of it.
  void _paintRibbon(Canvas canvas, Offset at, MapSceneItem item) {
    final mine = item.isMine;
    final name = art.label(
      '${item.city?['name'] ?? ''}',
      _labelSize,
      mine ? const Color(0xFF2A1C08) : Colors.white,
    );
    final level =
        art.label('${item.city?['palace_level'] ?? 1}', _labelSize, _gold);
    final h = name.height + 5;
    final half = name.width / 2 + 9;
    final tail = h * 0.55;
    final ribbon = Path()
      ..moveTo(at.dx - half - tail, at.dy - h / 2)
      ..lineTo(at.dx + half + tail, at.dy - h / 2)
      ..lineTo(at.dx + half + tail * .4, at.dy)
      ..lineTo(at.dx + half + tail, at.dy + h / 2)
      ..lineTo(at.dx - half - tail, at.dy + h / 2)
      ..lineTo(at.dx - half - tail * .4, at.dy)
      ..close();
    canvas
      ..drawShadow(ribbon, Colors.black, 2, false)
      ..drawPath(
        ribbon,
        Paint()
          ..color = mine ? const Color(0xFFE2B04A) : const Color(0xFF7E2F2A),
      )
      ..drawPath(
        ribbon,
        Paint()
          ..color = mine ? const Color(0xFFFFF0C2) : const Color(0xFFE9B08F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    name.paint(canvas, at - Offset(name.width / 2, name.height / 2));

    final badge = Offset(at.dx + half + tail + h * .35, at.dy);
    final radius = math.max(level.width / 2 + 4, h / 2 + 1);
    canvas
      ..drawCircle(badge, radius, Paint()..color = const Color(0xFF142536))
      ..drawCircle(
        badge,
        radius,
        Paint()
          ..color = _gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    level.paint(canvas, badge - Offset(level.width / 2, level.height / 2));
  }

  void _paintMarches(Canvas canvas) {
    final current = now ?? DateTime.now().toUtc();
    for (final m in marches) {
      // Standing armies (garrisoned, or waiting for a rally to set off) do not move.
      if (m.isGarrisoned || m.isRallyWaiting) continue;
      final isReturning = m.status == 'returning';
      final from = WorldMapIso.gridToIso(m.fromX.toDouble(), m.fromY.toDouble());
      final to = WorldMapIso.gridToIso(m.toX.toDouble(), m.toY.toDouble());
      final start = isReturning ? to : from;
      final end = isReturning ? from : to;

      final lineColor = isReturning
          ? _resource
          : (m.purpose == 'reinforce'
              ? const Color(0xFF4CA8E0)
              : (m.purpose == 'gather' ? _gold : _enemy));

      // Dashed line from origin to destination.
      final delta = end - start;
      final dist = delta.distance;
      if (dist > 1.0) {
        final dir = delta / dist;
        final paint = Paint()
          ..color = lineColor.withValues(alpha: 0.85)
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round;
        const dash = 14.0;
        const gap = 10.0;
        var pos = 0.0;
        while (pos < dist) {
          final segEnd = math.min(pos + dash, dist);
          canvas.drawLine(start + dir * pos, start + dir * segEnd, paint);
          pos += dash + gap;
        }
      }

      // Compute real-time marker progress along the active leg.
      double progress;
      if (reducedMotion) {
        progress = 0.5;
      } else if (isReturning) {
        final legStart = m.arrivesAt;
        final legEnd = m.returnsAt ?? m.arrivesAt;
        final totalMs = legEnd.difference(legStart).inMilliseconds;
        final elapsedMs = current.difference(legStart).inMilliseconds;
        progress = totalMs <= 0 ? 1.0 : (elapsedMs / totalMs).clamp(0.0, 1.0);
      } else {
        final totalMs = m.arrivesAt.difference(m.departsAt).inMilliseconds;
        final elapsedMs = current.difference(m.departsAt).inMilliseconds;
        progress = totalMs <= 0 ? 1.0 : (elapsedMs / totalMs).clamp(0.0, 1.0);
      }

      final marker = Offset.lerp(start, end, progress)!;
      canvas
        ..drawCircle(marker, 9.0, Paint()..color = const Color(0xEE101C28))
        ..drawCircle(
          marker,
          9.0,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2,
        )
        ..drawCircle(marker, 3.8, Paint()..color = lineColor);
    }
  }

  @override
  bool shouldRepaint(WorldMapPainter old) =>
      !identical(old.scene, scene) ||
      old.cameraX != cameraX ||
      old.cameraY != cameraY ||
      old.scale != scale ||
      old.mapSize != mapSize ||
      old.selected != selected ||
      old.marches != marches ||
      old.reducedMotion != reducedMotion ||
      (!reducedMotion && marches.isNotEmpty && old.now != now);

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
        final world = _world(size);
        return [
          for (final item in scene)
            if (item.kind != MapItemKind.deco && item.body.overlaps(world))
              CustomPainterSemantics(
                rect: Rect.fromPoints(
                  size.center(Offset.zero) +
                      (item.body.topLeft - world.center) * scale,
                  size.center(Offset.zero) +
                      (item.body.bottomRight - world.center) * scale,
                ),
                properties: SemanticsProperties(
                  label: describe(item),
                  button: true,
                  textDirection: TextDirection.rtl,
                  onTap: () => onSelect(item),
                ),
              ),
        ];
      };
}
