import 'dart:ui' as ui;

import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  const ar = AppStrings(Locale('ar'));

  test('MarchPreview parses attack_pve power and difficulty fields', () {
    final pve = MarchPreview.fromJson({
      'travel_seconds': 24,
      'load': 500,
      'slots': {'used': 0, 'max': 2},
      'your_power': 600,
      'recommended_power': 400,
      'difficulty': 'easy',
    });
    expect(pve.yourPower, 600);
    expect(pve.recommendedPower, 400);
    expect(pve.difficulty, 'easy');

    final gather = MarchPreview.fromJson({
      'travel_seconds': 20,
      'load': 1000,
      'slots': {'used': 1, 'max': 2},
    });
    expect(gather.yourPower, isNull);
    expect(gather.recommendedPower, isNull);
    expect(gather.difficulty, isNull);
  });

  test('WorldMapPainter paints marching and returning march lines cleanly', () {
    final marches = [
      MarchInfo(
        id: 1,
        purpose: 'attack_pve',
        status: 'marching',
        fromX: 200,
        fromY: 200,
        toX: 205,
        toY: 202,
        departsAt: testNow,
        arrivesAt: testNow.add(const Duration(seconds: 40)),
        canRecall: true,
      ),
      MarchInfo(
        id: 2,
        purpose: 'gather',
        status: 'returning',
        fromX: 200,
        fromY: 200,
        toX: 196,
        toY: 203,
        departsAt: testNow.subtract(const Duration(seconds: 50)),
        arrivesAt: testNow.subtract(const Duration(seconds: 10)),
        returnsAt: testNow.add(const Duration(seconds: 30)),
      ),
    ];

    final painter = WorldMapPainter(
      art: MapArtCache(),
      scene: const [],
      cameraX: 200,
      cameraY: 200,
      scale: 0.7,
      mapSize: 500,
      selected: null,
      marches: marches,
      now: testNow.add(const Duration(seconds: 10)),
      describe: (_) => '',
      onSelect: (_) {},
    );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, const Size(400, 600));
    final picture = recorder.endRecording();
    picture.dispose();
  });

  testWidgets('WorldMapScreen search jumps to closest result and cycles Next', (tester) async {
    phone(tester);
    final city = testCity();
    final cubit = mockCity(city);
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => {
              'map_size': 500,
              'radius': 6,
              'region': 'plains',
              'tiles': const <Map<String, dynamic>>[],
            });
    when(() => cubit.searchMap(
          type: any(named: 'type'),
          level: any(named: 'level'),
          resource: any(named: 'resource'),
        )).thenAnswer((_) async => const [
          MapSearchResult(x: 204, y: 200, level: 1, subtype: 'bandits'),
          MapSearchResult(x: 210, y: 205, level: 1, subtype: 'bandits'),
        ]);

    await tester.pumpWidget(arabicApp(const WorldMapScreen(), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text(ar.get('map_search_short')));
    await tester.pump();
    await tester.tap(find.text(ar.mapSearchGo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    verify(() => cubit.fetchMapChunk(x: 204, y: 200)).called(greaterThanOrEqualTo(1));
    expect(find.textContaining(ar.mapSearchNext), findsOneWidget);

    await tester.tap(find.textContaining(ar.mapSearchNext));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    verify(() => cubit.fetchMapChunk(x: 210, y: 205)).called(greaterThanOrEqualTo(1));
  });

  testWidgets('WorldMapScreen favorites sheet saves, jumps, deletes, and shows full notice', (tester) async {
    phone(tester);
    final city = testCity();
    final cubit = mockCity(city);
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => {
              'map_size': 500,
              'radius': 6,
              'region': 'plains',
              'tiles': const <Map<String, dynamic>>[],
            });
    when(() => cubit.fetchFavorites()).thenAnswer((_) async => const [
          MapFavoriteItem(id: 5, x: 180, y: 190, label: 'منجم ذهب'),
        ]);
    when(() => cubit.addFavorite(
          x: any(named: 'x'),
          y: any(named: 'y'),
          label: any(named: 'label'),
        )).thenAnswer((_) async => (items: null, errorCode: 'favorites_full'));
    when(() => cubit.deleteFavorite(5)).thenAnswer((_) async => const []);

    await tester.pumpWidget(arabicApp(const WorldMapScreen(), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text(ar.mapFavorites));
    await tester.pumpAndSettle();

    expect(find.text('منجم ذهب'), findsOneWidget);

    // Trigger favorites_full message.
    await tester.tap(find.textContaining(ar.mapFavoriteSaveHere));
    await tester.pump();
    expect(find.text(ar.mapFavoriteFull), findsOneWidget);

    // Delete favorite.
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pump();
    verify(() => cubit.deleteFavorite(5)).called(1);
    expect(find.text(ar.mapFavoriteEmpty), findsOneWidget);
  });
}
