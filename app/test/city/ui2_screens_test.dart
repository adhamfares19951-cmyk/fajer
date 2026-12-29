import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_badges.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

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
          'barracks',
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
            'tiers': [
              {
                'tier': 1,
                'barracks_level': 1,
                'cost': {'wheat': 10, 'wood': 5},
                'seconds': 2,
                'power': 2,
                'load': 10,
                'upkeep': 0.05,
                'heal_cost': {'wheat': 3},
                'heal_seconds': 1,
              },
              {
                'tier': 2,
                'barracks_level': 5,
                'cost': {'wheat': 20, 'wood': 10},
                'seconds': 4,
                'power': 10,
                'load': 12,
                'upkeep': 0.06,
                'heal_cost': {'wheat': 6},
                'heal_seconds': 2,
              },
              {
                'tier': 3,
                'barracks_level': 10,
                'cost': {'wheat': 35, 'wood': 20},
                'seconds': 8,
                'power': 60,
                'load': 14,
                'upkeep': 0.07,
                'heal_cost': {'wheat': 10},
                'heal_seconds': 3,
              },
            ],
          },
          {
            'type': 'archer',
            'beats': 'infantry',
            'weak_to': 'cavalry',
            'tiers': [
              {
                'tier': 1,
                'barracks_level': 1,
                'cost': {'wheat': 8, 'wood': 8},
                'seconds': 2,
                'power': 2,
                'load': 8,
                'upkeep': 0.05,
                'heal_cost': {'wheat': 3},
                'heal_seconds': 1,
              },
            ],
          },
          {
            'type': 'cavalry',
            'beats': 'archer',
            'weak_to': 'infantry',
            'tiers': [
              {
                'tier': 1,
                'barracks_level': 1,
                'cost': {'wheat': 14, 'wood': 6},
                'seconds': 3,
                'power': 2,
                'load': 12,
                'upkeep': 0.06,
                'heal_cost': {'wheat': 4},
                'heal_seconds': 1,
              },
            ],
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
            'next': {
              'level': 5,
              'requires_house': 8,
              'cost': {'wheat': 15000, 'wood': 10000},
              'seconds': 1800,
              'missing_prereqs': [],
            },
          },
          {
            'key': 'forestry',
            'branch': 'economy',
            'level': 3,
            'max_level': 10,
            'next': {
              'level': 4,
              'requires_house': 8,
              'cost': {'wheat': 12000, 'wood': 12000},
              'seconds': 1500,
              'missing_prereqs': [],
            },
          },
          {
            'key': 'storage',
            'branch': 'economy',
            'level': 2,
            'max_level': 10,
            'next': {
              'level': 3,
              'requires_house': 10,
              'cost': {'wheat': 20000, 'stone': 10000},
              'seconds': 2100,
              'missing_prereqs': ['agriculture'],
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
    expect(CityIsoScene.radialActionKeys(city, slotOf('barracks')),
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
        CityIsoLayout.slots.firstWhere((s) => s.type == 'barracks');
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

    // Radial menu renders Kit2RoundButton ring around barracks and fires action.
    expect(find.byKey(const Key('iso_radial_menu')), findsOneWidget);
    expect(find.byKey(const Key('radial_action_train')), findsOneWidget);
    expect(find.byKey(const Key('radial_action_skin')), findsNothing);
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
        CityIsoLayout.slots.firstWhere((s) => s.type == 'barracks');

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
}
