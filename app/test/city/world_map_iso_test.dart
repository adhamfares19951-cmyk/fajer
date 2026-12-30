import 'package:fajr_andalus/features/city/view/world_map_iso.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WorldMapIso gridToIso and isoToGrid are exact inverses (2:1 diamond)', () {
    final p = WorldMapIso.gridToIso(12, 7, scale: 1.5);
    expect(p, const Offset(5 * 64.0 * 1.5, 19 * 32.0 * 1.5));

    final back = WorldMapIso.isoToGrid(p, scale: 1.5);
    expect(back.dx, closeTo(12, 1e-9));
    expect(back.dy, closeTo(7, 1e-9));
  });

  test('WorldMapIso selects region ground, castle tiers, and deterministic decorations', () {
    expect(WorldMapIso.groundAsset('cordoba'), 'assets/map/ground_cordoba.webp');
    expect(WorldMapIso.groundAsset('coasts'), 'assets/map/ground_coasts.webp');
    expect(WorldMapIso.groundAsset('mountains'), 'assets/map/ground_mountains.webp');
    expect(WorldMapIso.groundAsset('plains'), 'assets/map/ground_plains.webp');

    expect(WorldMapIso.castleAsset(1), 'assets/map_iso/map_castle_1.webp');
    expect(WorldMapIso.castleAsset(8), 'assets/map_iso/map_castle_2.webp');
    expect(WorldMapIso.castleAsset(16), 'assets/map_iso/map_castle_3.webp');

    final a = WorldMapIso.decoAsset(10, 20, 'plains');
    final b = WorldMapIso.decoAsset(10, 20, 'plains');
    expect(a, b);
  });

  test('WorldMapIso sorts tiles back-to-front by (x + y)', () {
    final sorted = WorldMapIso.sortByDepth(
      const [(3, 3), (1, 1), (2, 1), (1, 2)],
      xOf: (p) => p.$1,
      yOf: (p) => p.$2,
    );
    expect(sorted, const [(1, 1), (1, 2), (2, 1), (3, 3)]);
  });
}
