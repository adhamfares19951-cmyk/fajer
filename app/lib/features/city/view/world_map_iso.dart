import 'dart:ui';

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

  /// Player castle artwork based on palace level (`castle_1`, `castle_2`, `castle_3`).
  static String castleAsset(int palaceLevel) {
    if (palaceLevel >= 16) return 'assets/map/castle_3.webp';
    if (palaceLevel >= 8) return 'assets/map/castle_2.webp';
    return 'assets/map/castle_1.webp';
  }

  /// Deterministic seeded decoration for empty tiles, themed by region.
  /// Returns `null` when the tile should remain open ground.
  static String? decoAsset(int x, int y, String region) {
    // Fixed seed, so every phone draws the same scenery (`String.hashCode` is not stable).
    var h = (x * 374761 + y * 668265 + 20711) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 12741) & 0x7fffffff;
    h ^= h >> 16;

    // Pictures are wider than a tile: ~13% of empty tiles is enough scenery.
    if ((h % 100) >= 13) return null;

    final pool = switch (region) {
      'mountains' => const [
          'assets/map/deco_mountain.webp',
          'assets/map/deco_pine_trees.webp',
          'assets/map/deco_rocks.webp',
          'assets/map/deco_hill.webp',
        ],
      'coasts' => const [
          'assets/map/deco_palms.webp',
          'assets/map/deco_bushes.webp',
          'assets/map/deco_rocks.webp',
          'assets/map/deco_ruins.webp',
        ],
      'cordoba' => const [
          'assets/map/deco_olive_trees.webp',
          'assets/map/deco_ruins.webp',
          'assets/map/deco_bushes.webp',
          'assets/map/deco_hill.webp',
        ],
      _ => const [
          'assets/map/deco_olive_trees.webp',
          'assets/map/deco_bushes.webp',
          'assets/map/deco_hill.webp',
          'assets/map/deco_rocks.webp',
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
