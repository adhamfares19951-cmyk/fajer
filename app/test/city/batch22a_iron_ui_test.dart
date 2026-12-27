import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/core/widgets/currency_icon.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/view/building_sprite.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/requirement_line.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

class _RecordingCityCubit extends MockCityCubit {
  final List<CityDestination> navigated = [];

  @override
  void goTo(CityDestination destination) {
    navigated.add(destination);
  }
}

_RecordingCityCubit _recordingCubit(City city) {
  final cubit = _RecordingCityCubit();
  whenListen(
    cubit,
    const Stream<CityState>.empty(),
    initialState: CityState(city: city, now: testNow),
  );
  return cubit;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Batch 22a iron art assets & ResourceIcon', () {
    test('all three final iron webp images exist and load cleanly', () async {
      const assets = [
        'assets/buildings/iron_mine.webp',
        'assets/map/tile_iron.webp',
        'assets/icons/iron.webp',
      ];
      for (final path in assets) {
        final data = await rootBundle.load(path);
        expect(data.lengthInBytes, greaterThan(0), reason: path);
      }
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
      expect(assets.any((w) => w.assetPath == GameAssetImage.iron), isTrue);

      final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
      expect(
        icons.any((i) => i.icon == Icons.hardware && i.size == 13),
        isTrue,
      );
      expect(icons.any((i) => i.icon == Icons.circle), isFalse);
    });
  });

  group('Batch 22a Plot 9 placement & hit-testing', () {
    testWidgets('tapping Plot 9 opens Plot 9 and never Plot 8', (tester) async {
      const viewport = Size(360, 640);
      phone(tester, viewport);

      final city = testCity({
        'palace_level': 15,
        'buildings': [building(1, 'palace', 15)],
        'plots': [
          {'plot': 8, 'opens_at_palace': 8, 'building_id': null},
          {
            'plot': 9,
            'opens_at_palace': 15,
            'only_type': 'iron_mine',
            'building_id': null,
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
            ),
          ),
        ),
      );
      await tester.pump();

      final slot8 = CityLayout.slots.firstWhere((s) => s.plot == 8);
      final slot9 = CityLayout.slots.firstWhere((s) => s.plot == 9);
      expect(
        slot9.center,
        const Offset(1240 * 2, (1010 + CityLayout.outskirtsOffsetY + 130 * .25) * 2),
      );
      expect(slot9.width, 260);

      // Center the camera on Plot 9 at 0.5x zoom so both Plot 8 and Plot 9 are cleanly in view.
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

      // Tap center of Plot 9's hitbox.
      final p9Center =
          toScreen(slot9.center - Offset(0, slot9.width * 0.45));
      await tester.tapAt(p9Center);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, hasLength(1));
      expect(tapped.last.plot, 9);

      // Tap upper portion of Plot 9 (closest to Plot 8) — still hits Plot 9, not Plot 8.
      final p9Upper =
          toScreen(slot9.center - Offset(0, slot9.width * 0.85));
      await tester.tapAt(p9Upper);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, hasLength(2));
      expect(tapped.last.plot, 9);

      // Tap center of Plot 8 — hits Plot 8.
      final p8Center =
          toScreen(slot8.center - Offset(0, slot8.width * 0.55));
      await tester.tapAt(p8Center);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped.last.plot, 8);
    });
  });

  group('Batch 22a 5-resource HUD, compact numbers & over-capacity', () {
    City fiveResourceCity() => testCity({
          'palace_level': 19,
          'resources': [
            stock('wheat', 3900000, capacity: 1000000), // over capacity
            stock('wood', 70000000, capacity: 84000000),
            stock('stone', 710000, capacity: 3900000),
            stock('dinar', 1200000000, capacity: 2000000000),
            stock('iron', 500000, capacity: 3900000),
          ],
        });

    Widget buildHud(City city, {Locale locale = const Locale('ar')}) {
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

    testWidgets(
        'renders 5 resources on 360px screen with no overflow, Arabic مليون/مليار, and over-capacity color',
        (tester) async {
      phone(tester, const Size(360, 800));
      final city = fiveResourceCity();
      await tester.pumpWidget(buildHud(city, locale: const Locale('ar')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final bars =
          tester.widgetList<GameResourceBar>(find.byType(GameResourceBar)).toList();
      expect(bars, hasLength(5));
      expect(bars[0].overCapacity, isTrue);
      expect(bars[1].overCapacity, isFalse);

      expect(find.text('3.9 مليون'), findsOneWidget);
      expect(find.text('70 مليون'), findsOneWidget);
      expect(find.text('1.2 مليار'), findsOneWidget);
      expect(find.text('500K'), findsOneWidget);

      final wheatText = tester.widget<Text>(find.text('3.9 مليون'));
      expect(wheatText.style?.color, GameResourceBar.overCapacityTextColor);
    });

    testWidgets('English locale uses M and B compact suffixes', (tester) async {
      phone(tester, const Size(360, 800));
      final city = fiveResourceCity();
      await tester.pumpWidget(buildHud(city, locale: const Locale('en')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('3.9M'), findsOneWidget);
      expect(find.text('70M'), findsOneWidget);
      expect(find.text('1.2B'), findsOneWidget);
    });
  });

  group('Batch 22a Warehouse sheet, Palace prerequisites & Plot 9 picker', () {
    testWidgets('Warehouse sheet displays storage capacity & loot protection before and after upgrade',
        (tester) async {
      phone(tester);
      final city = testCity({
        'palace_level': 20,
        'resources': [
          stock('wheat', 5000000, capacity: 3900000),
          stock('wood', 5000000, capacity: 3900000),
          stock('stone', 5000000, capacity: 3900000),
          stock('dinar', 5000000, capacity: 3900000),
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
              builder: (ctx) => SlotSheet(slot: warehouseSlot, hostContext: ctx),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(ar.warehouseCapacity), findsOneWidget);
      expect(find.text(ar.warehouseProtected), findsOneWidget);
      expect(find.text('3.9 مليون ← 7.1 مليون'), findsOneWidget);
      expect(find.text('390K ← 710K'), findsOneWidget);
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

      // Wall Lv 7 is missing; Barracks Lv 7 is satisfied.
      expect(find.text(ar.needsBuilding('wall', 7)), findsOneWidget);
      expect(find.text(ar.needsBuilding('barracks', 7)), findsNothing);

      // Upgrade button is disabled while a prerequisite is missing.
      final upgradeBtn = tester.widget<GameButton>(
        find.widgetWithText(GameButton, ar.upgrade),
      );
      expect(upgradeBtn.onTap, isNull);

      // Tapping Go navigates to the missing building ('wall').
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
}
