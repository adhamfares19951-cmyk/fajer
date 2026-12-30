import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/world_map_iso.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

void main() {
  test('chunks cover every tile on screen at any zoom', () {
    for (final scale in [WorldMapViewport.minScale, 1.0]) {
      final world = WorldMapViewport.worldRect(
        viewport: const Size(400, 800),
        cameraX: 250,
        cameraY: 250,
        scale: scale,
      );
      final bounds = WorldMapViewport.tilesCovering(world, 500);
      final centers = WorldMapViewport.chunkCentersFor(
        world: world,
        radius: 6,
        mapSize: 500,
      );
      expect(centers.length, lessThanOrEqualTo(14));
      for (var y = bounds.minY; y <= bounds.maxY; y++) {
        for (var x = bounds.minX; x <= bounds.maxX; x++) {
          if (!world.contains(
              WorldMapIso.gridToIso(x.toDouble(), y.toDouble()))) {
            continue;
          }
          expect(
            centers.any((c) => (x - c.$1).abs() <= 6 && (y - c.$2).abs() <= 6),
            isTrue,
            reason: '$x,$y at $scale',
          );
        }
      }
    }
  });

  test('a screen point and its map tile convert both ways', () {
    const view = Size(400, 800);
    final point = WorldMapViewport.toScreen(
        x: 12, y: 7, viewport: view, cameraX: 10, cameraY: 9, scale: 0.7);
    final grid = WorldMapViewport.toGrid(
        point: point, viewport: view, cameraX: 10, cameraY: 9, scale: 0.7);
    expect(grid.dx, closeTo(12, 1e-6));
    expect(grid.dy, closeTo(7, 1e-6));
  });

  testWidgets('WorldMap supports free drag, coordinate jump, My City return, and removes arrow pad',
      (tester) async {
    phone(tester);
    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: CityState(city: testCity({'x': 250, 'y': 250}), now: testNow));

    final requested = <(int, int)>[];
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((inv) async {
      final x = (inv.namedArguments[#x] as int?) ?? 250;
      final y = (inv.namedArguments[#y] as int?) ?? 250;
      requested.add((x, y));
      return {
        'map_size': 500,
        'region': WorldMapViewport.regionAt(x, y, 500),
        'radius': 6,
        'center_x': x,
        'center_y': y,
        'tiles': [
          {
            'id': x * 1000 + y,
            'x': x,
            'y': y,
            'type': 'resource',
            'level': 2,
            'remaining': 2000,
            'data': {'resource': 'wheat'},
            'city': null,
          },
        ],
      };
    });

    await tester.pumpWidget(arabicApp(
      BlocProvider<CityCubit>.value(
        value: cubit,
        child: const WorldMapScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    // No directional arrow pad anymore.
    expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
    expect(find.textContaining(AppStrings.coords(250, 250)), findsOneWidget);

    // Free finger drag moves camera and triggers loading visible region.
    await tester.drag(find.byKey(const Key('world_map_canvas')), const Offset(-320, -256));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.coords(250, 250)), findsNothing);

    // Coordinate jump dialog rejects out-of-range coordinates and jumps to valid ones.
    await tester.tap(find.byKey(const Key('map_coords')));
    await tester.pumpAndSettle();
    expect(find.text(ar.mapJumpTitle), findsOneWidget);

    await tester.enterText(find.byKey(const Key('map_coord_x')), '999');
    await tester.enterText(find.byKey(const Key('map_coord_y')), '120');
    await tester.tap(find.text(ar.mapJumpGo));
    await tester.pumpAndSettle();
    expect(find.text(ar.mapJumpInvalid(499)), findsOneWidget);

    await tester.enterText(find.byKey(const Key('map_coord_x')), '100');
    await tester.enterText(find.byKey(const Key('map_coord_y')), '80');
    await tester.tap(find.text(ar.mapJumpGo));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.coords(100, 80)), findsOneWidget);
    expect(requested, contains((100, 80)));

    // The arrow at the edge returns to (250, 250).
    await tester.tap(find.byKey(const Key('map_home_arrow')));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.coords(250, 250)), findsOneWidget);
  });
}
