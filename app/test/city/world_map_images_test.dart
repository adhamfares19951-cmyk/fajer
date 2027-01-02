import 'dart:io';

import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/guide_spotlight.dart';
import 'package:fajr_andalus/features/city/view/world_map_iso.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

/// `enemy_key` values as the server sends them, with the picture of each.
const _enemies = {
  'bandits': 'assets/map_iso/map_bandit_camp.webp',
  'mountain_raiders': 'assets/map/enemy_murabitun.webp',
  'border_riders': 'assets/map/enemy_muwahhidun.webp',
  'forest_bandits': 'assets/map/enemy_thughur_archers.webp',
  'coastal_pirates': 'assets/map_iso/map_corsair_cove.webp',
  'rebel_fortresses': 'assets/map_iso/map_mountain_fort.webp',
  'ruins_exploration': 'assets/map_iso/map_ruins.webp',
  'caravan_events': 'assets/map_iso/map_caravan.webp',
};

Map<String, dynamic> _tile(int x, int y, String type,
        {Map<String, dynamic> data = const {},
        Map<String, dynamic>? city,
        int level = 3}) =>
    {
      'id': x * 1000 + y,
      'x': x,
      'y': y,
      'type': type,
      'level': level,
      'remaining': 2000,
      'data': data,
      'city': city,
    };

Map<String, dynamic> _city(int id, String name, int palace,
        {bool mine = false}) =>
    {
      'id': id,
      'name': name,
      'palace_level': palace,
      'power': 900,
      'is_mine': mine,
      'shielded': false,
    };

