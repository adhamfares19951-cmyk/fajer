import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  Future<MockCityCubit> pump(WidgetTester tester, int stacks) async {
    phone(tester, const Size(400, 1200));
    final cubit = mockCity(testCity({
      'resources': [
        stock('wheat', 9000),
        stock('wood', 9000),
      ],
      'troops': [
        for (final type in ['infantry', 'archer'].take(stacks))
          {'type': type, 'tier': 1, 'count': 20, 'wounded': 10},
      ],
      'army': {
        'hospital_level': 2,
        'types': [
          for (final type in ['infantry', 'archer'])
            {
              'type': type,
              'base_cost': {'wheat': 50, 'wood': 40},
            },
        ],
        'tiers': [
          {
            'tier': 1,
            'barracks': 1,
            'cost_mult': 1,
            'seconds': 12,
            'power': 1,
            'upkeep': 0.2,
          },
        ],
      },
    }));
    when(() => cubit.healAllTroops()).thenAnswer((_) async {});
    await tester.pumpWidget(arabicApp(
      const Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ArmySheet(initialTab: ArmyTab.heal),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('one button heals every wounded type', (tester) async {
    final cubit = await pump(tester, 2);
    expect(find.text('${ar.healAll} (20)'), findsOneWidget);
    await tester.ensureVisible(find.text(ar.healAll));
    await tester.tap(find.text(ar.healAll));
    verify(() => cubit.healAllTroops()).called(1);
  });

  testWidgets('a single wounded type needs no such button', (tester) async {
    await pump(tester, 1);
    expect(find.text(ar.healAll), findsNothing);
  });
}
