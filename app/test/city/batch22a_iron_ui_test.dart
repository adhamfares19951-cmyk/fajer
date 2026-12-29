import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/core/widgets/currency_icon.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/building_sprite.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/requirement_line.dart';
import 'package:fajr_andalus/features/city/view/reward_dialog.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

class _RecordingCityCubit extends MockCityCubit {
  _RecordingCityCubit({this.inventoryItems = const []});

  final List<CityDestination> navigated = [];
  final List<BagItem> inventoryItems;

  @override
  void goTo(CityDestination destination) {
    navigated.add(destination);
  }

  @override
  Future<List<BagItem>> fetchInventory() async => inventoryItems;
}

_RecordingCityCubit _recordingCubit(
  City city, {
  List<BagItem> inventoryItems = const [],
}) {
  final cubit = _RecordingCityCubit(inventoryItems: inventoryItems);
  whenListen(
    cubit,
    const Stream<CityState>.empty(),
    initialState: CityState(city: city, now: testNow),
  );
  return cubit;
}

Widget _buildHud(City city, {Locale locale = const Locale('ar')}) {
  return arabicApp(
    locale: locale,
    Scaffold(
      body: CityHud(
        state: CityState(city: city, now: testNow),
        sideMenuOpen: false,
        onToggleSideMenu: () {},
        onAvatar: () {},
        onBuilderTap: (_) {},
        onArmyTap: (_) {},
        onResearchTap: () {},
        onHeroesTap: () {},
        onBagTap: () {},
        onForgeTap: () {},
        onMapTap: () {},
        onAllianceTap: () {},
        onEventsTap: (_) {},
        onShopTap: () {},
        onTutorialClaim: (_) {},
        onTutorialSkip: () {},
        onSettingsTap: () {},
        onGo: (_) {},
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Batch 22a iron art assets v2 & ResourceIcon', () {
    test(
        'all three final iron webp images exist with exact v2 iron_mine dimensions (768x671, 261084B)',
        () async {
      final mineData = await rootBundle.load('assets/buildings/iron_mine.webp');
      final tileData = await rootBundle.load('assets/map/tile_iron.webp');
      final iconData = await rootBundle.load('assets/icons/iron.webp');

      expect(mineData.lengthInBytes, 261084);
      expect(tileData.lengthInBytes, 76274);
      expect(iconData.lengthInBytes, 24862);

      final decoded =
          await decodeImageFromList(mineData.buffer.asUint8List());
      expect(decoded.width, 768);
      expect(decoded.height, 671);
      decoded.dispose();

      await BuildingSprite.loadAvailableArt();
      expect(BuildingSprite.hasArt('iron_mine'), isTrue);
    });

    testWidgets(
        'ResourceIcon(iron) uses iron.webp at >=24 and monochrome icon under 24',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                ResourceIcon('iron', size: 24),
                ResourceIcon('iron', size: 13),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final assets =
          tester.widgetList<GameAssetImage>(find.byType(GameAssetImage));
      expect(assets.any((w) => w.assetPath == GameArt.iron), isTrue);

      final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
      expect(
        icons.any((i) => i.icon == Icons.hardware && i.size == 13),
        isTrue,
      );
      expect(icons.any((i) => i.icon == Icons.circle), isFalse);
    });
  });

  group('Batch 22a Plot 9 placement & hit-testing with v2 iron_mine', () {
    testWidgets(
        'tapping Plot 9 opens Plot 9 and built v2 iron_mine does not cover Plot 8',
        (tester) async {
      await BuildingSprite.loadAvailableArt();
      const viewport = Size(360, 640);
      phone(tester, viewport);

      final city = testCity({
        'palace_level': 15,
        'buildings': [
          building(1, 'palace', 15),
          building(8, 'farm', 10, plot: 8),
          building(9, 'iron_mine', 1, plot: 9),
        ],
        'plots': [
          {'plot': 8, 'opens_at_palace': 8, 'building_id': 8},
          {
            'plot': 9,
            'opens_at_palace': 15,
            'only_type': 'iron_mine',
            'building_id': 9,
          },
        ],
      });

      final tapped = <CitySlot>[];
      await tester.pumpWidget(
        arabicApp(
          Scaffold(
            body: CityScene(
              state: CityState(city: city, now: testNow),
              onTapSlot: tapped.add,
              useIsoCity: false,
            ),
          ),
        ),
      );
      await tester.pump();

      final slot8 = CityLayout.slots.firstWhere((s) => s.plot == 8);
      final slot9 = CityLayout.slots.firstWhere((s) => s.plot == 9);
      expect(
        slot9.center,
        const Offset(
            1240 * 2, (1010 + CityLayout.outskirtsOffsetY + 130 * .25) * 2),
      );
      expect(slot9.width, 260);

      final viewer =
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      const scale = 0.5;
      final pad = CityScene.canvasPadding(viewport);
      final p9World = slot9.center + pad;
      final matrix = Matrix4.diagonal3Values(scale, scale, scale)
        ..setEntry(0, 3, viewport.width / 2 - p9World.dx * scale)
        ..setEntry(1, 3, viewport.height / 2 - p9World.dy * scale);
      viewer.transformationController!.value = matrix;
      await tester.pump();

      Offset toScreen(Offset worldPoint) =>
          MatrixUtils.transformPoint(matrix, worldPoint + pad);

      // Tap center of Plot 9 -> opens Plot 9, NOT Plot 8.
      final p9Center = toScreen(slot9.center - Offset(0, slot9.width * 0.45));
      await tester.tapAt(p9Center);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, hasLength(1));
      expect(tapped.last.plot, 9);

      // Tap upper portion of Plot 9 -> still hits Plot 9.
      final p9Upper = toScreen(slot9.center - Offset(0, slot9.width * 0.85));
      await tester.tapAt(p9Upper);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, hasLength(2));
      expect(tapped.last.plot, 9);

      // Tap center of Plot 8 -> built v2 iron_mine does NOT block Plot 8.
      final p8Center = toScreen(slot8.center - Offset(0, slot8.width * 0.55));
      await tester.tapAt(p8Center);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped.last.plot, 8);
    });
  });

  group('Batch 22a Item 1: long durations (>=24h) & 360px enlarged text', () {
    test('formatClock shows days and hours from 24h up', () {
      const arS = AppStrings(Locale('ar'));
      const enS = AppStrings(Locale('en'));

      const d119 = Duration(days: 119, hours: 18, minutes: 30);
      expect(arS.formatClock(d119), '\u2067119 يوم 18 ساعة\u2069');
      expect(enS.formatClock(d119), '119d 18h');
      expect(AppStrings.clock(d119), '119d 18h');

      const d120 = Duration(days: 120);
      expect(arS.formatClock(d120), isNot(contains('2880')));

      const under24 = Duration(hours: 23, minutes: 59, seconds: 59);
      expect(arS.formatClock(under24), '\u206623:59:59\u2069');

      const shortDur = Duration(minutes: 4, seconds: 7);
      expect(arS.formatClock(shortDur), '\u20664:07\u2069');
    });

    testWidgets(
        '119d 18h timer fits cleanly on 360px with enlarged text on building bubble, builder pill, and upgrade sheet',
        (tester) async {
      const viewport = Size(360, 640);
      phone(tester, viewport);

      final finish = testNow.add(const Duration(days: 119, hours: 18, minutes: 10));
      final city = testCity({
        'palace_level': 24,
        'resources': [
          stock('wheat', 5000000, capacity: 84000000),
          stock('wood', 5000000, capacity: 84000000),
          stock('stone', 5000000, capacity: 84000000),
          stock('dinar', 5000000, capacity: 84000000),
          stock('iron', 5000000, capacity: 84000000),
        ],
        'buildings': [building(1, 'palace', 24)],
        'actions': [
          {
            'id': 101,
            'building_id': 1,
            'building_type': 'palace',
            'to_level': 25,
            'started_at': testNow.toIso8601String(),
            'finishes_at': finish.toIso8601String(),
          },
        ],
      });

      Widget withEnlargedText(
        Widget child, {
        CityCubit? cubit,
        double scale = 1.35,
      }) {
        final app = arabicApp(
          cubit: cubit,
          Builder(
            builder: (ctx) => MediaQuery(
              data: MediaQuery.of(ctx)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child,
            ),
          ),
        );
        return app;
      }

      // 1) CityScene building timer bubble (1.35x Ahem ≈ 2.7x real text)
      await tester.pumpWidget(
        withEnlargedText(
          Scaffold(
            body: CityScene(
              state: CityState(city: city, now: testNow),
              onTapSlot: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('\u2067119 يوم 18 ساعة\u2069'), findsOneWidget);

      // 2) CityHud builder pill (0.8x Ahem ≈ 1.6x real Arabic text on 360px)
      await tester.pumpWidget(
        withEnlargedText(
          scale: 0.8,
          Scaffold(
            body: CityHud(
              state: CityState(city: city, now: testNow),
              sideMenuOpen: false,
              onToggleSideMenu: () {},
              onAvatar: () {},
              onBuilderTap: (_) {},
              onArmyTap: (_) {},
              onResearchTap: () {},
              onHeroesTap: () {},
              onBagTap: () {},
              onForgeTap: () {},
              onMapTap: () {},
              onAllianceTap: () {},
              onEventsTap: (_) {},
              onShopTap: () {},
              onTutorialClaim: (_) {},
              onTutorialSkip: () {},
              onSettingsTap: () {},
              onGo: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('\u2067119 يوم 18 ساعة\u2069'), findsOneWidget);

      // 3) SlotSheet active countdown
      final cubit = _recordingCubit(city);
      final palaceSlot =
          CityLayout.slots.firstWhere((s) => s.type == 'palace');
      await tester.pumpWidget(
        withEnlargedText(
          cubit: cubit,
          Scaffold(
            body: Builder(
              builder: (ctx) => SlotSheet(slot: palaceSlot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('\u2067119 يوم 18 ساعة\u2069'), findsOneWidget);
    });
  });

  group('Batch 22a Items 3, 4 & 5: iron visibility, directional rounding, exact tap & over-capacity',
      () {
    testWidgets(
        'iron is hidden in resource bar below Palace 15 when 0, and shown at Palace 15 or when iron > 0',
        (tester) async {
      phone(tester, const Size(360, 800));

      City makeCity(int palaceLevel, num ironAmount) => testCity({
            'palace_level': palaceLevel,
            'resources': [
              stock('wheat', 5000, capacity: 100000),
              stock('wood', 5000, capacity: 100000),
              stock('stone', 5000, capacity: 100000),
              stock('dinar', 5000, capacity: 100000),
              stock('iron', ironAmount, capacity: 100000),
            ],
          });

      // Palace 14 + iron 0 -> 4 resources at original size (height 28)
      await tester.pumpWidget(_buildHud(makeCity(14, 0)));
      await tester.pumpAndSettle();
      var bars = tester
          .widgetList<GameResourceBar>(find.byType(GameResourceBar))
          .toList();
      expect(bars, hasLength(4));
      expect(bars.first.height, 28);

      // Palace 14 + iron > 0 -> 5 resources
      await tester.pumpWidget(_buildHud(makeCity(14, 250)));
      await tester.pumpAndSettle();
      bars = tester
          .widgetList<GameResourceBar>(find.byType(GameResourceBar))
          .toList();
      expect(bars, hasLength(5));
      expect(bars.first.height, 26);

      // Palace 15 + iron 0 -> 5 resources
      await tester.pumpWidget(_buildHud(makeCity(15, 0)));
      await tester.pumpAndSettle();
      bars = tester
          .widgetList<GameResourceBar>(find.byType(GameResourceBar))
          .toList();
      expect(bars, hasLength(5));
      expect(bars.first.height, 26);
    });

    test('compactAmount floors balances and ceils costs so short balance never equals cost',
        () {
      const arS = AppStrings(Locale('ar'));
      const enS = AppStrings(Locale('en'));

      // Exact example from review: 3.48M balance vs 3.52M cost -> 3.4 vs 3.6
      expect(arS.compactAmount(3480000, rounding: CompactRounding.floor),
          '3.4 مليون');
      expect(arS.compactAmount(3520000, rounding: CompactRounding.ceil),
          '3.6 مليون');
      expect(enS.compactAmount(3480000, rounding: CompactRounding.floor),
          '3.4M');
      expect(enS.compactAmount(3520000, rounding: CompactRounding.ceil),
          '3.6M');

      // Even 1 unit short never renders equal
      expect(enS.compactAmount(3480000, rounding: CompactRounding.floor),
          '3.4M');
      expect(enS.compactAmount(3480001, rounding: CompactRounding.ceil),
          '3.5M');
      expect(enS.compactAmount(999500, rounding: CompactRounding.ceil), '1M');
    });

    testWidgets(
        'renders 5 resources on 360px with no overflow, tapping resource shows full number and over-capacity pause message',
        (tester) async {
      phone(tester, const Size(360, 800));
      final city = testCity({
        'palace_level': 19,
        'resources': [
          stock('wheat', 3480000, capacity: 1000000), // over capacity
          stock('wood', 70000000, capacity: 84000000),
          stock('stone', 710000, capacity: 3900000),
          stock('dinar', 1200000000, capacity: 2000000000),
          stock('iron', 500000, capacity: 3900000),
        ],
      });

      await tester.pumpWidget(_buildHud(city, locale: const Locale('ar')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final bars = tester
          .widgetList<GameResourceBar>(find.byType(GameResourceBar))
          .toList();
      expect(bars, hasLength(5));
      expect(bars[0].overCapacity, isTrue);
      expect(bars[1].overCapacity, isFalse);

      expect(find.text('3.4 مليون'), findsOneWidget);
      expect(find.text('70 مليون'), findsOneWidget);
      expect(find.text('1.2 مليار'), findsOneWidget);
      expect(find.text('500 ألف'), findsOneWidget);

      final wheatText = tester.widget<Text>(find.text('3.4 مليون'));
      expect(wheatText.style?.color, GameResourceBar.overCapacityTextColor);

      // Tap wheat bar -> full exact number + over-capacity pause sentence
      await tester.tap(find.text('3.4 مليون'));
      await tester.pumpAndSettle();
      expect(find.text('3,480,000'), findsOneWidget);
      expect(find.text('الإنتاج متوقف حتى تصرف'), findsOneWidget);

      // Close and verify English locale too
      await tester.tap(find.text(ar.ok));
      await tester.pumpAndSettle();

      await tester.pumpWidget(_buildHud(city, locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('3.4M'), findsOneWidget);
      expect(find.text('70M'), findsOneWidget);
      expect(find.text('1.2B'), findsOneWidget);

      await tester.tap(find.text('3.4M'));
      await tester.pumpAndSettle();
      expect(find.text('3,480,000'), findsOneWidget);
      expect(find.text('Production paused until you spend'), findsOneWidget);
    });

    testWidgets(
        'cost chip ceils 3.52M to 3.6M and tapping cost chip shows exact cost and balance',
        (tester) async {
      phone(tester);
      final city = testCity({
        'palace_level': 19,
        'resources': [
          stock('wheat', 3480000, capacity: 3900000),
          stock('wood', 5000000, capacity: 3900000),
          stock('stone', 5000000, capacity: 3900000),
          stock('dinar', 5000000, capacity: 3900000),
          stock('iron', 5000000, capacity: 3900000),
        ],
        'buildings': [
          building(1, 'palace', 19),
          building(2, 'wall', 18, next: {
            'level': 19,
            'cost': {'wheat': 3520000},
            'seconds': 3600,
            'power_gain': 500,
            'requires_palace': 19,
          }),
        ],
      });
      final cubit = _recordingCubit(city);
      final wallSlot = CityLayout.slots.firstWhere((s) => s.type == 'wall');

      await tester.pumpWidget(
        arabicApp(
          cubit: cubit,
          Scaffold(
            body: Builder(
              builder: (ctx) => SlotSheet(slot: wallSlot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3.6 مليون'), findsOneWidget);
      await tester.tap(find.text('3.6 مليون'));
      await tester.pumpAndSettle();

      expect(find.text('3,520,000'), findsOneWidget);
      expect(find.text('3,480,000'), findsOneWidget);
    });
  });

  group('Batch 22a Warehouse sheet, Palace prerequisites & Plot 9 picker', () {
    testWidgets(
        'Warehouse sheet shows capacity/protection before & after and over-capacity pause note',
        (tester) async {
      phone(tester);
      final city = testCity({
        'palace_level': 20,
        'resources': [
          stock('wheat', 5000000, capacity: 3900000), // over capacity
          stock('wood', 1000000, capacity: 3900000),
          stock('stone', 1000000, capacity: 3900000),
          stock('dinar', 1000000, capacity: 3900000),
          stock('iron', 1000000, capacity: 3900000),
        ],
        'warehouse': {
          'level': 19,
          'capacity': 3900000,
          'protected_per_resource': 390000,
          'protected_ratio': 0.10,
          'next_level': 20,
          'next_capacity': 7100000,
          'next_protected_per_resource': 710000,
          'next_protected_ratio': 0.10,
        },
        'buildings': [
          building(1, 'palace', 20),
          building(2, 'warehouse', 19, next: {
            'level': 20,
            'cost': {'wheat': 100000, 'wood': 100000, 'iron': 10000},
            'seconds': 3600,
            'power_gain': 500,
            'requires_palace': 20,
          }),
        ],
      });
      final cubit = _recordingCubit(city);
      final warehouseSlot =
          CityLayout.slots.firstWhere((s) => s.type == 'warehouse');

      await tester.pumpWidget(
        arabicApp(
          cubit: cubit,
          Scaffold(
            body: Builder(
              builder: (ctx) =>
                  SlotSheet(slot: warehouseSlot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(ar.warehouseCapacity), findsOneWidget);
      expect(find.text(ar.warehouseProtected), findsOneWidget);
      expect(find.text('3.9 مليون ← 7.1 مليون'), findsOneWidget);
      expect(find.text('390 ألف ← 710 ألف'), findsOneWidget);
      expect(find.text('الإنتاج متوقف حتى تصرف'), findsOneWidget);

      // English check
      await tester.pumpWidget(
        arabicApp(
          locale: const Locale('en'),
          cubit: cubit,
          Scaffold(
            body: Builder(
              builder: (ctx) =>
                  SlotSheet(slot: warehouseSlot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Production paused until you spend'), findsOneWidget);
    });

    testWidgets(
        'Palace sheet shows missing prerequisite building with working Go button',
        (tester) async {
      phone(tester);
      final city = testCity({
        'palace_level': 7,
        'resources': [
          stock('wheat', 1000000, capacity: 1000000),
          stock('wood', 1000000, capacity: 1000000),
          stock('stone', 1000000, capacity: 1000000),
          stock('dinar', 1000000, capacity: 1000000),
          stock('iron', 0, capacity: 1000000),
        ],
        'buildings': [
          building(1, 'palace', 7, next: {
            'level': 8,
            'cost': {'wheat': 5000, 'wood': 5000, 'stone': 5000},
            'seconds': 1800,
            'power_gain': 250,
            'requires_palace': null,
            'requires_buildings': {'wall': 7, 'barracks': 7},
          }),
          building(2, 'wall', 6),
          building(3, 'barracks', 7),
        ],
      });
      final cubit = _recordingCubit(city);
      final palaceSlot =
          CityLayout.slots.firstWhere((s) => s.type == 'palace');

      await tester.pumpWidget(
        arabicApp(
          cubit: cubit,
          Scaffold(
            body: Builder(
              builder: (ctx) => SlotSheet(slot: palaceSlot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(ar.needsBuilding('wall', 7)), findsOneWidget);
      expect(find.text(ar.needsBuilding('barracks', 7)), findsNothing);

      final upgradeBtn = tester.widget<GameButton>(
        find.widgetWithText(GameButton, ar.upgrade),
      );
      expect(upgradeBtn.onTap, isNull);

      await tester.tap(find.byType(GoButton));
      await tester.pump();
      expect(cubit.navigated, [const CityDestination.building('wall')]);
    });

    testWidgets('Plot 9 picker shows only iron_mine, and Plot 8 hides iron_mine',
        (tester) async {
      phone(tester);
      final city = testCity({
        'palace_level': 15,
        'resources': [
          stock('wheat', 500000, capacity: 1000000),
          stock('wood', 500000, capacity: 1000000),
          stock('stone', 500000, capacity: 1000000),
          stock('dinar', 500000, capacity: 1000000),
          stock('iron', 0, capacity: 1000000),
        ],
        'plots': [
          {'plot': 8, 'opens_at_palace': 8, 'building_id': null},
          {
            'plot': 9,
            'opens_at_palace': 15,
            'only_type': 'iron_mine',
            'building_id': null,
          },
        ],
        'catalog': [
          {
            'type': 'farm',
            'max_level': 25,
            'unlock_palace': 1,
            'on_plot': true,
            'build_cost': {'wood': 100},
            'build_seconds': 30,
          },
          {
            'type': 'sawmill',
            'max_level': 25,
            'unlock_palace': 1,
            'on_plot': true,
            'build_cost': {'wheat': 100},
            'build_seconds': 30,
          },
          {
            'type': 'quarry',
            'max_level': 25,
            'unlock_palace': 3,
            'on_plot': true,
            'build_cost': {'wood': 100},
            'build_seconds': 30,
          },
          {
            'type': 'iron_mine',
            'max_level': 25,
            'unlock_palace': 15,
            'on_plot': true,
            'build_cost': {'wheat': 200, 'wood': 200},
            'build_seconds': 60,
          },
        ],
      });
      final cubit = _recordingCubit(city);

      final plot9Slot = CityLayout.slots.firstWhere((s) => s.plot == 9);
      await tester.pumpWidget(
        arabicApp(
          cubit: cubit,
          Scaffold(
            body: Builder(
              builder: (ctx) => SlotSheet(slot: plot9Slot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(ar.building('iron_mine')), findsOneWidget);
      expect(find.text(ar.building('farm')), findsNothing);
      expect(find.text(ar.building('sawmill')), findsNothing);
      expect(find.text(ar.building('quarry')), findsNothing);

      final plot8Slot = CityLayout.slots.firstWhere((s) => s.plot == 8);
      await tester.pumpWidget(
        arabicApp(
          cubit: cubit,
          Scaffold(
            body: Builder(
              builder: (ctx) => SlotSheet(slot: plot8Slot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(ar.building('farm')), findsOneWidget);
      expect(find.text(ar.building('sawmill')), findsOneWidget);
      expect(find.text(ar.building('quarry')), findsOneWidget);
      expect(find.text(ar.building('iron_mine')), findsNothing);
    });
  });

  group('Batch 22a Item 7: large resource chest names (50k/500k/5m)', () {
    const allLargeKeys = [
      'chest_wheat_50k',
      'chest_wood_50k',
      'chest_stone_50k',
      'chest_dinar_50k',
      'chest_iron_50k',
      'chest_resources_50k',
      'chest_wheat_500k',
      'chest_wood_500k',
      'chest_stone_500k',
      'chest_dinar_500k',
      'chest_iron_500k',
      'chest_resources_500k',
      'chest_wheat_5m',
      'chest_wood_5m',
      'chest_stone_5m',
      'chest_dinar_5m',
      'chest_iron_5m',
      'chest_resources_5m',
    ];

    test('every 50k/500k/5m chest key has localized AR and EN names', () {
      const arS = AppStrings(Locale('ar'));
      const enS = AppStrings(Locale('en'));
      for (final key in allLargeKeys) {
        expect(arS.itemName(key), isNot(key), reason: 'AR missing $key');
        expect(enS.itemName(key), isNot(key), reason: 'EN missing $key');
      }
    });

    testWidgets(
        'InventoryScreen and RewardLines show localized AR and EN chest names, never raw keys',
        (tester) async {
      phone(tester);
      final items = [
        // Test both server-provided names and key-fallback lookup
        const BagItem(
          itemKey: 'chest_wood_50k',
          category: 'resource_chest',
          nameAr: 'chest_wood_50k',
          nameEn: 'chest_wood_50k',
          quantity: 2,
          resources: {'wood': 50000},
        ),
        const BagItem(
          itemKey: 'chest_iron_500k',
          category: 'resource_chest',
          nameAr: 'صندوق حديد (500 ألف)',
          nameEn: 'Iron Chest (500K)',
          quantity: 1,
          resources: {'iron': 500000},
        ),
        const BagItem(
          itemKey: 'chest_resources_5m',
          category: 'resource_chest',
          nameAr: 'صندوق موارد (5 مليون)',
          nameEn: 'Resource Chest (5M)',
          quantity: 1,
          resources: {'wheat': 5000000, 'wood': 5000000},
        ),
      ];
      final cubit = _recordingCubit(testCity(), inventoryItems: items);

      // Bag in Arabic: every tile carries its localized name and tapping it displays it.
      await tester.pumpWidget(
        arabicApp(cubit: cubit, const InventoryScreen()),
      );
      await tester.pumpAndSettle();
      for (final (expected, raw) in [
        ('صندوق خشب (50 ألف)', 'chest_wood_50k'),
        ('صندوق حديد (500 ألف)', 'chest_iron_500k'),
        ('صندوق موارد (5 مليون)', 'chest_resources_5m'),
      ]) {
        final tile = find.byWidgetPredicate(
            (w) => w is ItemTile && w.name == expected);
        expect(tile, findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
        expect(find.text(raw), findsNothing);
      }

      // Bag in English
      await tester.pumpWidget(
        arabicApp(
          locale: const Locale('en'),
          cubit: cubit,
          const InventoryScreen(),
        ),
      );
      await tester.pumpAndSettle();
      for (final (expected, raw) in [
        ('Wood Chest (50K)', 'chest_wood_50k'),
        ('Iron Chest (500K)', 'chest_iron_500k'),
        ('Resource Chest (5M)', 'chest_resources_5m'),
      ]) {
        final tile = find.byWidgetPredicate(
            (w) => w is ItemTile && w.name == expected);
        expect(tile, findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
        expect(find.text(raw), findsNothing);
      }

      // RewardDialog lines in Arabic & English
      const reward = Reward([
        RewardLine(RewardKind.item, 2, key: 'chest_wood_50k'),
        RewardLine(RewardKind.item, 1, key: 'chest_iron_500k'),
        RewardLine(RewardKind.item, 1, key: 'chest_resources_5m'),
      ]);

      await tester.pumpWidget(
        arabicApp(const Scaffold(body: RewardLines(reward: reward))),
      );
      await tester.pumpAndSettle();
      for (final (expected, raw) in [
        ('صندوق خشب (50 ألف)', 'chest_wood_50k'),
        ('صندوق حديد (500 ألف)', 'chest_iron_500k'),
        ('صندوق موارد (5 مليون)', 'chest_resources_5m'),
      ]) {
        final tile = find.byWidgetPredicate(
            (w) => w is ItemTile && w.name == expected);
        expect(tile, findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
        expect(find.text(raw), findsNothing);
      }

      await tester.pumpWidget(
        arabicApp(
          locale: const Locale('en'),
          const Scaffold(body: RewardLines(reward: reward)),
        ),
      );
      await tester.pumpAndSettle();
      for (final (expected, raw) in [
        ('Wood Chest (50K)', 'chest_wood_50k'),
        ('Iron Chest (500K)', 'chest_iron_500k'),
        ('Resource Chest (5M)', 'chest_resources_5m'),
      ]) {
        final tile = find.byWidgetPredicate(
            (w) => w is ItemTile && w.name == expected);
        expect(tile, findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
        expect(find.text(raw), findsNothing);
      }
    });
  });
}
