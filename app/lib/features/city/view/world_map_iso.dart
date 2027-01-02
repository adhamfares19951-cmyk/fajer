import 'dart:ui';

import '../../../core/art/game_art.dart';

/// Pure isometric (2:1 diamond) helpers and asset selectors for World Map v2.
class WorldMapIso {
  const WorldMapIso._();

  static const double tileWidth = 128.0;
  static const double tileHeight = 64.0; // exact 2:1 isometric diamond ratio

  /// Projects integer/fractional map coordinates `(x, y)` into 2:1 isometric space.
  static Offset gridToIso(double x, double y, {double scale = 1.0}) {
    final hw = (tileWidth / 2) * scale;
    final hh = (tileHeight / 2) * scale;
    return Offset((x - y) * hw, (x + y) * hh);
  }

  /// Inverse of [gridToIso] to convert local touch offsets back to map coordinates.
  static Offset isoToGrid(Offset iso, {double scale = 1.0}) {
    final hw = (tileWidth / 2) * scale;
    final hh = (tileHeight / 2) * scale;
    final x = (iso.dx / hw + iso.dy / hh) / 2;
    final y = (iso.dy / hh - iso.dx / hw) / 2;
    return Offset(x, y);
  }

  /// Seamless repeating ground texture for the given Andalusian region.
  static String groundAsset(String region) => switch (region) {
        'coasts' => 'assets/map/ground_coasts.webp',
        'mountains' => 'assets/map/ground_mountains.webp',
        'cordoba' => 'assets/map/ground_cordoba.webp',
        _ => 'assets/map/ground_plains.webp',
      };

  /// Player castle artwork based on palace level (three sizes).
  static String castleAsset(int palaceLevel) => GameArt.mapCastle(palaceLevel);

  /// Deterministic seeded decoration for empty tiles, themed by region.
  /// Returns `null` when the tile should remain open ground.
  static String? decoAsset(int x, int y, String region) {
    // Fixed seed, so every phone draws the same scenery (`String.hashCode` is not stable).
    var h = (x * 374761 + y * 668265 + 20711) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 12741) & 0x7fffffff;
    h ^= h >> 16;

    // The two tallest pieces belong to the mountains, but only as landmarks: about one
    // per screenful, and buildMapScene keeps every piece of scenery away from a target,
    // so none of them can stand on a castle or hide it.
    if (region == 'mountains') {
      final landmark = (h >> 20) % 100;
      // About one landmark per screenful: a 360x560 view at startScale shows roughly
      // 140 tiles, so 1% of the mountain tiles is a little over one per screen.
      if (landmark < 1) {
        // The piece comes from a different bit: with a one-in-a-hundred roll, testing
        // the roll itself for the piece would always pick the same one.
        return ((h >> 8) & 1) == 0
            ? 'assets/map_iso/deco_mountain.webp'
            : 'assets/map_iso/deco_rocks.webp';
      }
    }

    // Pictures are wider than a tile: ~13% of empty tiles is enough scenery.
    // The mountains are the busiest ground on the map, and the castles standing on
    // them were drowning in it: they get less scenery, and none of the two tallest
    // pieces. Not too little either: `world_map_images_test` guards the floor, so the
    // map never reads empty.
    final density = region == 'mountains' ? 8 : 13;
    if ((h % 100) >= density) return null;

    final pool = switch (region) {
      'mountains' => const [
          'assets/map_iso/deco_pines.webp',
          'assets/map_iso/deco_hill.webp',
        ],
      'coasts' => const [
          'assets/map_iso/deco_palms.webp',
          'assets/map_iso/deco_bushes.webp',
          'assets/map_iso/deco_rocks.webp',
          'assets/map_iso/deco_ruins.webp',
        ],
      'cordoba' => const [
          'assets/map_iso/deco_olives.webp',
          'assets/map_iso/deco_ruins.webp',
          'assets/map_iso/deco_bushes.webp',
          'assets/map_iso/deco_hill.webp',
        ],
      _ => const [
          'assets/map_iso/deco_olives.webp',
          'assets/map_iso/deco_bushes.webp',
          'assets/map_iso/deco_hill.webp',
          'assets/map_iso/deco_rocks.webp',
        ],
    };

    return pool[(h >> 8) % pool.length];
  }

  /// Sorts map coordinates back-to-front so nearer objects overlap farther ones cleanly.
  static List<T> sortByDepth<T>(
    Iterable<T> items, {
    required int Function(T) xOf,
    required int Function(T) yOf,
  }) {
    final list = items.toList();
    list.sort((a, b) {
      final da = xOf(a) + yOf(a);
      final db = xOf(b) + yOf(b);
      if (da != db) return da.compareTo(db);
      return xOf(a).compareTo(xOf(b));
    });
    return list;
  }
}
