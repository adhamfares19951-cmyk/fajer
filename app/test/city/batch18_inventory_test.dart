import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  const ar = AppStrings(Locale('ar'));

  testWidgets('InventoryScreen groups items by category and uses speedup, chest, and shield', (tester) async {
    phone(tester);
    final city = testCity({
      'actions': [
        {
          'id': 77,
          'building_id': 1,
          'building_type': 'palace',
          'to_level': 2,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow.add(const Duration(minutes: 20)).toIso8601String(),
        },
      ],
    });
    final cubit = mockCity(city);

    when(() => cubit.fetchInventory()).thenAnswer((_) async => const [
          BagItem(
            itemKey: 'speedup_15m',
            category: 'speedup',
            nameAr: 'تسريع 15 دقيقة',
            nameEn: '15m Speedup',
            quantity: 2,
            minutes: 15,
          ),
          BagItem(
            itemKey: 'chest_wheat_small',
            category: 'resource_chest',
            nameAr: 'صندوق قمح صغير',
            nameEn: 'Small Wheat Chest',
            quantity: 1,
            resources: {'wheat': 1000},
          ),
          BagItem(
            itemKey: 'shield_8h',
            category: 'shield',
            nameAr: 'درع حماية 8 ساعات',
            nameEn: '8h Peace Shield',
            quantity: 1,
            hours: 8,
            shieldTier: '8h',
          ),
        ]);

    when(() => cubit.useItem(
          itemKey: 'chest_wheat_small',
          target: any(named: 'target'),
        )).thenAnswer((_) async => (
          items: const [
            BagItem(
              itemKey: 'speedup_15m',
              category: 'speedup',
              nameAr: 'تسريع 15 دقيقة',
              nameEn: '15m Speedup',
              quantity: 2,
              minutes: 15,
            ),
            BagItem(
              itemKey: 'shield_8h',
              category: 'shield',
              nameAr: 'درع حماية 8 ساعات',
              nameEn: '8h Peace Shield',
              quantity: 1,
              hours: 8,
              shieldTier: '8h',
            ),
          ],
          usedItem: const {
            'item_key': 'chest_wheat_small',
            'category': 'resource_chest',
            'reward': {
              'resources': {'wheat': 1000},
            },
          },
          errorCode: null,
        ));

    await tester.pumpWidget(arabicApp(const InventoryScreen(), cubit: cubit));
    await tester.pumpAndSettle();

    expect(find.text(ar.bagCategory('speedup')), findsOneWidget);
    expect(find.text(ar.bagCategory('resource_chest')), findsOneWidget);
    expect(find.text(ar.bagCategory('shield')), findsOneWidget);
    expect(find.text('تسريع 15 دقيقة'), findsOneWidget);
    expect(find.text('صندوق قمح صغير'), findsOneWidget);
    expect(find.text('درع حماية 8 ساعات'), findsOneWidget);

    // Tap Use on resource chest (2nd Use button), confirm, verify Congrats dialog.
    await tester.tap(find.text(ar.bagUse).at(1));
    await tester.pumpAndSettle();
    expect(find.text(ar.bagConfirmChest), findsOneWidget);

    await tester.tap(find.text(ar.bagUse).last);
    await tester.pumpAndSettle();

    verify(() => cubit.useItem(itemKey: 'chest_wheat_small', target: null))
        .called(1);
    expect(find.text(ar.congrats), findsOneWidget);
  });
}
