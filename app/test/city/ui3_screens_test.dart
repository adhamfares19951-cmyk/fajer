import 'dart:io';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:fajr_andalus/features/city/view/guide_spotlight.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:fajr_andalus/features/city/view/pets_hunt_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

const _en = AppStrings(Locale('en'));

Future<void> _loadCairoFont() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

City _richUi3City({
  bool heroGuideStep = false,
  int forgeLevel = 8,
  bool forgeBusy = false,
  int stone = 500000,
}) =>
    testCity({
      'gold': 25000,
      'power': 1425000,
      'palace_level': 18,
      'resources': [
        stock('wheat', 900000, capacity: 4000000),
        stock('wood', 800000, capacity: 4000000),
        stock('stone', stone, capacity: 4000000),
        stock('dinar', 250000, capacity: 4000000),
        stock('iron', 120000, capacity: 4000000),
      ],
      if (heroGuideStep)
        'tutorial': {
          'active': true,
          'current_step': {
            'key': 'recruit_first_hero',
            'target_hint': 'heroes',
            'ready': false,
          },
        },
      'heroes': {
        'hall_level': 10,
        'level_cap': 30,
        'recruit': {
          'advanced_pity': 22,
          'pity_threshold': 40,
          'summon_seals': 8,
          'universal_shards': 5,
          'legendary_universal_weekly_cap': 10,
          'legendary_universal_weekly_used': 2,
          'hero_of_the_month': 'tariq_ibn_ziyad',
          'free_basic_at':
              testNow.subtract(const Duration(hours: 1)).toIso8601String(),
          'free_advanced_at':
              testNow.subtract(const Duration(hours: 1)).toIso8601String(),
          'banners': [
            {
              'key': 'basic',
              'seal_cost': 1,
              'free_cooldown_hours': 24,
              'odds': {'common': 80, 'rare': 18, 'legendary': 2},
            },
            {
              'key': 'advanced',
              'seal_cost': 2,
              'free_cooldown_hours': 48,
              'odds': {'common': 55, 'rare': 35, 'legendary': 10},
            },
          ],
        },
        'roster': [
          {
            'id': 1,
            'key': 'tariq_ibn_ziyad',
            'rarity': 'legendary',
            'troop_type': 'infantry',
            'specialty': 'infantry_attack',
            'scope': 'march',
            'recruited': true,
            'level': 18,
            'stars': 3,
            'shards': 25,
            'recruit_shards': 10,
            'next_star_shards': 20,
            'level_up_dinar': 1500,
            'stats': {
              'attack': 142,
              'defense': 118,
              'leadership': 136,
              'power': 4200,
            },
            'skills': [
              {
                'key': 'burn_the_ships',
                'stat': 'infantry_attack',
                'value': 0.14,
                'unlock_star': 1,
                'unlocked': true,
              },
              {
                'key': 'jabal_tariq',
                'stat': 'all_defense',
                'value': 0.06,
                'unlock_star': 3,
                'unlocked': true,
              },
              {
                'key': 'conqueror_andalus',
                'stat': 'all_attack',
                'value': 0.05,
                'unlock_star': 5,
                'unlocked': false,
              },
            ],
          },
          {
            'id': 2,
            'key': 'abd_al_mumin_ibn_ali',
            'rarity': 'legendary',
            'troop_type': 'siege',
            'specialty': 'siege_attack',
            'scope': 'march',
            'recruited': true,
            'level': 12,
            'stars': 2,
            'shards': 5,
            'recruit_shards': 10,
            'next_star_shards': 20,
            'level_up_dinar': 1100,
            'stats': {
              'attack': 130,
              'defense': 95,
              'leadership': 112,
              'power': 3400,
            },
            'skills': [
              {
                'key': 'marrakesh_siege',
                'stat': 'siege_attack',
                'value': 0.12,
                'unlock_star': 1,
                'unlocked': true,
              },
              {
                'key': 'almohad_engines',
                'stat': 'siege_defense',
                'value': 0.06,
                'unlock_star': 3,
                'unlocked': false,
              },
              {
                'key': 'wall_shatterer',
                'stat': 'siege_attack',
                'value': 0.05,
                'unlock_star': 5,
                'unlocked': false,
              },
            ],
          },
          {
            'key': 'yusuf_ibn_tashfin',
            'rarity': 'rare',
            'troop_type': 'infantry',
            'specialty': 'infantry_defense',
            'scope': 'march',
            'recruited': false,
            'level': 1,
            'stars': 1,
            'shards': 10,
            'recruit_shards': 10,
            'stats': {
              'attack': 120,
              'defense': 110,
              'leadership': 125,
              'power': 2800,
            },
            'skills': [
              {
                'key': 'zallaqa_shield',
                'stat': 'infantry_defense',
                'value': 0.07,
                'unlock_star': 1,
                'unlocked': false,
              },
              {
                'key': 'desert_resolve',
                'stat': 'wall_defense',
                'value': 0.06,
                'unlock_star': 3,
                'unlocked': false,
              },
              {
                'key': 'iron_discipline',
                'stat': 'all_defense',
                'value': 0.05,
                'unlock_star': 5,
                'unlocked': false,
              },
            ],
          },
          {
            'key': 'ziryab',
            'rarity': 'common',
            'troop_type': 'city',
            'specialty': 'economy',
            'scope': 'city',
            'recruited': false,
            'level': 1,
            'stars': 1,
            'shards': 4,
            'recruit_shards': 10,
            'stats': {
              'attack': 50,
              'defense': 60,
              'leadership': 90,
              'power': 1200,
            },
            'skills': [
              {
                'key': 'cordoba_court',
                'stat': 'dinar_production',
                'value': 0.05,
                'unlock_star': 1,
                'unlocked': false,
              },
              {
                'key': 'andalusian_harvest',
                'stat': 'wheat_production',
                'value': 0.05,
                'unlock_star': 3,
                'unlocked': false,
              },
              {
                'key': 'patron_of_arts',
                'stat': 'dinar_production',
                'value': 0.04,
                'unlock_star': 5,
                'unlocked': false,
              },
            ],
          },
        ],
      },
      'emir': {
        'level': 35,
        'max_level': 100,
        'xp': 6400,
        'xp_next': 10000,
        'energy': 85,
        'max_energy': 100,
        'starter_chest_claimed': false,
        'daily_chest_at':
            testNow.subtract(const Duration(hours: 1)).toIso8601String(),
        'set_counts': {'zahra_builders': 2},
        'loadout_slots': 2,
        'loadout_max_slots': 4,
        'loadout_unlock_gold': 500,
        'loadouts': [
          {'slot_index': 1, 'name': 'طقم البناء', 'slots': {}},
        ],
        'items': [
          {
            'id': 11,
            'set_key': 'zahra_builders',
            'slot_type': 'weapon',
            'quality': 'green',
            'equipped_slot': 'weapon',
            'stats': {
              'construction_speed': 0.0224,
              'warehouse_capacity': 0.024,
            },
            'power': 420,
            'gems': [],
          },
          {
            'id': 12,
            'set_key': 'zahra_builders',
            'slot_type': 'head',
            'quality': 'grey',
            'equipped_slot': 'head',
            'stats': {
              'construction_speed': 0.015,
              'stone_production': 0.012,
            },
            'power': 180,
            'gems': [],
          },
          {
            'id': 13,
            'set_key': 'zahra_builders',
            'slot_type': 'head',
            'quality': 'blue',
            'equipped_slot': null,
            'stats': {
              'construction_speed': 0.036,
              'stone_production': 0.0288,
            },
            'power': 680,
            'gems': [],
          },
          {
            'id': 14,
            'set_key': 'zahra_builders',
            'slot_type': 'weapon',
            'quality': 'grey',
            'equipped_slot': null,
            'stats': {
              'construction_speed': 0.014,
              'warehouse_capacity': 0.015,
            },
            'power': 160,
            'gems': [],
          },
        ],
        'materials': [
          {'material_key': 'lantern', 'quality': 'grey', 'quantity': 8},
          {'material_key': 'map_scroll', 'quality': 'grey', 'quantity': 6},
          {'material_key': 'manuscript', 'quality': 'grey', 'quantity': 3},
          {'material_key': 'bone', 'quality': 'grey', 'quantity': 3},
          {'material_key': 'lantern', 'quality': 'green', 'quantity': 5},
          {'material_key': 'map_scroll', 'quality': 'green', 'quantity': 5},
          {'material_key': 'manuscript', 'quality': 'green', 'quantity': 3},
          {'material_key': 'bone', 'quality': 'green', 'quantity': 3},
        ],
        'gems': [
          {
            'gem_key': 'ruby_infantry',
            'grade': 2,
            'quantity': 4,
            'stat': 'infantry_attack',
            'bonus': 0.04,
          },
        ],
        'skills': {
          'available_points': 4,
          'spent_points': 6,
          'reset_at':
              testNow.subtract(const Duration(days: 1)).toIso8601String(),
          'stage_requirements': {'1': 0, '2': 5, '3': 12},
          'active': [
            {
              'key': 'al_nafir',
              'stage': 1,
              'cooldown_hours': 12,
            },
          ],
          'nodes': [
            {
              'key': 'emir_construction',
              'stage': 1,
              'level': 3,
              'max_level': 5,
              'stat': 'construction_speed',
              'per_level': 0.02,
            },
            {
              'key': 'emir_infantry',
              'stage': 1,
              'level': 3,
              'max_level': 5,
              'stat': 'infantry_attack',
              'per_level': 0.015,
            },
            {
              'key': 'emir_cavalry',
              'stage': 2,
              'level': 0,
              'max_level': 5,
              'stat': 'cavalry_attack',
              'per_level': 0.02,
            },
            {
              'key': 'emir_all_attack',
              'stage': 3,
              'level': 0,
              'max_level': 5,
              'stat': 'all_attack',
              'per_level': 0.02,
            },
          ],
        },
      },
      'forge': {
        'level': forgeLevel,
        'queues': 1,
        'merge_ratio': 4,
        'split_ratio': 3,
        'dismantle_return': 0.5,
        'gem_merge_ratio': 3,
        'actions': [
          if (forgeBusy)
            {
              'id': 71,
              'set_key': 'zahra_builders',
              'slot_type': 'boots',
              'quality': 'grey',
              'started_at': testNow.toIso8601String(),
              'finishes_at':
                  testNow.add(const Duration(minutes: 5)).toIso8601String(),
            },
        ],
        'qualities': [
          {
            'key': 'grey',
            'rank': 1,
            'emir_level': 1,
            'enabled': true,
            'craft_seconds': 600,
            'stone': 500,
            'dinar': 250,
          },
          {
            'key': 'green',
            'rank': 2,
            'emir_level': 10,
            'enabled': true,
            'craft_seconds': 1800,
            'stone': 2000,
            'dinar': 1000,
          },
          {
            'key': 'blue',
            'rank': 3,
            'emir_level': 20,
            'enabled': true,
            'craft_seconds': 5400,
            'stone': 6000,
            'dinar': 3000,
          },
          {
            'key': 'red',
            'rank': 6,
            'emir_level': 60,
            'enabled': false,
            'craft_seconds': 86400,
            'stone': 50000,
            'dinar': 25000,
          },
        ],
        'sets': [
          {
            'key': 'zahra_builders',
            'enemy': 'ruins_exploration',
            'recipe_materials': {
              'manuscript': 1,
              'lantern': 1,
              'bone': 1,
              'map_scroll': 1,
            },
            'set_bonuses': {
              '2': {'construction_speed': 0.04},
              '4': {'stone_production': 0.05, 'wood_production': 0.05},
              '6': {'construction_speed': 0.08},
            },
          },
          {
            'key': 'murabitun',
            'enemy': 'mountain_raiders',
            'recipe_materials': {
              'hilt': 1,
              'bone': 1,
              'fang': 1,
              'map_scroll': 1,
            },
            'set_bonuses': {
              '2': {'all_defense': 0.03},
              '4': {'infantry_attack': 0.04},
              '6': {'all_defense': 0.06, 'wall_defense': 0.05},
            },
          },
        ],
      },
    });

