import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/reward_dialog.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

class _BagCubit extends MockCityCubit {
  _BagCubit(this.items);
  final List<BagItem> items;
  @override
  Future<List<BagItem>> fetchInventory() async => items;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('map_iso directory MUST NOT be extracted yet', () {
    expect(Directory('assets/map_iso').existsSync(), isFalse);
  });

  test('all items, troops (T1-T5), reports, and interiors assets load cleanly',
      () async {
    final paths = <String>[
      for (final type in ['infantry', 'cavalry', 'archer', 'siege'])
        for (var tier = 1; tier <= 5; tier++)
          GameAssetImage.troopTier(type, tier),
      for (final key in [
        'victory',
        'defeat',
        'draw',
        'defense',
        'gather',
        'rally',
        'scout',
        'siege',
      ])
        GameAssetImage.reportBanner(key),
      for (final b in [
        'palace',
        'house_of_wisdom',
        'embassy',
        'hospital',
        'hero_hall',
        'market',
        'barracks',
        'forge',
        'warehouse',
        'mews',
        'wall',
      ])
        GameAssetImage.buildingInterior(b)!,
      for (final item in [
        'chest_wheat_small',
        'chest_wood_50k',
        'chest_stone_500k',
        'chest_dinar_5m',
        'chest_iron_5m',
        'chest_resources_500k',
        'speedup_5m',
        'speedup_15m',
        'speedup_60m',
        'speedup_bundle_small',
        'shield_8h',
        'shield_24h',
        'shield_3d',
      ])
        GameAssetImage.item(item)!,
    ];

    for (final p in paths) {
      final data = await rootBundle.load(p);
      expect(data.lengthInBytes, greaterThan(0), reason: p);
    }
  });

  test('item art mapping, gold frame for 5M chests, and report banner selection',
      () {
    // Chests: small & 50k -> chest_small; 500k -> chest_big; 5m -> chest_big + gold frame
    expect(GameAssetImage.item('chest_wheat_small'),
        'assets/items/chest_small_wheat.webp');
    expect(GameAssetImage.item('chest_wood_50k'),
        'assets/items/chest_small_wood.webp');
    expect(GameAssetImage.item('chest_resources_500k'),
        'assets/items/chest_big_mixed.webp');
    expect(GameAssetImage.item('chest_iron_5m'),
        'assets/items/chest_big_iron.webp');
    expect(GameAssetImage.isGoldFramedItem('chest_iron_5m'), isTrue);
    expect(GameAssetImage.isGoldFramedItem('chest_iron_500k'), isFalse);

    // Speedups: 5/15 -> bronze, 60 -> silver, bundle -> speedup_bundle
    expect(GameAssetImage.item('speedup_5m'),
        'assets/items/speedup_bronze.webp');
    expect(GameAssetImage.item('speedup_15m'),
        'assets/items/speedup_bronze.webp');
    expect(GameAssetImage.item('speedup_60m'),
        'assets/items/speedup_silver.webp');
    expect(GameAssetImage.item('speedup_bundle_small'),
        'assets/items/speedup_bundle.webp');

    // Shields: 8h bronze, 24h silver, 3d gold
    expect(GameAssetImage.item('shield_8h'), 'assets/items/shield_bronze.webp');
    expect(
        GameAssetImage.item('shield_24h'), 'assets/items/shield_silver.webp');
    expect(GameAssetImage.item('shield_3d'), 'assets/items/shield_gold.webp');

    // Report banners
    expect(GameAssetImage.reportBannerFor(outcome: 'victory', isScout: true),
        'assets/reports/report_scout.webp');
    expect(GameAssetImage.reportBannerFor(outcome: 'victory', isGather: true),
        'assets/reports/report_gather.webp');
    expect(GameAssetImage.reportBannerFor(outcome: 'victory', isRally: true),
        'assets/reports/report_rally.webp');
    expect(GameAssetImage.reportBannerFor(outcome: 'victory', hasSiege: true),
        'assets/reports/report_siege.webp');
    expect(GameAssetImage.reportBannerFor(outcome: 'defeat', isDefender: true),
        'assets/reports/report_defense.webp');
    expect(GameAssetImage.reportBannerFor(outcome: 'draw'),
        'assets/reports/report_draw.webp');
  });

