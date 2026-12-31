import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/affordability.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/requirement_line.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  final city = testCity({
    'resources': [
      stock('wheat', 100),
      stock('wood', 0, rate: 0),
      stock('stone', 0, capacity: 500),
    ],
    'buildings': [
      building(1, 'palace', 5),
      building(2, 'farm', 4, plot: 1),
      building(3, 'farm', 2, plot: 2),
      building(4, 'infantry_camp', 5, next: {
        'level': 6,
        'cost': {'wheat': 300},
        'seconds': 60,
        'power_gain': 1,
        'requires_palace': 6,
      }),
    ],
    'plots': [
      {'plot': 1, 'opens_at_palace': 1, 'building_id': 2},
      {'plot': 2, 'opens_at_palace': 1, 'building_id': 3},
      {'plot': 3, 'opens_at_palace': 1, 'building_id': null},
      {'plot': 4, 'opens_at_palace': 10, 'building_id': null},
    ],
  });
  final state = CityState(city: city, now: testNow);

  test('what is missing and how long it takes', () {
    final wheat = state.shortages({'wheat': 300}).single;
    expect(wheat.missing, 200);
    expect(wheat.wait, const Duration(hours: 2));
    expect(wheat.building, 'farm');

    expect(state.shortages({'wood': 10}).single.kind, ShortageKind.noIncome);
    final stone = state.shortages({'stone': 600}).single;
    expect(stone.kind, ShortageKind.storageTooSmall);
    expect(stone.building, 'warehouse');
    expect(state.shortages({'wheat': 100}), isEmpty);
  });

  test('every quest but the login one leads somewhere', () {
    expect(CityDestination.forQuest('train_troops'), CityDestination.train);
    expect(CityDestination.forQuest('daily_login'), isNull);
  });

  test('a farm opens the weakest farm; a sawmill opens an empty plot', () {
    expect(spotFor(city, 'farm'), (type: 'farm', plot: 2));
    expect(spotFor(city, 'sawmill'), (type: 'sawmill', plot: 3));
    expect(spotFor(city, 'market'), (type: 'market', plot: null));
    expect(upgradeSpot(city, (_) => true), (type: 'palace', plot: null));
  });

  testWidgets('ready-after line and its Go button', (tester) async {
    final cubit = mockCity(city);
    await tester.pumpWidget(arabicApp(
      Scaffold(
          body: MissingResources(cost: const {'wheat': 300}, state: state)),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    expect(find.text(ar.readyAfter(const Duration(hours: 2))), findsOneWidget);
    await tester.tap(find.text(ar.goButton));
    verify(() => cubit.goTo(const CityDestination.building('farm'))).called(1);
  });

  testWidgets('a building that needs a higher palace leads to the palace',
      (tester) async {
    phone(tester);
    final cubit = mockCity(city);
    await tester.pumpWidget(arabicApp(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showSlotSheet(context,
                CityLayout.slots.firstWhere((x) => x.type == 'infantry_camp')),
            child: const Text('open'),
          ),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text(ar.needsPalace(6)), findsOneWidget);
    await tester.ensureVisible(find.text(ar.goButton));
    await tester.tap(find.text(ar.goButton));
    verify(() => cubit.goTo(const CityDestination.building('palace')))
        .called(1);
    expect(tester.takeException(), isNull);
  });
}
