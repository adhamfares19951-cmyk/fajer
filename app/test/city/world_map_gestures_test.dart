import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

void main() {
  test('WorldMapViewport computes visible bounds and chunk centers cleanly', () {
    final bounds = WorldMapViewport.visibleBounds(
      viewport: const Size(400, 800),
      cameraX: 250,
      cameraY: 250,
      scale: 1.0,
      mapSize: 500,
      padTiles: 0,
    );
    expect(bounds.minX, inInclusiveRange(245, 248));
    expect(bounds.maxX, inInclusiveRange(252, 255));
    expect(bounds.minY, inInclusiveRange(242, 245));
    expect(bounds.maxY, inInclusiveRange(255, 258));

    final centers = WorldMapViewport.chunkCentersFor(
      minX: bounds.minX,
      maxX: bounds.maxX,
      minY: bounds.minY,
      maxY: bounds.maxY,
      radius: 6,
      mapSize: 500,
    );
    expect(centers, isNotEmpty);
    expect(centers.length, lessThanOrEqualTo(4));
    for (final (cx, cy) in centers) {
      expect(cx, inInclusiveRange(6, 493));
      expect(cy, inInclusiveRange(6, 493));
    }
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
    expect(find.text('X 250 · Y 250'), findsOneWidget);

    // Free finger drag moves camera and triggers loading visible region.
    await tester.drag(find.byKey(const Key('world_map_canvas')), const Offset(-320, -256));
    await tester.pumpAndSettle();
    expect(find.text('X 250 · Y 250'), findsNothing);

    // Coordinate jump dialog rejects out-of-range coordinates and jumps to valid ones.
    await tester.tap(find.text(ar.mapJumpCoords));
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
    expect(find.text('X 100 · Y 80'), findsOneWidget);
    expect(requested, contains((100, 80)));

    // "My City" button returns to (250, 250).
    await tester.tap(find.textContaining(ar.mapMyCity));
    await tester.pumpAndSettle();
    expect(find.text('X 250 · Y 250'), findsOneWidget);
  });
}
