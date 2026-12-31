import 'dart:async';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_badges.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/city_page.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/guide_spotlight.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

Future<void> _loadCairoFonts() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

Widget _realApp(
  Widget child, {
  CityCubit? cubit,
  Locale locale = const Locale('ar'),
  double textScale = 1.3,
}) {
  final app = MaterialApp(
    locale: locale,
    theme: AppTheme.dark(),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const [
      AppStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: c!,
    ),
    home: child,
  );
  return cubit == null
      ? app
      : BlocProvider<CityCubit>.value(value: cubit, child: app);
}

City _stage2City({int palaceLevel = 15, bool constructingFarm = false}) =>
    testCity({
      'palace_level': palaceLevel,
      'gold': 25000,
      'resources': [
        stock('wheat', 850000, capacity: 2000000),
        stock('wood', 720000, capacity: 2000000),
        stock('stone', 540000, capacity: 2000000),
        stock('dinar', 190000, capacity: 2000000),
        stock('iron', 65000, capacity: 2000000),
      ],
      'buildings': [
        building(
          1,
          'palace',
          palaceLevel,
          next: palaceLevel < 25
              ? {
                  'level': palaceLevel + 1,
                  'cost': {'wheat': 120000, 'wood': 180000, 'stone': 90000},
                  'seconds': 7200,
                  'power_gain': 250,
                }
              : null,
        ),
        building(2, 'house_of_wisdom', 12),
        building(3, 'embassy', 10),
        building(4, 'hospital', 12),
        building(5, 'hero_hall', 8),
        building(6, 'market', 8),
        building(
          7,
          'infantry_camp',
          12,
          next: {
            'level': 13,
            'cost': {'wheat': 90000, 'wood': 110000, 'stone': 55000},
            'seconds': 3600,
            'power_gain': 120,
          },
        ),
        building(8, 'forge', 6),
        building(9, 'warehouse', 12),
        building(10, 'mews', 6),
        building(11, 'wall', 12),
        if (constructingFarm)
          building(21, 'farm', 0, plot: 1)
        else
          building(21, 'farm', 10, plot: 1),
      ],
      'plots': [
        {'plot': 1, 'opens_at_palace': 1, 'building_id': 21},
        for (var i = 2; i <= 8; i++) {'plot': i, 'opens_at_palace': 1},
      ],
      'actions': [
        if (constructingFarm)
          {
            'id': 501,
            'building_id': 21,
            'building_type': 'farm',
            'to_level': 1,
            'started_at': testNow.toIso8601String(),
            'finishes_at': testNow.add(const Duration(minutes: 45)).toIso8601String(),
          },
      ],
      'troops': [
        {'type': 'infantry', 'tier': 3, 'count': 12000, 'wounded': 1400},
        {'type': 'archer', 'tier': 3, 'count': 8000, 'wounded': 600},
        {'type': 'cavalry', 'tier': 2, 'count': 4500, 'wounded': 0},
      ],
      'army': {
        'barracks_level': 12,
        'hospital_cap': 5000,
        'batch_cap': 2000,
        'upkeep_per_hour': 1200,
        'types': [
          {
            'type': 'infantry',
            'beats': 'cavalry',
            'weak_to': 'archer',
            'base_cost': {'wheat': 10.0, 'wood': 5.0},
          },
          {
            'type': 'archer',
            'beats': 'infantry',
            'weak_to': 'cavalry',
            'base_cost': {'wheat': 8.0, 'wood': 8.0},
          },
          {
            'type': 'cavalry',
            'beats': 'archer',
            'weak_to': 'infantry',
            'base_cost': {'wheat': 14.0, 'wood': 6.0},
          },
        ],
        'tiers': [
          {
            'tier': 1,
            'barracks': 1,
            'cost_mult': 1.0,
            'seconds': 2.0,
            'power': 0.2,
            'upkeep': 0.05,
          },
          {
            'tier': 2,
            'barracks': 5,
            'cost_mult': 2.0,
            'seconds': 4.0,
            'power': 1.0,
            'upkeep': 0.06,
          },
          {
            'tier': 3,
            'barracks': 10,
            'cost_mult': 3.5,
            'seconds': 8.0,
            'power': 6.0,
            'upkeep': 0.07,
          },
          {
            'tier': 4,
            'barracks': 16,
            'cost_mult': 6.0,
            'seconds': 14.0,
            'power': 30.0,
            'upkeep': 0.08,
          },
        ],
        'train_actions': [],
        'heal_actions': [],
      },
      'research': {
        'house_level': 12,
        'techs': [
          {
            'key': 'agriculture',
            'branch': 'economy',
            'level': 4,
            'max_level': 10,
            'house_level': 1,
            'x': 0,
            'y': 0,
            'effects': {'wheat_production': 0.08},
            'next': {
              'level': 5,
              'requires_house': 8,
              'cost': {'wheat': 15000, 'wood': 10000},
              'seconds': 1800,
              'power_gain': 25,
              'missing_prereqs': {},
            },
          },
          {
            'key': 'forestry',
            'branch': 'economy',
            'level': 3,
            'max_level': 10,
            'house_level': 1,
            'x': 1,
            'y': 0,
            'effects': {'wood_production': 0.06},
            'next': {
              'level': 4,
              'requires_house': 8,
              'cost': {'wheat': 12000, 'wood': 12000},
              'seconds': 1500,
              'power_gain': 20,
              'missing_prereqs': {},
            },
          },
          {
            'key': 'storage',
            'branch': 'economy',
            'level': 2,
            'max_level': 10,
            'house_level': 4,
            'x': 0,
            'y': 1,
            'requires': {'agriculture': 3},
            'effects': {'warehouse_capacity': 0.1},
            'next': {
              'level': 3,
              'requires_house': 10,
              'cost': {'wheat': 20000, 'stone': 10000},
              'seconds': 2100,
              'power_gain': 30,
              'missing_prereqs': {'agriculture': 5},
            },
          },
        ],
        'actions': [],
      },
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Stage 2 assets load cleanly (palace tiers, construction_site, people, menu icons)',
      () async {
    const cityIso = [
      'palace_1',
      'palace_2',
      'palace',
      'palace_4',
      'palace_5',
      'palace_skin_zahra',
      'construction_site',
    ];
    for (final name in cityIso) {
      final data = await rootBundle.load('assets/city_iso/$name.webp');
      expect(data.lengthInBytes, greaterThan(0), reason: name);
    }

    for (final role in ['guard', 'man', 'porter', 'woman']) {
      for (final back in [false, true]) {
        final path = GameArt.peopleWalk(role, back: back);
        final data = await rootBundle.load(path);
        expect(data.lengthInBytes, greaterThan(0), reason: path);
      }
    }

    const menuIcons = [
      'alliance',
      'army',
      'bag',
      'builder',
      'chat',
      'city',
      'events',
      'gifts',
      'heroes',
      'mail',
      'map',
      'power',
      'quests',
      'ranking',
      'search',
      'settings',
      'shop',
      'speedup',
    ];
    for (final key in menuIcons) {
      final path = GameArt.menu(key);
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(0), reason: path);
    }
  });

  test('palaceByLevel and CityIsoLayout.spriteAsset match START.md rules', () {
    expect(GameArt.palaceByLevel(1), 'assets/city_iso/palace_1.webp');
    expect(GameArt.palaceByLevel(5), 'assets/city_iso/palace_1.webp');
    expect(GameArt.palaceByLevel(6), 'assets/city_iso/palace_2.webp');
    expect(GameArt.palaceByLevel(12), 'assets/city_iso/palace_2.webp');
    expect(GameArt.palaceByLevel(13), 'assets/city_iso/palace.webp');
    expect(GameArt.palaceByLevel(19), 'assets/city_iso/palace.webp');
    expect(GameArt.palaceByLevel(20), 'assets/city_iso/palace_4.webp');
    expect(GameArt.palaceByLevel(24), 'assets/city_iso/palace_4.webp');
    expect(GameArt.palaceByLevel(25), 'assets/city_iso/palace_5.webp');
    expect(
      GameArt.palaceByLevel(1, castleSkin: 'zahra_marble'),
      'assets/city_iso/palace_skin_zahra.webp',
    );
    expect(
      CityIsoLayout.spriteAsset('farm', level: 0, constructingNew: true),
      GameArt.constructionSite,
    );
    expect(
      CityIsoLayout.spriteAsset('palace', level: 22),
      'assets/city_iso/palace_4.webp',
    );
  });

  test('radialActionKeys returns only server-supported actions (no skin picker)', () {
    final city = _stage2City(constructingFarm: true);

    CitySlot slotOf(String type) =>
        CityIsoLayout.slots.firstWhere((s) => s.type == type);

    expect(CityIsoScene.radialActionKeys(city, slotOf('palace')),
        ['details', 'upgrade']);
    expect(CityIsoScene.radialActionKeys(city, slotOf('infantry_camp')),
        ['details', 'upgrade', 'train']);
    expect(CityIsoScene.radialActionKeys(city, slotOf('hospital')),
        ['details', 'heal']);
    expect(CityIsoScene.radialActionKeys(city, slotOf('house_of_wisdom')),
        ['details', 'research']);
    expect(CityIsoScene.radialActionKeys(city, slotOf('forge')),
        ['details', 'forge']);
    expect(CityIsoScene.radialActionKeys(city, slotOf('hero_hall')),
        ['details', 'heroes']);
    expect(CityIsoScene.radialActionKeys(city, slotOf('mews')),
        ['details', 'pets']);
    expect(CityIsoScene.radialActionKeys(city, slotOf('embassy')),
        ['details', 'reinforce']);

    final constructingPlot =
        CityIsoLayout.slots.firstWhere((s) => s.plot == 1);
    expect(CityIsoScene.radialActionKeys(city, constructingPlot),
        ['details', 'speedup']);

    final emptyPlot = CityIsoLayout.slots.firstWhere((s) => s.plot == 2);
    expect(CityIsoScene.radialActionKeys(city, emptyPlot), ['build']);
  });

  testWidgets(
      'CityIsoScene shows construction_site, palace by level, walking people (paused under reducedMotion), and radial buttons',
      (tester) async {
    phone(tester, const Size(360, 640));
    final city = _stage2City(palaceLevel: 1, constructingFarm: true);
    final barracks =
        CityIsoLayout.slots.firstWhere((s) => s.type == 'infantry_camp');
    final actions = <(CitySlot, String)>[];

    await tester.pumpWidget(
      _realApp(
        Scaffold(
          body: CityIsoScene(
            state: CityState(city: city, now: testNow),
            initialSelectedSlot: barracks,
            onTapSlot: (_) {},
            onRadialAction: (s, a) => actions.add((s, a)),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    // Palace 1 sprite and construction_site are rendered.
    final assetNames = tester
        .widgetList<Image>(find.byType(Image))
        .map((img) => img.image is ResizeImage
            ? (img.image as ResizeImage).imageProvider
            : img.image)
        .whereType<AssetImage>()
        .map((a) => a.assetName)
        .toSet();
    expect(assetNames, contains('assets/city_iso/palace_1.webp'));
    expect(assetNames, contains(GameArt.constructionSite));

    // People layer is present and ignores pointers.
    expect(find.byKey(const Key('iso_people_layer')), findsOneWidget);
    final peopleLayer =
        tester.widget<IgnorePointer>(find.byKey(const Key('iso_people_layer')));
    expect(peopleLayer.ignoring, isTrue);

    // Radial menu renders Kit2RoundButton ring around barracks, hides other labels,
    // centers the off-edge building, uses coded 'i' + Piece 2 icon assets, and fires action.
    expect(find.byKey(const Key('iso_radial_menu')), findsOneWidget);
    expect(find.byKey(const Key('radial_action_train')), findsOneWidget);
    expect(find.byKey(const Key('radial_action_skin')), findsNothing);
    expect(find.byKey(const Key('radial_details_i')), findsOneWidget);
    // Other building names (e.g. Market / Palace) are hidden while radial is open.
    expect(find.text(ar.building('market')), findsNothing);
    expect(find.text(ar.building('palace')), findsNothing);

    final radialAssets = tester
        .widgetList<GameAssetImage>(find.descendant(
          of: find.byKey(const Key('iso_radial_menu')),
          matching: find.byType(GameAssetImage),
        ))
        .map((w) => w.assetPath)
        .toSet();
    expect(radialAssets, contains(GameArt.war('promote')));
    expect(radialAssets, contains(GameArt.itemPicture('speedup_training')));

    await tester.tap(find.descendant(
      of: find.byKey(const Key('radial_action_train')),
      matching: find.byType(Kit2RoundButton),
    ));
    await tester.pump();
    expect(actions, [(barracks, 'train')]);

    // Reduced motion hides/stops walking people.
    GameAudio.instance.setReducedMotion(true);
    addTearDown(() => GameAudio.instance.setReducedMotion(false));
    await tester.pump();
    expect(find.byKey(const Key('iso_people_layer')), findsNothing);
  });

  testWidgets('CityHud renders icons/menu webp art across bottom, side, and top buttons',
      (tester) async {
    await tester.runAsync(_loadCairoFonts);
    phone(tester, const Size(360, 640));
    final city = _stage2City(constructingFarm: true);

    await tester.pumpWidget(
      _realApp(
        Scaffold(
          body: CityHud(
            state: CityState(city: city, now: testNow),
            sideMenuOpen: true,
            badges: const CityBadges(mail: 2),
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
            onMailTap: () {},
            onRankingsTap: () {},
          ),
        ),
        textScale: 1.0,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final renderedMenuAssets = tester
        .widgetList<GameAssetImage>(find.byType(GameAssetImage))
        .map((w) => w.assetPath)
        .toSet();
    for (final key in [
      'heroes',
      'army',
      'map',
      'alliance',
      'bag',
      'gifts',
      'quests',
      'events',
      'ranking',
      'mail',
      'settings',
      'builder',
    ]) {
      expect(renderedMenuAssets, contains(GameArt.menu(key)), reason: key);
    }
  });

  testWidgets(
      'Screens 4, 31, 32, and 33 render cleanly at 360x640 with Cairo font at textScaler 1.3 (AR & EN)',
      (tester) async {
    await tester.runAsync(_loadCairoFonts);
    phone(tester, const Size(360, 640));
    final city = _stage2City();
    final cubit = mockCity(city);
    final barracksSlot =
        CityIsoLayout.slots.firstWhere((s) => s.type == 'infantry_camp');

    for (final locale in const [Locale('ar'), Locale('en')]) {
      // Screen 4: Training
      await tester.pumpWidget(
        _realApp(
          const Scaffold(body: ArmySheet(initialTab: ArmyTab.train)),
          cubit: cubit,
          locale: locale,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'train $locale');

      // Screen 33: Hospital / Heal
      await tester.pumpWidget(
        _realApp(
          const Scaffold(body: ArmySheet(initialTab: ArmyTab.heal)),
          cubit: cubit,
          locale: locale,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'heal $locale');

      // Screen 31: Building upgrade (full-screen SlotSheet)
      await tester.pumpWidget(
        _realApp(
          Builder(
            builder: (ctx) => Scaffold(
              body: SlotSheet(
                slot: barracksSlot,
                hostContext: ctx,
                fullScreen: true,
              ),
            ),
          ),
          cubit: cubit,
          locale: locale,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'slot $locale');

      // Screen 32: House of Wisdom
      await tester.pumpWidget(
        _realApp(
          const ResearchTreeScreen(),
          cubit: cubit,
          locale: locale,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'research $locale');
    }
  });

  testWidgets(
      'New-player guide leads smoothly from building arrow -> radial GuideSpotlight -> upgrade button',
      (tester) async {
    await tester.runAsync(_loadCairoFonts);
    phone(tester, const Size(360, 640));

    final city = testCity({
      'palace_level': 1,
      'resources': [
        stock('wheat', 50000),
        stock('wood', 50000),
        stock('stone', 50000),
      ],
      'buildings': [
        building(1, 'palace', 1, next: {
          'level': 2,
          'cost': {'wheat': 100, 'wood': 100},
          'seconds': 60,
          'power_gain': 15,
        }),
      ],
      'tutorial': {
        'active': true,
        'completed_steps': 0,
        'total_steps': 10,
        'current_step': {
          'key': 'upgrade_palace_2',
          'target_hint': 'palace',
          'ready': false,
          'progress': 1,
          'target': 2,
          'reward': {'gold': 20},
        },
      },
    });
    final cubit = mockCity(city);
    final rewards = StreamController<Reward>.broadcast();
    final destinations = StreamController<CityDestination>.broadcast();
    addTearDown(() async {
      await rewards.close();
      await destinations.close();
    });
    when(() => cubit.rewards).thenAnswer((_) => rewards.stream);
    when(() => cubit.destinations).thenAnswer((_) => destinations.stream);
    when(() => cubit.clearActionError()).thenReturn(null);
    final palace = city.buildingOfType('palace')!;
    when(() => cubit.upgrade(palace)).thenAnswer((_) async {});

    await tester.pumpWidget(
      _realApp(const CityPage(), cubit: cubit, textScale: 1.0),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Step 1: Guide arrow stands on the Palace.
    final arrow = find.byKey(const Key('guide_building_arrow'));
    expect(arrow, findsOneWidget);
    await tester.tap(arrow);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Step 2: Radial menu opens with GuideSpotlight specifically on 'upgrade'.
    expect(find.byKey(const Key('iso_radial_menu')), findsOneWidget);
    final upgradeSpotlight = tester.widget<GuideSpotlight>(find.descendant(
      of: find.byKey(const Key('radial_action_upgrade')),
      matching: find.byType(GuideSpotlight),
    ));
    expect(upgradeSpotlight.active, isTrue);
    final detailsSpotlight = tester.widget<GuideSpotlight>(find.descendant(
      of: find.byKey(const Key('radial_action_details')),
      matching: find.byType(GuideSpotlight),
    ));
    expect(detailsSpotlight.active, isFalse);

    // Step 3: Tap highlighted 'upgrade' radial button -> opens Upgrade screen with GuideSpotlight on 'ترقية'.
    await tester.tap(find.descendant(
      of: find.byKey(const Key('radial_action_upgrade')),
      matching: find.byType(Kit2RoundButton),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final upgradeBtn = find.widgetWithText(GameButton, ar.upgrade);
    expect(upgradeBtn, findsOneWidget);
    await tester.tap(upgradeBtn);
    await tester.pump();
    verify(() => cubit.upgrade(palace)).called(1);
    expect(tester.takeException(), isNull);
  });

  test('IsoPeopleLayer slices 4 frames at 6 FPS, flips X walking right, and wraps seamlessly at 28s',
      () {
    expect(IsoPeopleLayer.frameCount, 4);
    expect(IsoPeopleLayer.fps, 6.0);
    expect(IsoPeopleLayer.spriteSize, 34.0);
    // 28s * 6fps = 168 frames -> exact multiple of 4 frames, zero jump on wrap.
    expect(IsoPeopleLayer.frameAt(0.0), IsoPeopleLayer.frameAt(1.0));
    expect(IsoPeopleLayer.frameAt(0.0), 0);
    expect(IsoPeopleLayer.frameAt(1.0 / (28.0 * 6.0)), 1);
    expect(IsoPeopleLayer.frameAt(2.0 / (28.0 * 6.0)), 2);
    expect(IsoPeopleLayer.frameAt(3.0 / (28.0 * 6.0)), 3);

    for (final w in IsoPeopleLayer.walkers) {
      expect(w.cycles, greaterThanOrEqualTo(1));
      final p0 = IsoPeopleLayer.poseAt(w, 0.0);
      final p1 = IsoPeopleLayer.poseAt(w, 1.0);
      expect((p0.pos - p1.pos).distance, lessThan(1e-6), reason: w.role);
    }

    final woman = IsoPeopleLayer.walkers.firstWhere((w) => w.role == 'woman');
    // Walking right (first half of cycle) flips horizontally; walking left does not.
    expect(IsoPeopleLayer.poseAt(woman, 0.0).flipX, isTrue);
    expect(IsoPeopleLayer.poseAt(woman, 0.5).flipX, isFalse);
  });
}
