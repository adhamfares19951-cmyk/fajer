import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

/// `enemy_key` values as the server sends them, with the picture of each.
const _enemies = {
  'bandits': 'assets/map/tile_bandit_camp.webp',
  'mountain_raiders': 'assets/map/enemy_murabitun.webp',
  'border_riders': 'assets/map/enemy_muwahhidun.webp',
  'forest_bandits': 'assets/map/enemy_thughur_archers.webp',
  'coastal_pirates': 'assets/map/enemy_fleet.webp',
  'rebel_fortresses': 'assets/map/enemy_caliphs_guard.webp',
  'ruins_exploration': 'assets/map/enemy_zahra_builders.webp',
  'caravan_events': 'assets/map/enemy_cordoba_scholars.webp',
};

void main() {
  testWidgets('the map draws the region, the nodes and every enemy',
      (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: CityState(
            city: City.fromJson({
          'id': 1,
          'name': 'قرطبة',
          'x': 250,
          'y': 250,
          'palace_level': 2,
          'power': 70,
          'kingdom': {'id': 1, 'name': 'قرطبة', 'timezone': 'Asia/Riyadh'},
          'resources': const [],
          'buildings': const [
            {
              'id': 1,
              'type': 'barracks',
              'plot': null,
              'level': 3,
              'max_level': 25,
              'production_per_hour': 0
            },
          ],
          'plots': const [],
          'catalog': const [
            {
              'type': 'forge',
              'max_level': 25,
              'unlock_palace': 6,
              'on_plot': false,
              'build_cost': {'wheat': 1},
              'build_seconds': 60,
            },
          ],
          'server_time': '2026-12-22T10:00:00+00:00',
        })));
    Map<String, dynamic> tile(int i, String type, Map<String, dynamic> data,
            [Map<String, dynamic>? city]) =>
        {
          'id': i,
          'x': 248 + i % 5,
          'y': 247 + i ~/ 5,
          'type': type,
          'level': 1 + i % 6,
          'data': data,
          'city': city,
        };
    var i = 0;
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => {
              'region': 'coasts',
              'radius': 6,
              'center_x': 250,
              'center_y': 250,
              'tiles': [
                for (final key in _enemies.keys)
                  tile(i++, 'enemy', {'enemy_key': key}),
                for (final key in ['wheat', 'wood', 'stone', 'dinar'])
                  tile(i++, 'resource', {'resource': key}),
                tile(i++, 'city', {},
                    {'name': 'قرطبة', 'is_mine': true, 'shielded': true}),
              ],
            });

    await tester.pumpWidget(MaterialApp(
      home: BlocProvider<CityCubit>.value(
          value: cubit, child: const WorldMapScreen()),
    ));
    await tester.pumpAndSettle();

    Finder art(String path) => find
        .byWidgetPredicate((w) => w is GameAssetImage && w.assetPath == path);

    expect(tester.takeException(), isNull);
    expect(art(GameAssetImage.mapRegion('coasts')), findsOneWidget);
    for (final path in [
      ..._enemies.values,
      for (final key in ['wheat', 'wood', 'stone', 'dinar', 'city_castle'])
        GameAssetImage.mapTile(key),
    ]) {
      expect(art(path), findsOneWidget, reason: path);
      expect(tester.getSize(art(path)).height, greaterThan(40), reason: path);
    }
  });
}
