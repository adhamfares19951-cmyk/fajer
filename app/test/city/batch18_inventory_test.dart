import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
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
    when(() => cubit.useItem(
          itemKey: 'speedup_15m',
          target: any(named: 'target'),
        )).thenAnswer((_) async => (items: null, usedItem: null, errorCode: null));

    await tester.pumpWidget(arabicApp(const InventoryScreen(), cubit: cubit));
    await tester.pumpAndSettle();

    // Category tabs exist and all three items render as tiles under "All".
    expect(find.text(ar.get('bag_tab_all')), findsOneWidget);
    expect(find.text(ar.get('bag_tab_resource_chest')), findsOneWidget);
    expect(find.text(ar.get('bag_tab_speedup')), findsOneWidget);
    expect(find.text(ar.get('bag_tab_shield')), findsOneWidget);

    final tiles = tester.widgetList<ItemTile>(find.byType(ItemTile)).toList();
    expect(
      tiles.map((t) => t.name).toList(),
      ['صندوق قمح صغير', 'تسريع 15 دقيقة', 'درع حماية 8 ساعات'],
    );

    // Switching to Speedups tab filters to only speedups.
    await tester.tap(find.text(ar.get('bag_tab_speedup')));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<ItemTile>(find.byType(ItemTile)).map((t) => t.name),
      ['تسريع 15 دقيقة'],
    );

    // A speedup names the running upgrade the way the server stores it.
    await tester.tap(find.byType(ItemTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.bagUse));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('${ar.building('palace')} ·'));
    await tester.pumpAndSettle();
    verify(() => cubit.useItem(
          itemKey: 'speedup_15m',
          target: {'action_id': 77, 'type': 'building_upgrade'},
        )).called(1);

    // Switch back to All, tap the resource chest tile to open details & Use button.
    await tester.tap(find.text(ar.get('bag_tab_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate(
        (w) => w is ItemTile && w.name == 'صندوق قمح صغير'));
    await tester.pumpAndSettle();
    expect(find.text('صندوق قمح صغير'), findsOneWidget);

    await tester.tap(find.text(ar.bagUse));
    await tester.pumpAndSettle();
    expect(find.text(ar.bagConfirmChest), findsOneWidget);

    await tester.tap(find.text(ar.bagUse).last);
    await tester.pumpAndSettle();

    verify(() => cubit.useItem(itemKey: 'chest_wheat_small', target: null))
        .called(1);
    expect(find.text(ar.congrats), findsOneWidget);
  });
}
