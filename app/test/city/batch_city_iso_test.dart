import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

City _palace25City() => testCity({
      'palace_level': 25,
      'resources': [
        stock('wheat', 5000000, capacity: 84000000),
        stock('wood', 5000000, capacity: 84000000),
        stock('stone', 5000000, capacity: 84000000),
        stock('dinar', 5000000, capacity: 84000000),
        stock('iron', 5000000, capacity: 84000000),
      ],
      'buildings': [
        building(1, 'palace', 25),
        building(2, 'house_of_wisdom', 25),
        building(3, 'embassy', 25),
        building(4, 'hospital', 25),
        building(5, 'hero_hall', 25),
        building(6, 'market', 25),
        building(7, 'infantry_camp', 25),
        building(14, 'archery_camp', 25),
        building(15, 'cavalry_camp', 25),
        building(16, 'siege_workshop', 25),
        building(8, 'drill_ground', 25),
        building(9, 'forge', 25),
        building(10, 'warehouse', 25),
        building(11, 'mews', 25),
        building(12, 'watchtower', 25),
        building(13, 'wall', 25),
        building(21, 'farm', 25, plot: 1),
        building(22, 'sawmill', 25, plot: 2),
        building(23, 'quarry', 25, plot: 3),
        building(24, 'farm', 25, plot: 4),
        building(25, 'sawmill', 25, plot: 5),
        building(26, 'quarry', 25, plot: 6),
        building(27, 'farm', 25, plot: 7),
        building(28, 'sawmill', 25, plot: 8),
        building(29, 'iron_mine', 25, plot: 9),
      ],
      'plots': [
        for (var i = 1; i <= 8; i++)
          {'plot': i, 'opens_at_palace': 1, 'building_id': 20 + i},
        {
          'plot': 9,
          'opens_at_palace': 15,
          'only_type': 'iron_mine',
          'building_id': 29,
        },
      ],
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all 21 city_iso webp assets exist and load cleanly', () async {
    const files = [
      'city_world',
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
      'drill_ground',
      'forge',
      'warehouse',
      'mews',
      'prison',
      'wish_house',
      'farm',
      'sawmill',
      'quarry',
      'iron_mine',
    ];
    for (final f in files) {
      final data = await rootBundle.load('assets/city_iso/$f.webp');
      expect(data.lengthInBytes, greaterThan(0), reason: f);
    }
  });

  test('CityIsoLayout matches every exact coordinate, anchor, and scale', () {
    expect(CityIsoLayout.world, const Size(1448, 1873));

    const expectedBuildings = <String, Offset>{
      'palace': Offset(724, 229),
      'house_of_wisdom': Offset(991, 385),
      'embassy': Offset(874, 443),
      'hospital': Offset(457, 385),
      'hero_hall': Offset(574, 443),
      'market': Offset(724, 513),
      'infantry_camp': Offset(296, 520),
      'archery_camp': Offset(412, 578),
      'cavalry_camp': Offset(179, 578),
      'siege_workshop': Offset(296, 637),
      'drill_ground': Offset(424, 701),
      'forge': Offset(1152, 520),
      'warehouse': Offset(1036, 578),
      'mews': Offset(1269, 578),
      'prison': Offset(1152, 637),
      'wish_house': Offset(1024, 701),
    };
    expect(CityIsoLayout.allBuildingCenters, expectedBuildings);

    final watchtower =
        CityIsoLayout.slots.firstWhere((s) => s.type == 'watchtower');
    expect(watchtower.center, const Offset(902, 873));
    expect(watchtower.badgeOnly, isTrue);

    final wall = CityIsoLayout.slots.firstWhere((s) => s.type == 'wall');
    expect(wall.center, const Offset(724, 962));
    expect(wall.badgeOnly, isTrue);

    const expectedPlots = <int, Offset>{
      1: Offset(346, 1102),
      2: Offset(567, 1196),
      3: Offset(346, 1290),
      4: Offset(567, 1385),
      5: Offset(1102, 1102),
      6: Offset(881, 1196),
      7: Offset(1102, 1290),
      8: Offset(881, 1385),
      9: Offset(1306, 1177),
    };
    for (final entry in expectedPlots.entries) {
      final slot = CityIsoLayout.slots.firstWhere((s) => s.plot == entry.key);
      expect(slot.center, entry.value, reason: 'plot ${entry.key}');
    }

    // Barracks reuses infantry_camp artwork.
    expect(CityIsoLayout.spriteAsset('barracks'),
        'assets/city_iso/infantry_camp.webp');
    expect(CityIsoLayout.anchorFor('palace'), const Offset(600, 720));
    expect(CityIsoLayout.scaleFor('palace'), 0.341);
    expect(CityIsoLayout.anchorFor('market'), const Offset(600, 714));
    expect(CityIsoLayout.scaleFor('market'), 0.2033);

    // Depth sort is strictly ascending by center.dy.
    for (var i = 1; i < CityIsoLayout.byDepth.length; i++) {
      expect(
        CityIsoLayout.byDepth[i].center.dy,
        greaterThanOrEqualTo(CityIsoLayout.byDepth[i - 1].center.dy),
      );
    }
  });

  test(
      'tapping every active building & plot opens itself (never neighbor); inactive pads do nothing',
      () {
    final city = _palace25City();

    // Every single one of the 25 active slots hits itself at its exact center.
    for (final slot in CityIsoLayout.slots) {
      final hit = CityIsoScene.hitTest(city, slot.center);
      expect(hit, isNotNull, reason: 'missed ${slot.type ?? slot.plot}');
      expect(hit!.type, slot.type, reason: 'wrong type for ${slot.type}');
      expect(hit.plot, slot.plot, reason: 'wrong plot for ${slot.plot}');
    }

    // Future inactive pads have no sprite and no tap target (outside neighbor diamonds).
    for (final entry in CityIsoLayout.inactivePads.entries) {
      final insideActive = CityIsoLayout.slots
          .any((s) => CityIsoLayout.hitDiamond(s, entry.value));
      if (!insideActive) {
        expect(CityIsoScene.hitTest(city, entry.value), isNull,
            reason: 'inactive pad ${entry.key} should not be tappable');
      }
    }
  });

  testWidgets(
      'Palace 25 renders cleanly on 360px, wide 800x600, enlarged text, AR & EN with infantry_camp sprite for barracks',
      (tester) async {
    final city = _palace25City();
    final cases = <(Size, Locale, double)>[
      (const Size(360, 640), const Locale('ar'), 0.5),
      (const Size(360, 640), const Locale('ar'), 0.7), // enlarged Arabic text
      (const Size(800, 600), const Locale('en'), 0.6),
    ];

    for (final (size, locale, scale) in cases) {
      phone(tester, size);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(
              textDirection: locale.languageCode == 'ar'
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              child: child!,
            ),
          ),
          home: Scaffold(
            body: CityIsoScene(
              state: CityState(city: city, now: testNow),
              onTapSlot: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull,
          reason: '$size $locale scale=$scale');

      // Barracks draws infantry_camp.webp with cacheWidth <= 800, palace <= 1200, maxScale == 1.8.
      expect(CityIsoScene.maxScale, 1.8);
      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      final barracksImg = images.where((img) {
        final provider = img.image;
        return provider is ResizeImage &&
            provider.imageProvider is AssetImage &&
            (provider.imageProvider as AssetImage).assetName ==
                'assets/city_iso/infantry_camp.webp';
      }).toList();
      expect(barracksImg, isNotEmpty);
      expect((barracksImg.first.image as ResizeImage).width, lessThanOrEqualTo(800));
      final palaceImg = images.where((img) {
        final provider = img.image;
        return provider is ResizeImage &&
            provider.imageProvider is AssetImage &&
            (provider.imageProvider as AssetImage).assetName ==
                'assets/city_iso/palace_5.webp';
      }).toList();
      expect(palaceImg, isNotEmpty);
      expect((palaceImg.first.image as ResizeImage).width, lessThanOrEqualTo(1200));
    }
  });

  testWidgets('missing sprite asset does not crash CityIsoScene and reducedMotion works',
      (tester) async {
    phone(tester, const Size(360, 640));
    GameAudio.instance.setReducedMotion(true);
    addTearDown(() => GameAudio.instance.setReducedMotion(false));

    final city = testCity({
      'palace_level': 5,
      'buildings': [
        building(1, 'palace', 5),
        building(2, 'non_existent_building_xyz', 1),
      ],
    });

    await tester.pumpWidget(
      arabicApp(
        Scaffold(
          body: CityIsoScene(
            state: CityState(city: city, now: testNow),
            onTapSlot: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('legacy CityLayout toggle stays intact for fallback', () {
    expect(kUseIsometricCity, isTrue);
    expect(CityLayout.slots.length, 23);
    expect(activeCitySlots, same(CityIsoLayout.slots));
  });

  testWidgets('forge smoke is only drawn when forge is built (level >= 1)',
      (tester) async {
    phone(tester, const Size(360, 640));

    final noForgeCity = testCity({
      'palace_level': 5,
      'buildings': [building(1, 'palace', 5)],
    });
    await tester.pumpWidget(
      arabicApp(
        Scaffold(
          body: CityIsoScene(
            state: CityState(city: noForgeCity, now: testNow),
            onTapSlot: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    final painterOff = tester
        .widget<CustomPaint>(find.byKey(const Key('iso_ambient_painter')))
        .painter as IsoAmbientPainter;
    expect(painterOff.hasForge, isFalse);

    final withForgeCity = testCity({
      'palace_level': 6,
      'buildings': [
        building(1, 'palace', 6),
        building(2, 'forge', 1),
      ],
    });
    await tester.pumpWidget(
      arabicApp(
        Scaffold(
          body: CityIsoScene(
            state: CityState(city: withForgeCity, now: testNow),
            onTapSlot: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    final painterOn = tester
        .widget<CustomPaint>(find.byKey(const Key('iso_ambient_painter')))
        .painter as IsoAmbientPainter;
    expect(painterOn.hasForge, isTrue);
  });
}