Future<MockCityCubit> _open(
  WidgetTester tester,
  List<Map<String, dynamic>> tiles, {
  Map<String, dynamic> city = const {},
}) async {
  phone(tester);
  final cubit = mockCity(testCity({'x': 250, 'y': 250, ...city}));
  when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
      .thenAnswer((inv) async {
    final x = inv.namedArguments[#x] as int;
    final y = inv.namedArguments[#y] as int;
    return {
      'map_size': 500,
      'region': 'cordoba',
      'radius': 6,
      'center_x': x,
      'center_y': y,
      'tiles': [
        for (final t in tiles)
          if (((t['x'] as int) - x).abs() <= 6 &&
              ((t['y'] as int) - y).abs() <= 6)
            t,
      ],
    };
  });
  await tester.pumpWidget(arabicApp(
    BlocProvider<CityCubit>.value(value: cubit, child: const WorldMapScreen()),
  ));
  // The guide's arrow never stops moving, so there is nothing to settle.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return cubit;
}

Future<void> _tapTile(WidgetTester tester, int x, int y) async {
  final canvas = tester.getRect(find.byKey(const Key('world_map_canvas')));
  await tester.tapAt(canvas.topLeft +
      WorldMapViewport.toScreen(
        x: x.toDouble(),
        y: y.toDouble(),
        viewport: canvas.size,
        cameraX: 250,
        cameraY: 250,
        scale: WorldMapViewport.startScale,
      ));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  test('every target has its picture, and castles grow with the palace', () {
    for (final MapEntry(:key, :value) in _enemies.entries) {
      final item =
          MapSceneItem.forTile(_tile(1, 1, 'enemy', data: {'enemy_key': key}));
      expect(item.asset, value);
      expect(File(value).existsSync(), isTrue);
      expect(item.kind, MapItemKind.enemy);
    }
    for (final res in ['wheat', 'wood', 'stone', 'dinar', 'iron']) {
      final item = MapSceneItem.forTile(
          _tile(1, 1, 'resource', data: {'resource': res}));
      expect(item.asset, 'assets/map_iso/map_$res.webp');
      expect(File(item.asset).existsSync(), isTrue);
    }
    for (final (palace, castle) in [(1, 1), (7, 1), (8, 2), (16, 3)]) {
      final item = MapSceneItem.forTile(
          _tile(1, 1, 'city', city: _city(2, 'أ', palace)));
      expect(item.asset, 'assets/map_iso/map_castle_$castle.webp');
      expect(File(item.asset).existsSync(), isTrue);
    }
    for (final region in ['plains', 'mountains', 'coasts', 'cordoba']) {
      expect(File(WorldMapIso.groundAsset(region)).existsSync(), isTrue);
    }
  });

  test('mountain landmarks stay near one per screenful and both pieces show', () {
    var mountains = 0;
    var landmarks = 0;
    final seen = <String>{};
    for (var y = 0; y < 500; y++) {
      for (var x = 0; x < 500; x++) {
        if (WorldMapViewport.regionAt(x, y, 500) != 'mountains') continue;
        mountains++;
        final asset = WorldMapIso.decoAsset(x, y, 'mountains');
        if (asset == null) continue;
        if (asset.endsWith('deco_mountain.webp') ||
            asset.endsWith('deco_rocks.webp')) {
          landmarks++;
          seen.add(asset);
        }
      }
    }
    final ratio = landmarks / mountains;
    // A 360x560 view at startScale 0.62 shows about 140 tiles: 0.7%..1.3% of them is
    // roughly one landmark per screen, never a field of them.
    expect(ratio, inInclusiveRange(0.007, 0.013));
    expect(seen.length, 2, reason: 'both landmark pieces must appear: $seen');
  });

  test('the scene goes back to front and scenery keeps clear of targets', () {
    final tiles = {
      (20, 20): _tile(20, 20, 'enemy'),
      (24, 22): _tile(24, 22, 'resource'),
    };
    List<MapSceneItem> build() => buildMapScene(
          bounds: (minX: 10, maxX: 34, minY: 10, maxY: 34),
          tileAt: (x, y) => tiles[(x, y)],
          mapSize: 500,
        );
    final scene = build();
    final depths = [for (final i in scene) i.x + i.y];
    expect(depths, [...depths]..sort());

    final deco = scene.where((i) => i.kind == MapItemKind.deco).toList();
    expect(deco.length, inInclusiveRange(35, 130));
    for (final d in deco) {
      expect(File(d.asset).existsSync(), isTrue, reason: d.asset);
      for (final (x, y) in tiles.keys) {
        expect((d.x - x).abs() > 1 || (d.y - y).abs() > 1, isTrue);
      }
    }
    // Same seed, same scenery.
    expect([for (final i in build()) (i.x, i.y, i.asset)],
        [for (final i in scene) (i.x, i.y, i.asset)]);
    // The server leaves two tiles between targets, and none reaches into the next.
    expect(MapSceneItem.targetSize, lessThanOrEqualTo(WorldMapIso.tileWidth));
  });

  testWidgets(
      'tapping a target opens its round buttons, empty ground closes them',
      (tester) async {
    await _open(tester, [
      _tile(250, 250, 'city', city: _city(1, 'قرطبة', 5, mine: true)),
      _tile(252, 250, 'enemy', data: {'enemy_key': 'bandits'}),
      _tile(248, 250, 'resource', data: {'resource': 'wheat'}),
      _tile(250, 246, 'city', city: _city(9, 'طليطلة', 9)),
    ]);
    expect(find.text(ar.get('map_attack')), findsNothing);

    await _tapTile(tester, 252, 250);
    expect(find.text(ar.get('map_attack')), findsOneWidget);
    expect(find.textContaining(ar.enemyName('bandits')), findsOneWidget);

    await _tapTile(tester, 248, 250);
    expect(find.text(ar.get('map_gather')), findsOneWidget);
    expect(find.text(ar.get('map_attack')), findsNothing);

    await _tapTile(tester, 250, 246);
    expect(find.text(ar.scout), findsOneWidget);
    expect(find.text(ar.get('map_attack')), findsOneWidget);
    expect(find.text(ar.blockPlayer), findsOneWidget);

    await _tapTile(tester, 254, 254);
    expect(find.text(ar.scout), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the guide points at the camp, then at attack, then at send',
      (tester) async {
    await _open(
      tester,
      [
        _tile(252, 250, 'enemy', data: {'enemy_key': 'bandits'}, level: 1),
        _tile(247, 250, 'enemy', data: {'enemy_key': 'bandits'}, level: 4),
      ],
      city: {
        'tutorial': {
          'active': true,
          'current_step': {
            'key': 'bandit',
            'target_hint': 'map',
            'ready': false,
          },
        },
        'troops': [
          {'type': 'infantry', 'tier': 1, 'count': 40, 'wounded': 0},
        ],
      },
    );
    final arrow = find.byKey(const Key('guide_map_arrow'));
    expect(arrow, findsOneWidget);

    await tester.tap(arrow);
    await tester.pump(const Duration(milliseconds: 400));
    expect(arrow, findsNothing);
    expect(find.textContaining('${ar.level}\u00A01'), findsOneWidget);
    final attack = find.text(ar.get('map_attack'));
    expect(
      find.ancestor(of: attack, matching: find.byType(GuideSpotlight)),
      findsOneWidget,
    );
    expect(find.byKey(const Key('guide_spotlight_active')), findsOneWidget);

    await tester.tap(attack);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('march_send')), findsOneWidget);
    // The march is a screen of its own now, so the lit button under it is gone.
    expect(find.byKey(const Key('guide_spotlight_active')), findsOneWidget);
  });
}