Map<String, dynamic> _petsPayload() => {
      'unlocked': true,
      'wallet': {
        'pet_food': 450,
        'hunt_tokens': 120,
        'weekly_hunt_points': 840,
      },
      'hunt': {'arrows_remaining': 14, 'daily_arrows': 20},
      'pets': [
        {
          'key': 'saker_falcon',
          'unlocked': true,
          'active': true,
          'level': 14,
          'max_level': 60,
          'shards': 0,
          'recruit_shards': 10,
          'next_food_cost': 120,
          'stat': 'march_speed',
          'bonuses': {'march_speed': 0.07},
        },
        {
          'key': 'arabian_horse',
          'unlocked': true,
          'active': false,
          'level': 8,
          'max_level': 60,
          'shards': 0,
          'recruit_shards': 10,
          'next_food_cost': 80,
          'stat': 'cavalry_attack',
          'bonuses': {'cavalry_attack': 0.04},
        },
        {
          'key': 'saluki',
          'unlocked': false,
          'active': false,
          'level': 1,
          'max_level': 60,
          'shards': 10,
          'recruit_shards': 10,
          'stat': 'gather_speed',
          'bonuses': {'gather_speed': 0.001},
        },
      ],
      'shop': [
        {'key': 'pet_food_pack', 'cost_tokens': 50},
      ],
    };