  testWidgets('ItemArtIcon stays a plain monochrome icon below 24px',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              ItemArtIcon(itemKey: 'chest_iron_5m', size: 18),
              ItemArtIcon(itemKey: 'chest_iron_5m', size: 44),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(GameAssetImage), findsOneWidget);
    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.text('\u20675 مليون\u2069'), findsOneWidget);
  });

  testWidgets('InventoryScreen & RewardLines render ItemArtIcon with overlaid badges',
      (tester) async {
    phone(tester, const Size(360, 800));
    final items = const [
      BagItem(
        itemKey: 'chest_wood_50k',
        category: 'resource_chest',
        nameAr: 'صندوق خشب (50 ألف)',
        nameEn: 'Wood Chest (50K)',
        quantity: 2,
      ),
      BagItem(
        itemKey: 'chest_iron_5m',
        category: 'resource_chest',
        nameAr: 'صندوق حديد (5 مليون)',
        nameEn: 'Iron Chest (5M)',
        quantity: 1,
      ),
      BagItem(
        itemKey: 'speedup_60m',
        category: 'speedup',
        nameAr: 'تسريع ساعة',
        nameEn: '60m Speedup',
        quantity: 1,
      ),
      BagItem(
        itemKey: 'shield_3d',
        category: 'shield',
        nameAr: 'درع 3 أيام',
        nameEn: '3d Shield',
        quantity: 1,
      ),
    ];
    final cubit = _BagCubit(items);
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: CityState(city: testCity(), now: testNow));

    await tester.pumpWidget(arabicApp(cubit: cubit, const InventoryScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ItemArtIcon), findsNWidgets(4));
    expect(find.text('\u206750 ألف\u2069'), findsOneWidget);
    expect(find.text('\u20675 مليون\u2069'), findsOneWidget);
    expect(find.text('\u206760 د\u2069'), findsOneWidget);
    expect(find.text('\u20673 أيام\u2069'), findsOneWidget);

    await tester.pumpWidget(
      arabicApp(
        const Scaffold(
          body: RewardLines(
            reward: Reward([
              RewardLine(RewardKind.item, 1, key: 'chest_iron_5m'),
              RewardLine(RewardKind.item, 1, key: 'shield_24h'),
            ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ItemArtIcon), findsNWidgets(2));
  });

  testWidgets('SlotSheet displays interior header banner cleanly on 360px',
      (tester) async {
    phone(tester, const Size(360, 640));
    final city = testCity({
      'palace_level': 10,
      'resources': [
        stock('wheat', 500000, capacity: 1000000),
        stock('wood', 500000, capacity: 1000000),
        stock('stone', 500000, capacity: 1000000),
        stock('dinar', 500000, capacity: 1000000),
      ],
      'buildings': [
        building(1, 'palace', 10),
        building(2, 'barracks', 5, next: {
          'level': 6,
          'cost': {'wheat': 1000, 'wood': 1000},
          'seconds': 300,
          'power_gain': 50,
          'requires_palace': 6,
        }),
      ],
    });
    final slot = CityLayout.slots.firstWhere((s) => s.type == 'barracks');

    await tester.pumpWidget(
      arabicApp(
        cubit: mockCity(city),
        Scaffold(
          body: Builder(
            builder: (ctx) => SlotSheet(slot: slot, hostContext: ctx),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final img = tester.widgetList<GameAssetImage>(find.byType(GameAssetImage));
    expect(
      img.any((w) => w.assetPath == 'assets/interiors/inside_infantry_camp.webp'),
      isTrue,
    );
    expect(find.text(ar.upgrade), findsOneWidget);
  });
}
