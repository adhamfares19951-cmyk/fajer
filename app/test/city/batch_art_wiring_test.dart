import 'dart:io';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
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

  test('map_iso directory is extracted and wired in ui-5', () {
    expect(Directory('assets/map_iso').existsSync(), isTrue);
  });

  test('all items, troops (T1-T5), reports, and interiors assets load cleanly',
      () async {
    final paths = <String>[
      for (final type in ['infantry', 'cavalry', 'archer', 'siege'])
        for (var tier = 1; tier <= 5; tier++)
          GameArt.troopTier(type, tier),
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
        GameArt.reportBanner(key),
      for (final b in [
        'palace',
        'house_of_wisdom',
        'embassy',
        'hospital',
        'hero_hall',
        'market',
        'infantry_camp',
        'archery_camp',
        'cavalry_camp',
        'siege_workshop',
        'forge',
        'warehouse',
        'mews',
        'wall',
      ])
        GameArt.buildingInterior(b)!,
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
        GameArt.item(item)!,
    ];

    for (final p in paths) {
      final data = await rootBundle.load(p);
      expect(data.lengthInBytes, greaterThan(0), reason: p);
    }
  });

  test('item art mapping, gold frame for 5M chests, and report banner selection',
      () {
    // Chests: small & 50k -> chest_small; 500k -> chest_big; 5m -> chest_big + gold frame
    expect(GameArt.item('chest_wheat_small'),
        'assets/items/chest_small_wheat.webp');
    expect(GameArt.item('chest_wood_50k'),
        'assets/items/chest_small_wood.webp');
    expect(GameArt.item('chest_resources_500k'),
        'assets/items/chest_big_mixed.webp');
    expect(GameArt.item('chest_iron_5m'),
        'assets/items/chest_big_iron.webp');
    expect(GameArt.isGoldFramedItem('chest_iron_5m'), isTrue);
    expect(GameArt.isGoldFramedItem('chest_iron_500k'), isFalse);

    // Speedups: 5/15 -> bronze, 60 -> silver, bundle -> speedup_bundle
    expect(GameArt.item('speedup_5m'),
        'assets/items/speedup_bronze.webp');
    expect(GameArt.item('speedup_15m'),
        'assets/items/speedup_bronze.webp');
    expect(GameArt.item('speedup_60m'),
        'assets/items/speedup_silver.webp');
    expect(GameArt.item('speedup_bundle_small'),
        'assets/items/speedup_bundle.webp');

    // Shields: 8h bronze, 24h silver, 3d gold
    expect(GameArt.item('shield_8h'), 'assets/items/shield_bronze.webp');
    expect(
        GameArt.item('shield_24h'), 'assets/items/shield_silver.webp');
    expect(GameArt.item('shield_3d'), 'assets/items/shield_gold.webp');

    // Report banners
    expect(GameArt.reportBannerFor(outcome: 'victory', isScout: true),
        'assets/reports/report_scout.webp');
    expect(GameArt.reportBannerFor(outcome: 'victory', isGather: true),
        'assets/reports/report_gather.webp');
    expect(GameArt.reportBannerFor(outcome: 'victory', isRally: true),
        'assets/reports/report_rally.webp');
    expect(GameArt.reportBannerFor(outcome: 'victory', hasSiege: true),
        'assets/reports/report_siege.webp');
    expect(GameArt.reportBannerFor(outcome: 'victory', isDefender: true),
        'assets/reports/report_defense.webp');
    expect(GameArt.reportBannerFor(outcome: 'defeat', isDefender: true),
        'assets/reports/report_defeat.webp');
    expect(GameArt.reportBannerFor(outcome: 'draw'),
        'assets/reports/report_draw.webp');
  });

  testWidgets('ItemTile draws rarity tile, item artwork, badges and fallback',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 72,
                child: ItemTile(
                  picture: GameArt.item('chest_iron_5m')!,
                  name: 'Iron 5M',
                  rarity: GameArt.itemRarity('chest_iron_5m'),
                  top: '\u20675 مليون\u2069',
                  bottom: '2',
                ),
              ),
              const SizedBox(
                width: 72,
                child: ItemTile(
                  picture: '',
                  name: 'Fallback',
                  fallbackIcon: Icons.inventory_2_outlined,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(ItemTile), findsNWidgets(2));
    final images =
        tester.widgetList<GameAssetImage>(find.byType(GameAssetImage)).toList();
    expect(images.any((i) => i.assetPath == GameArt.rarityTile(GameRarity.legendary)),
        isTrue);
    expect(images.any((i) => i.assetPath == 'assets/items/chest_big_iron.webp'),
        isTrue);
    expect(find.text('\u20675 مليون\u2069'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('InventoryScreen & RewardLines render ItemTile with overlaid badges',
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
    final bagTiles = tester.widgetList<ItemTile>(find.byType(ItemTile)).toList();
    expect(bagTiles, hasLength(4));
    expect(
      bagTiles.firstWhere((t) => t.picture == 'assets/items/chest_big_iron.webp').rarity,
      GameRarity.legendary,
    );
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
    expect(find.byType(ItemTile), findsNWidgets(2));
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
        building(2, 'infantry_camp', 5, next: {
          'level': 6,
          'cost': {'wheat': 1000, 'wood': 1000},
          'seconds': 300,
          'power_gain': 50,
          'requires_palace': 6,
        }),
      ],
    });
    final slot = CityLayout.slots.firstWhere((s) => s.type == 'infantry_camp');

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
