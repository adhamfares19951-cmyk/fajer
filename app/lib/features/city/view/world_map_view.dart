import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../core/art/game_art.dart';
import '../../../core/theme/app_theme.dart';
import '../data/city.dart';
import 'world_map_iso.dart';
import 'world_map_marches.dart';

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

  /// Targets keep inside the two tiles the server leaves between them, so the ground
  /// shows around each one. Cities are a little larger.
  static const targetSize = WorldMapIso.tileWidth;
  static const citySize = WorldMapIso.tileWidth * 1.2;
  static const decoSize = WorldMapIso.tileWidth * 0.85;

  /// The pictures stand on an oval whose centre is this far down the image.
  static const _footing = 0.74;

  static double sizeOf(MapItemKind kind) => switch (kind) {
        MapItemKind.deco => decoSize,
        MapItemKind.city => citySize,
        _ => targetSize,
      };

  static Rect _rectFor(int x, int y, MapItemKind kind) {
    final size = sizeOf(kind);
    final at = WorldMapIso.gridToIso(x.toDouble(), y.toDouble());
    return Rect.fromLTWH(at.dx - size / 2, at.dy - size * _footing, size, size);
  }

  Offset get ground => WorldMapIso.gridToIso(x.toDouble(), y.toDouble());

  /// The painted part of the picture, without its empty corners.
  Rect get body => Rect.fromLTRB(
        rect.left + rect.width * 0.04,
        rect.top + rect.height * 0.2,
        rect.right - rect.width * 0.04,
        rect.bottom - rect.height * 0.04,
      );

  int get level => (tile?['level'] as num?)?.toInt() ?? 1;

  Map<String, dynamic>? get city => tile?['city'] as Map<String, dynamic>?;

  bool get isMine => city?['is_mine'] == true;

  bool get isAlly => city?['is_ally'] == true;

  static MapSceneItem forTile(Map<String, dynamic> tile) {
    final data = (tile['data'] as Map?) ?? const {};
    final city = tile['city'] as Map?;
    final (kind, asset) = switch (tile['type']) {
      'resource' => (
          MapItemKind.resource,
          GameArt.mapResource('${data['resource'] ?? 'wheat'}'),
        ),
      'enemy' => (
          MapItemKind.enemy,
          GameArt.mapFoe('${data['enemy_key'] ?? 'bandits'}'),
        ),
      'big_raider_camp' => (
          MapItemKind.enemy,
          GameArt.bigRaiderCamp,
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
            fontFamily: AppTheme.fontFamily,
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
    this.clock,
    this.reducedMotion = false,
  }) : super(repaint: clock == null ? art : Listenable.merge([art, clock]));

  final MapArtCache art;
  final List<MapSceneItem> scene;
  final double cameraX;
  final double cameraY;
  final double scale;
  final int mapSize;
  final (int, int)? selected;
  final List<MarchInfo> marches;
  final DateTime? now;

  /// Steps of the walking armies; without it they stand where [now] puts them.
  final MarchClock? clock;
  final bool reducedMotion;

  /// Spoken name of a target, for screen readers.
  final String Function(MapSceneItem item) describe;
  final void Function(MapSceneItem item) onSelect;

  static const _enemy = Color(0xE68E2323);
  static const _resource = Color(0xE6101C2A);
  static const _mine = Color(0xF01F6B34);
  static const _ally = Color(0xF01F5C9A);
  static const _other = Color(0xF08E2323);

  /// Pictures are decoded no larger than they are ever shown.
  static const _spriteWidth = 384;
  static const _decoWidth = 256;

  /// Four frames side by side.
  static const _stripWidth = 768;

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
    final time = clock?.now ?? now ?? DateTime.now().toUtc();
    final walking = [
      for (final m in marches)
        if (marchMoves(m)) (m, MarchMotion.of(m, time)),
    ];
    for (final (m, motion) in walking) {
      paintMarchRoute(
        canvas,
        march: m,
        motion: motion,
        view: world,
        scale: scale,
        frame: clock?.frame ?? 0,
        still: reducedMotion,
      );
    }

    MapSceneItem? chosen;
    final shown = [
      for (final item in scene)
        if (item.rect.overlaps(world)) item,
    ];
    for (final item in shown) {
      if (item.kind != MapItemKind.deco && (item.x, item.y) == selected) {
        chosen = item;
      }
      _paintItem(canvas, item);
    }
    for (final (m, motion) in walking) {
      _paintArmy(canvas, m, motion, world);
    }
    canvas.restore();

    // Names and levels go last so no picture hides them, and stay readable at any zoom.
    for (final item in shown) {
      if (item.kind != MapItemKind.deco) _paintLabel(canvas, size, world, item);
    }

    // The chosen target stays lit while the rest of the map steps back.
    if (chosen != null) {
      canvas
        ..drawRect(Offset.zero & size, Paint()..color = const Color(0x8C05090F))
        ..save()
        ..clipRect(Offset.zero & size)
        ..translate(size.width / 2, size.height / 2)
        ..scale(scale)
        ..translate(-world.center.dx, -world.center.dy);
      _paintItem(canvas, chosen);
      canvas.restore();
      _paintLabel(canvas, size, world, chosen);
    }
  }

  void _paintItem(Canvas canvas, MapSceneItem item) {
    final image = art.image(item.asset,
        width: item.kind == MapItemKind.deco ? _decoWidth : _spriteWidth);
    if (item.kind == MapItemKind.city) _paintCityShade(canvas, item);
    if (image != null) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        item.rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    if (item.city?['shielded'] == true) _paintShield(canvas, item);
  }

  /// A soft patch of shade under a castle, so it lifts off the ground it stands on.
  void _paintCityShade(Canvas canvas, MapSceneItem item) {
    canvas.drawOval(
      Rect.fromCenter(
        center: item.ground,
        width: item.rect.width * 1.05,
        height: item.rect.height * 0.42,
      ),
      Paint()
        ..color = const Color(0x59000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }

  void _paintArmy(
      Canvas canvas, MarchInfo march, MarchMotion motion, Rect world) {
    final at = motion.position;
    // Feet on the road.
    const to = Rect.fromLTWH(
      -marchSpriteSize / 2,
      -marchSpriteSize * .9,
      marchSpriteSize,
      marchSpriteSize,
    );
    if (!to.shift(at).overlaps(world)) return;
    final (:asset, :flip) = marchSprite(march, motion);
    final strip = art.image(asset, width: _stripWidth);
    if (strip == null) return;
    final cell = strip.width / 4;
    final frame = reducedMotion ? 0 : (clock?.frame ?? 0) % 4;
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    if (flip) canvas.scale(-1, 1);
    canvas
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 46, height: 16),
        Paint()..color = const Color(0x59000000),
      )
      ..drawImageRect(
        strip,
        Rect.fromLTWH(cell * frame, 0, cell, strip.height.toDouble()),
        to,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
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
    // The mountain ground is the busiest texture on the map, and the castles standing
    // on it were getting lost in it: a soft veil calms it without erasing it.
    final calm = Path();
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
        if (region == 'mountains') {
          calm.addPolygon(_diamond(from, to, y, y), true);
        }
        from = to + 1;
      }
    }
    others.forEach((region, path) => canvas.drawPath(
          path,
          _groundPaint(region)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
        ));
    if (calm.getBounds().overlaps(world)) {
      canvas.drawPath(
        calm,
        Paint()
          ..color = const Color(0x4A49522F)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }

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

  double get _labelSize => (18 * scale).clamp(10.0, 14.0);

  /// Level under a target; name and palace level under a city, coloured by whose it is.
  void _paintLabel(Canvas canvas, Size size, Rect world, MapSceneItem item) {
    final city = item.kind == MapItemKind.city;
    final color = switch (item.kind) {
      MapItemKind.enemy => _enemy,
      MapItemKind.city when item.isMine => _mine,
      MapItemKind.city when item.isAlly => _ally,
      MapItemKind.city => _other,
      _ => _resource,
    };
    final level = art.label(
      city ? '· ${item.city?['palace_level'] ?? 1}' : '${item.level}',
      _labelSize,
      Colors.white,
    );
    final name = city
        ? art.label('${item.city?['name'] ?? ''}', _labelSize, Colors.white)
        : null;
    final gap = name == null ? 0.0 : 4.0;
    final text = level.width + gap + (name?.width ?? 0);
    final box = Rect.fromCenter(
      center: size.center(Offset.zero) +
          (item.ground + Offset(0, item.rect.height * .25) - world.center) *
              scale +
          Offset(0, level.height / 2),
      width: math.max(text + 12, level.height + 8),
      height: level.height + 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(5)),
      Paint()..color = color,
    );
    // Right to left: the name first, its level after it.
    final top = box.top + 2;
    final right = box.center.dx + text / 2;
    name?.paint(canvas, Offset(right - name.width, top));
    level.paint(canvas, Offset(box.center.dx - text / 2, top));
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
      (clock == null && marches.isNotEmpty && old.now != now);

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