Widget _cairoApp(
  Widget child, {
  required CityCubit cubit,
  Locale locale = const Locale('ar'),
  double textScale = 1.0,
}) =>
    BlocProvider<CityCubit>.value(
      value: cubit,
      child: MaterialApp(
        locale: locale,
        theme: AppTheme.dark(),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: w!,
        ),
        home: child,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('summon_background.webp asset exists and is registered', () {
    expect(File(GameArt.summonBackground).existsSync(), isTrue);
  });

  testWidgets('Screen 7 & 8: Heroes 4-col grid, filters, full-screen detail & actions',
      (tester) async {
    phone(tester, const Size(360, 800));
    final cubit = mockCity(_richUi3City());
    when(() => cubit.levelUpHero('tariq_ibn_ziyad')).thenAnswer((_) async {});
    when(() => cubit.starUpHero('tariq_ibn_ziyad')).thenAnswer((_) async {});
    when(() => cubit.recruitHero('yusuf_ibn_tashfin')).thenAnswer((_) async {});
    when(() => cubit.convertUniversalShards(
          heroKey: 'tariq_ibn_ziyad',
          count: 1,
        )).thenAnswer((_) async {});

    await tester.pumpWidget(arabicApp(const HeroesScreen(), cubit: cubit));
    await tester.pump();

    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(HeroTile), findsNWidgets(4));
    expect(find.text(ar.unrecruitedHeroes), findsOneWidget);

    // Filter to city heroes -> only Ziryab
    await tester.tap(find.text(ar.get('hero_filter_city')));
    await tester.pump();
    expect(find.byType(HeroTile), findsOneWidget);

    // Back to all -> tap Tariq's HeroTile to open full-screen HeroDetailScreen
    await tester.tap(find.text(ar.get('all')));
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(HeroTile).first,
        matching: find.byType(ItemTile),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HeroDetailScreen), findsOneWidget);
    expect(find.byType(GamePanel), findsNothing);
    expect(find.text(ar.heroStatsTab), findsOneWidget);
    expect(find.text(ar.heroSkills), findsOneWidget);

    // Pinned green Level Up and gold Star Up invoke cubit actions
    await tester.tap(find.textContaining(ar.heroLevelUp));
    await tester.pump();
    verify(() => cubit.levelUpHero('tariq_ibn_ziyad')).called(1);

    await tester.tap(find.textContaining(ar.heroStarUp));
    await tester.pump();
    verify(() => cubit.starUpHero('tariq_ibn_ziyad')).called(1);

    // Universal shard conversion asks confirmation before calling cubit
    await tester.tap(find.text(AppStrings.ltr('+1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.get('convert')));
    await tester.pumpAndSettle();
    verify(() => cubit.convertUniversalShards(
          heroKey: 'tariq_ibn_ziyad',
          count: 1,
        )).called(1);

    // Skills tab shows Tariq's skills
    await tester.tap(find.text(ar.heroSkills));
    await tester.pump();
    expect(find.text(ar.heroSkill('burn_the_ships')), findsOneWidget);

    // Unrecruited hero detail exposes Recruit button (pop Tariq's pushed route first)
    Navigator.of(tester.element(find.byType(HeroDetailScreen))).pop();
    await tester.pumpAndSettle();
    await tester.pumpWidget(arabicApp(
      const HeroDetailScreen(
        key: ValueKey('yusuf_detail'),
        heroKey: 'yusuf_ibn_tashfin',
      ),
      cubit: cubit,
    ));
    await tester.pump();
    await tester.tap(find.textContaining(ar.heroSummon));
    await tester.pump();
    verify(() => cubit.recruitHero('yusuf_ibn_tashfin')).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Screen 12: Hero Summon uses 2 buttons only, GuideSpotlight, and reveal dialog',
      (tester) async {
    phone(tester, const Size(360, 800));
    final cubit = mockCity(_richUi3City(heroGuideStep: true));
    when(() => cubit.pullHero(banner: 'basic', free: true)).thenAnswer(
      (_) async => const HeroPullResult(
        banner: 'basic',
        heroKey: 'tariq_ibn_ziyad',
        rarity: 'legendary',
        isDuplicate: false,
        shardsGained: 0,
        advancedPity: 22,
      ),
    );
    when(() => cubit.pullHero(banner: 'advanced', free: false))
        .thenAnswer((_) async => null);

    await tester.pumpWidget(arabicApp(
      const HeroesScreen(initialTab: HeroesTab.recruit),
      cubit: cubit,
    ));
    await tester.pump();

    expect(find.byType(GamePanel), findsNothing);
    // Odds & pity always visible
    expect(find.text(ar.oddsLabel), findsOneWidget);
    expect(find.text(ar.pityLabel), findsOneWidget);
    expect(find.text('22 / 40'), findsOneWidget);
    // GuideSpotlight active on basic banner free pull
    final spotlights = tester
        .widgetList<GuideSpotlight>(find.byType(GuideSpotlight))
        .where((s) => s.active);
    expect(spotlights.length, 1);
    // Only 2 pull buttons (Free + Seals); no x10
    expect(find.byType(GameButton), findsNWidgets(2));
    expect(find.textContaining('×10'), findsNothing);

    // Free pull invokes pullHero and opens unified reveal dialog
    await tester.tap(find.text(ar.freePull));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    verify(() => cubit.pullHero(banner: 'basic', free: true)).called(1);
    expect(find.text(ar.newHeroTitle), findsOneWidget);
    await tester.tap(find.text(ar.ok));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Switch to advanced banner and pull with seals
    await tester.tap(find.text(ar.bannerName('advanced')));
    await tester.pump();
    await tester.tap(find.text(ar.pullSeals(2)));
    await tester.pump();
    verify(() => cubit.pullHero(banner: 'advanced', free: false)).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Screen 9 & 11: Emir slots, titles, loadouts, and circular Skills nodes',
      (tester) async {
    phone(tester, const Size(360, 1200));
    final cubit = mockCity(_richUi3City());
    when(() => cubit.fetchEvents()).thenAnswer((_) async => {
          'titles': [
            {'key': 'banner_bearer', 'unlocked': true, 'equipped': true},
            {'key': 'city_builder', 'unlocked': true, 'equipped': false},
          ],
        });
    when(() => cubit.equipTitle('city_builder')).thenAnswer((_) async => {
          'titles': [
            {'key': 'banner_bearer', 'unlocked': true, 'equipped': false},
            {'key': 'city_builder', 'unlocked': true, 'equipped': true},
          ],
        });
    when(() => cubit.applyLoadout(1)).thenAnswer((_) async {});
    when(() => cubit.activateEmirSkill('al_nafir')).thenAnswer((_) async {});
    when(() => cubit.upgradeEmirSkill('emir_construction'))
        .thenAnswer((_) async {});

    await tester.pumpWidget(arabicApp(
      const EmirForgeScreen(initialTab: EmirForgeTab.emir),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(ItemTile), findsNWidgets(8));
    expect(find.text(ar.betterGear), findsWidgets);
    // Title pill from fetchEvents
    expect(find.text(ar.titleName('banner_bearer')), findsOneWidget);
    await tester.tap(find.text(ar.titleName('banner_bearer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.equip));
    await tester.pumpAndSettle();
    verify(() => cubit.equipTitle('city_builder')).called(1);

    // Apply loadout works
    await tester.tap(find.text(ar.applyLoadout));
    await tester.pump();
    verify(() => cubit.applyLoadout(1)).called(1);

    // Switch to Skills tab
    await tester.tap(find.text(ar.skillsTab));
    await tester.pumpAndSettle();
    expect(find.byType(GamePanel), findsNothing);
    expect(
      find.descendant(
        of: find.byType(Kit2Section),
        matching: find.text(ar.stageLabel(1)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(Kit2Section),
        matching: find.text(ar.stageLabel(2)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(Kit2Section),
        matching: find.text(ar.stageLabel(3)),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text(ar.activateSkill));
    await tester.pump();
    verify(() => cubit.activateEmirSkill('al_nafir')).called(1);

    await tester.tap(find.text(ar.upgrade));
    await tester.pump();
    verify(() => cubit.upgradeEmirSkill('emir_construction')).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Screen 10: Forge set rows, craftable filter, upgrade confirm & TileGrid Inventory',
      (tester) async {
    phone(tester, const Size(360, 1200));
    final cubit = mockCity(_richUi3City());
    when(() => cubit.fetchEvents()).thenAnswer((_) async => const {});
    when(() => cubit.craftItem(
          setKey: any(named: 'setKey'),
          slotType: any(named: 'slotType'),
          quality: any(named: 'quality'),
          baseItemId: any(named: 'baseItemId'),
        )).thenAnswer((_) async {});
    when(() => cubit.claimStarterChest()).thenAnswer((_) async {});
    when(() => cubit.mergeMaterial(
          materialKey: 'lantern',
          quality: 'grey',
        )).thenAnswer((_) async {});

    await tester.pumpWidget(arabicApp(
      const EmirForgeScreen(initialTab: EmirForgeTab.forge),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(GamePanel), findsNothing);
    expect(find.text(ar.setName('zahra_builders')), findsOneWidget);
    expect(find.text(ar.setName('murabitun')), findsOneWidget);

    // Filter "أقدر أصنعها" hides murabitun (missing materials)
    await tester.tap(find.text(ar.canCraftOnly));
    await tester.pump();
    expect(find.text(ar.setName('zahra_builders')), findsOneWidget);
    expect(find.text(ar.setName('murabitun')), findsNothing);

    // Craft grey weapon directly
    await tester.tap(find.text(ar.craft));
    await tester.pump();
    verify(() => cubit.craftItem(
          setKey: 'zahra_builders',
          slotType: 'weapon',
          quality: 'grey',
          baseItemId: null,
        )).called(1);

    // Switch to green quality -> crafting asks confirmation
    await tester.tap(find.text(ar.qualityName('green')));
    await tester.pump();
    await tester.tap(find.text(ar.craft));
    await tester.pumpAndSettle();
    expect(find.text(ar.get('upgrade_gear')), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(GameDialog),
      matching: find.text(ar.craft),
    ));
    await tester.pumpAndSettle();
    verify(() => cubit.craftItem(
          setKey: 'zahra_builders',
          slotType: 'weapon',
          quality: 'green',
          baseItemId: 14,
        )).called(1);

    // Switch to Inventory tab -> TileGrid + merge + starter chest
    await tester.tap(find.text(ar.inventoryTab));
    await tester.pumpAndSettle();
    expect(find.byType(TileGrid), findsOneWidget);
    await tester.tap(find.text(ar.starterChest));
    await tester.pump();
    verify(() => cubit.claimStarterChest()).called(1);

    await tester.tap(find.text(ar.merge4));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(GameDialog),
      matching: find.widgetWithText(GameButton, ar.get('merge')),
    ));
    await tester.pumpAndSettle();
    verify(() => cubit.mergeMaterial(
          materialKey: 'lantern',
          quality: 'grey',
        )).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Screen 7: tapping the hero name opens the detail once, names stay level',
      (tester) async {
    phone(tester, const Size(360, 800));
    final cubit = mockCity(_richUi3City());
    await tester.pumpWidget(arabicApp(const HeroesScreen(), cubit: cubit));
    await tester.pump();

    final heights = tester
        .widgetList(find.byType(HeroTile))
        .map((w) => tester.getSize(find.descendant(
              of: find.byWidget(w),
              matching: find.byType(TwoLineName),
            )))
        .map((size) => size.height)
        .toSet();
    expect(heights, hasLength(1));

    await tester.tap(find.text(ar.hero('abd_al_mumin_ibn_ali')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HeroDetailScreen>(find.byType(HeroDetailScreen)).heroKey,
      'abd_al_mumin_ibn_ali',
    );

    // One tap opened one screen: going back lands on the grid.
    Navigator.of(tester.element(find.byType(HeroDetailScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(HeroDetailScreen, skipOffstage: false), findsNothing);

    // The picture still opens it too, once.
    await tester.tap(find.descendant(
      of: find.byType(HeroTile).first,
      matching: find.byType(ItemTile),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(HeroDetailScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('Screen 8: shard conversion buttons are framed and 44 high',
      (tester) async {
    phone(tester, const Size(360, 800));
    await tester.pumpWidget(arabicApp(
      const HeroDetailScreen(heroKey: 'tariq_ibn_ziyad'),
      cubit: mockCity(_richUi3City()),
    ));
    await tester.pump();
    for (final label in [AppStrings.ltr('+1'), ar.get('all')]) {
      final button = find.widgetWithText(OutlinedButton, label);
      expect(button, findsOneWidget, reason: label);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(button).width, greaterThanOrEqualTo(44));
    }
  });

  group('Screen 10: the set button says why', () {
    Future<void> open(WidgetTester tester, City city) async {
      phone(tester, const Size(360, 1200));
      final cubit = mockCity(city);
      when(() => cubit.fetchEvents()).thenAnswer((_) async => const {});
      await tester.pumpWidget(arabicApp(
        const EmirForgeScreen(initialTab: EmirForgeTab.forge),
        cubit: cubit,
      ));
      await tester.pump();
    }

    Iterable<GameButton> buttons(WidgetTester tester, String label) =>
        tester.widgetList<GameButton>(find.widgetWithText(GameButton, label));

    testWidgets('missing only for the set that lacks something; enemy on every row',
        (tester) async {
      await open(tester, _richUi3City());
      expect(buttons(tester, ar.craft).single.enabled, isTrue);
      expect(buttons(tester, ar.forgeMissing).single.enabled, isFalse);
      expect(find.text(ar.enemyName('ruins_exploration')), findsOneWidget);
      expect(find.text(ar.enemyName('mountain_raiders')), findsOneWidget);
    });

    testWidgets('busy forge', (tester) async {
      await open(tester, _richUi3City(forgeBusy: true));
      final busy = buttons(tester, ar.get('forge_busy_short'));
      expect(busy, hasLength(2));
      expect(busy.any((b) => b.enabled), isFalse);
      expect(find.text(ar.forgeMissing), findsNothing);

      await tester.tap(find.text(ar.canCraftOnly));
      await tester.pump();
      expect(find.text(ar.error('forge_busy')), findsOneWidget);
      expect(find.text(ar.materialsMissing), findsNothing);
    });

    testWidgets('no forge yet', (tester) async {
      await open(tester, _richUi3City(forgeLevel: 0));
      final craft = buttons(tester, ar.craft);
      expect(craft, hasLength(2));
      expect(craft.any((b) => b.enabled), isFalse);
      expect(find.text(ar.forgeMissing), findsNothing);

      await tester.tap(find.text(ar.canCraftOnly));
      await tester.pump();
      expect(find.text(ar.error('no_forge')), findsWidgets);
      expect(find.text(ar.materialsMissing), findsNothing);
    });

    testWidgets('empty filter names resources, base piece or materials',
        (tester) async {
      await open(tester, _richUi3City(stone: 10));
      expect(buttons(tester, ar.forgeMissing), hasLength(2));
      await tester.tap(find.text(ar.canCraftOnly));
      await tester.pump();
      expect(find.text(ar.get('forge_resources_missing')), findsOneWidget);
      expect(find.text(ar.materialsMissing), findsNothing);

      // Green gloves: materials are there, the grey pair is not.
      await open(tester, _richUi3City());
      await tester.tap(find.text(ar.slotName('gloves')));
      await tester.tap(find.text(ar.qualityName('green')));
      await tester.pump();
      expect(find.text(ar.noBaseItem), findsOneWidget);
      expect(find.text(ar.materialsMissing), findsNothing);

      // Blue: no materials at all.
      await tester.tap(find.text(ar.qualityName('blue')));
      await tester.pump();
      expect(find.text(ar.materialsMissing), findsOneWidget);
    });
  });

  test('every bonus the server gives has a name in both languages', () {
    const keys = [
      'infantry_attack', 'infantry_defense', 'cavalry_attack', //
      'cavalry_defense', 'archer_attack', 'archer_defense', 'siege_attack',
      'siege_defense', 'all_attack', 'all_defense', 'wall_defense',
      'hospital_capacity', 'forge_speed', 'gather_speed', 'march_speed',
      'scouting_speed',
    ];
    for (final key in keys) {
      expect(ar.stat(key), isNot(contains('_')), reason: key);
      expect(_en.stat(key), isNot(ar.stat(key)), reason: key);
    }
    expect(ar.petName('saker_falcon'), 'الصقر الحر');
    expect(_en.petName('saker_falcon'), 'Saker Falcon');
  });

  testWidgets('Screen 34: Pets on inside_mews, Feed/Activate/Unlock/GoToHunt & Shop',
      (tester) async {
    phone(tester, const Size(360, 800));
    final cubit = mockCity(_richUi3City());
    when(cubit.fetchPets).thenAnswer((_) async => _petsPayload());
    when(() => cubit.feedPet('saker_falcon'))
        .thenAnswer((_) async => _petsPayload());
    when(() => cubit.activatePet('arabian_horse'))
        .thenAnswer((_) async => _petsPayload());
    when(() => cubit.unlockPet('saluki'))
        .thenAnswer((_) async => _petsPayload());
    when(() => cubit.buyHuntShopItem('pet_food_pack'))
        .thenAnswer((_) async => _petsPayload());

    await tester.pumpWidget(arabicApp(
      const PetsHuntScreen(initialTab: PetsHuntTab.pets),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(GamePanel), findsNothing);
    // Feed active pet
    await tester.tap(find.text(ar.feedPetLabel(120)));
    await tester.pump();
    verify(() => cubit.feedPet('saker_falcon')).called(1);

    // Select arabian_horse -> Activate
    await tester.tap(find.text(ar.petName('arabian_horse')));
    await tester.pump();
    await tester.tap(find.text(ar.activatePetLabel));
    await tester.pump();
    verify(() => cubit.activatePet('arabian_horse')).called(1);

    // Select saluki -> Unlock
    await tester.tap(find.text(ar.petName('saluki')));
    await tester.pump();
    await tester.tap(find.text(ar.unlockPetLabel(10)));
    await tester.pump();
    verify(() => cubit.unlockPet('saluki')).called(1);

    // Gold "روح للصيد" switches to Hunt tab
    await tester.tap(find.text(ar.goToHunt));
    await tester.pump();
    expect(find.textContaining(ar.startHunt), findsOneWidget);

    // Shop tab buy works
    await tester.tap(find.text(ar.tabHuntShop));
    await tester.pump();
    await tester.tap(find.text('50'));
    await tester.pump();
    verify(() => cubit.buyHuntShopItem('pet_food_pack')).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('All UI-3 screens render cleanly at 360x640 with Cairo at 1.3 scale (AR & EN)',
      (tester) async {
    await tester.runAsync(_loadCairoFont);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final cubit = mockCity(_richUi3City());
    when(cubit.fetchEvents).thenAnswer((_) async => {
          'titles': [
            {'key': 'banner_bearer', 'unlocked': true, 'equipped': true},
          ],
        });
    when(cubit.fetchPets).thenAnswer((_) async => _petsPayload());

    final screens = <(String, Widget)>[
      ('07_heroes', const HeroesScreen(initialTab: HeroesTab.roster)),
      ('08_hero_detail', const HeroDetailScreen(heroKey: 'tariq_ibn_ziyad')),
      ('12_summon', const HeroesScreen(initialTab: HeroesTab.recruit)),
      ('09_emir', const EmirForgeScreen(initialTab: EmirForgeTab.emir)),
      ('11_skills', const EmirForgeScreen(initialTab: EmirForgeTab.skills)),
      ('10_forge', const EmirForgeScreen(initialTab: EmirForgeTab.forge)),
      ('10_inv', const EmirForgeScreen(initialTab: EmirForgeTab.inventory)),
      ('34_pets', const PetsHuntScreen(initialTab: PetsHuntTab.pets)),
    ];

    for (final locale in const [Locale('ar'), Locale('en')]) {
      for (final (name, widget) in screens) {
        await tester.pumpWidget(_cairoApp(
          widget,
          cubit: cubit,
          locale: locale,
          textScale: 1.3,
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull,
            reason: '$name (${locale.languageCode}) @ 360x640 scale 1.3');
        expect(find.byType(GamePanel), findsNothing, reason: name);
      }
    }
    expect(_en.goToHunt, 'Go Hunting');
  });
}
