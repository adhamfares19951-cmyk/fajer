import 'dart:ui';

import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CityLayout v2 uses 2896x4344 world with outskirts offset y+543, exact slots, reserved plot, and badge-only wall', () {
    const oy = CityLayout.outskirtsOffsetY;
    expect(oy, 543.0);
    expect(CityLayout.world, const Size(2896, 4344));
    expect(CityLayout.groundTopWorld, 1086.0);
    expect(CityLayout.groundHeightWorld, 2172.0);
    expect(CityLayout.slots.length, 23); // 13 buildings + 1 reserved + 9 plots

    final palace = CityLayout.slots.firstWhere((s) => s.type == 'palace');
    expect(palace.center, const Offset(725 * 2, (143 + oy + 270 * .25) * 2));
    expect(palace.width, 540);
    expect(palace.badgeOnly, isFalse);

    final wall = CityLayout.slots.firstWhere((s) => s.type == 'wall');
    expect(wall.center, const Offset(722 * 2, (690 + oy + 120 * .25) * 2));
    expect(wall.width, 240);
    expect(wall.badgeOnly, isTrue);
    expect(wall.isReserved, isFalse);

    final reserved = CityLayout.slots.where((s) => s.isReserved).toList();
    expect(reserved.length, 1);
    expect(reserved.first.center, const Offset(817 * 2, (594 + oy + 118 * .25) * 2));
    expect(reserved.first.width, 236);
    expect(reserved.first.badgeOnly, isTrue);

    final plots = CityLayout.slots.where((s) => s.isPlot).toList();
    expect(plots.length, 9);
    expect(plots.firstWhere((p) => p.plot == 1).center,
        const Offset(288 * 2, (796 + oy + 150 * .25) * 2));
    expect(plots.firstWhere((p) => p.plot == 8).center,
        const Offset(1195 * 2, (885 + oy + 160 * .25) * 2));
    final plot9 = plots.firstWhere((p) => p.plot == 9);
    expect(plot9.center, const Offset(1240 * 2, (1010 + oy + 130 * .25) * 2));
    expect(plot9.width, 260);

    // Back-to-front ordering by (y + w*.25) == center.dy.
    for (var i = 1; i < CityLayout.byDepth.length; i++) {
      expect(
        CityLayout.byDepth[i].center.dy,
        greaterThanOrEqualTo(CityLayout.byDepth[i - 1].center.dy),
      );
    }
  });
}
