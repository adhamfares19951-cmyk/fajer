import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/troop_count_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

const _army = {
  'batch_cap': 11000,
  'barracks_level': 25,
  'hospital_level': 1,
  'types': [
    {
      'type': 'infantry',
      'base_cost': {'wheat': 5, 'wood': 4, 'stone': 0, 'dinar': 0},
    },
    {
      'type': 'archer',
      'base_cost': {'wheat': 4, 'wood': 5, 'stone': 0, 'dinar': 0},
    },
    {
      'type': 'cavalry',
      'base_cost': {'wheat': 6, 'wood': 3.5, 'stone': 0, 'dinar': 0},
    },
  ],
  'tiers': [
    {
      'tier': 1,
      'barracks': 1,
      'cost_mult': 1,
      'seconds': 1.2,
      'power': 0.1,
      'upkeep': 0.02,
    },
    {
      'tier': 2,
      'barracks': 5,
      'cost_mult': 2.2,
      'seconds': 2.2,
      'power': 0.2,
      'upkeep': 0.04,
    },
  ],
  'heal_cost_factor': 0.3,
  'heal_time_factor': 0.2,
};

void main() {
  group('formulas match the server', () {
    final army = ArmyInfo.fromJson(_army);

    test('cost and time round up once on the whole batch', () {
      expect(army.trainingCost('cavalry', 1, 3)['wood'], 11); // 10.5
      expect(army.trainingCost('archer', 2, 10)['wheat'], 88); // no float noise
      expect(army.trainingSeconds(1, 10), 12);
      expect(army.trainingSeconds(1, 1), 2);
      expect(army.healingSeconds(1, 1), 1);
    });

    test('ten tier-1 soldiers are one power point', () {
      expect(army.troopPower(1, 9), 0);
      expect(army.troopPower(1, 10), 1);
      expect(army.troopPower(1, 30), 3);
      expect(army.troopPower(2, 10), 2);
    });
  });

  test('counts keep every digit, fractions at most two', () {
    expect(formatCount(1250000), '1,250,000');
    expect(formatFraction(3.5), '3.5');
    expect(formatFraction(5), '5');
    expect(formatFraction(81.55), '81.55');
  });

  Future<MockCityCubit> pumpTrain(
    WidgetTester tester, {
    int wheat = 90000,
    int wood = 90000,
  }) async {
    phone(tester, const Size(360, 1200));
    final cubit = mockCity(testCity({
      'resources': [stock('wheat', wheat), stock('wood', wood)],
      'army': _army,
    }));
    when(
      () => cubit.trainTroops(
        type: any(named: 'type'),
        tier: any(named: 'tier'),
        count: any(named: 'count'),
      ),
    ).thenAnswer((_) async {});
    await tester.pumpWidget(arabicApp(
      const Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ArmySheet(initialTab: ArmyTab.train),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    return cubit;
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.byKey(const Key('train_count_field')));
    await tester.tap(find.byKey(const Key('train_count_field')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('troop_count_input')), text);
    await tester.tap(find.byKey(const Key('troop_count_ok')));
    await tester.pumpAndSettle();
  }

  TroopCountField field(WidgetTester tester) =>
      tester.widget(find.byKey(const Key('train_count_field')));

  testWidgets('an exact count can be typed and is sent to the server',
      (tester) async {
    final cubit = await pumpTrain(tester);
    await type(tester, '4321');
    expect(find.textContaining('4,321 / 11,000'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(GameButton, ar.trainTroops));
    await tester.tap(find.widgetWithText(GameButton, ar.trainTroops));
    verify(
      () => cubit.trainTroops(type: 'infantry', tier: 1, count: 4321),
    ).called(1);
  });

  testWidgets('a typed count stays inside the batch', (tester) async {
    await pumpTrain(tester);
    await type(tester, '999999');
    expect(field(tester).value, 11000);
    await type(tester, '0');
    expect(field(tester).value, 1);
    await type(tester, '');
    expect(find.byKey(const Key('troop_count_input')), findsOneWidget);
  });

  testWidgets('max buys the biggest batch the stock can pay', (tester) async {
    // Cavalry: 3.5 wood each, so 1,000 wood pays for 285 (998), not 250.
    await pumpTrain(tester, wood: 1000);
    await tester.tap(find.text(ar.troop('cavalry')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(ar.max));
    await tester.tap(find.text(ar.max));
    await tester.pumpAndSettle();
    expect(field(tester).value, 285);
  });

  testWidgets('shows what one soldier costs and how long he takes',
      (tester) async {
    await pumpTrain(tester);
    expect(find.text('${ar.perSoldier}:'), findsOneWidget);
    expect(find.text(ar.secondsShort('1.2')), findsOneWidget);
    await tester.tap(find.text(ar.troop('cavalry')));
    await tester.pumpAndSettle();
    expect(find.text('3.5'), findsOneWidget);
  });
}
