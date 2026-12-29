import 'dart:io';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/pets_hunt_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

const _pets = [
  'saker_falcon',
  'arabian_horse',
  'saluki',
  'andalusian_lynx',
  'desert_eagle',
];
const _animals = ['hare', 'partridge', 'gazelle', 'boar', 'white_oryx'];

void main() {
  late _MockCityCubit cubit;

  setUp(() {
    cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: const CityState());
    when(cubit.fetchPets).thenAnswer((_) async => {
          'unlocked': true,
          'hunt': {'arrows_remaining': 20, 'daily_arrows': 20},
          'pets': [
            for (final key in _pets)
              {'key': key, 'unlocked': true, 'stat': 'march_speed'},
          ],
        });
  });

  Future<void> open(WidgetTester tester, PetsHuntTab tab) async {
    tester.view.physicalSize = const Size(400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider<CityCubit>.value(
          value: cubit, child: PetsHuntScreen(initialTab: tab)),
    ));
    await tester.pumpAndSettle();
  }

  Finder art(String path) => find.byWidgetPredicate(
      (w) => w is GameAssetImage && w.assetPath == path);

  test('every pet and hunt picture is in the app', () {
    final paths = [
      for (final key in _pets) GameArt.pet(key),
      for (final key in [..._animals, 'hunt_valley_bg'])
        GameArt.hunt(key),
    ];
    for (final path in paths) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  testWidgets('each pet card shows its picture', (tester) async {
    await open(tester, PetsHuntTab.pets);
    for (final key in _pets) {
      expect(art(GameArt.pet(key)), findsOneWidget, reason: key);
    }
    expect(find.byIcon(Icons.lock), findsNothing);
  });

  testWidgets('a locked pet is faded and carries a lock', (tester) async {
    when(cubit.fetchPets).thenAnswer((_) async => {
          'unlocked': true,
          'pets': [
            {'key': 'saker_falcon', 'unlocked': true, 'stat': 'march_speed'},
            {'key': 'saluki', 'unlocked': false, 'stat': 'march_speed'},
          ],
        });
    await open(tester, PetsHuntTab.pets);

    Finder fadeOver(String key) => find.ancestor(
        of: art(GameArt.pet(key)),
        matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity < .5));
    expect(find.byIcon(Icons.lock), findsOneWidget);
    expect(fadeOver('saluki'), findsOneWidget);
    expect(fadeOver('saker_falcon'), findsNothing);
  });

  testWidgets('the hunt draws the valley and the animal, and a tap hits it',
      (tester) async {
    when(cubit.startHunt).thenAnswer((_) async => {
          'run_id': 1,
          'targets': [
            for (var i = 0; i < 2; i++)
              {
                'index': i,
                'animal': 'white_oryx',
                'appear_ms': i * 600000,
                'duration_ms': 600000,
                'lane': 0,
                'rare': true,
              },
          ],
        });
    await open(tester, PetsHuntTab.hunt);
    await tester.tap(find.textContaining('20/20)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(art(GameArt.hunt('hunt_valley_bg')), findsOneWidget);
    final oryx = art(GameArt.hunt('white_oryx'));
    expect(oryx, findsOneWidget);
    final field =
        tester.getRect(art(GameArt.hunt('hunt_valley_bg')));
    expect(tester.getRect(oryx).bottom, greaterThan(field.center.dy),
        reason: 'even the top lane has its feet on the grass');
    await tester.tap(oryx);
    await tester.pump(const Duration(milliseconds: 50));
    expect(oryx, findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
  });
}
