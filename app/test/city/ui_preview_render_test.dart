import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_badges.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/battle_report_screen.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/reward_dialog.dart';
import 'package:fajr_andalus/features/city/view/scout_report_screen.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

/// Opt-in visual preview renderer at 360x640 with real bundled Cairo fonts and art.
///
/// Skipped during normal `flutter test`. Run explicitly when you want fresh PNGs:
///   flutter test --dart-define=RENDER_PREVIEW=true test/city/ui_preview_render_test.dart
///
/// Outputs PNGs into `<repo>/screenshots/preview/` (gitignored). Override the folder
/// with `--dart-define=PREVIEW_DIR=...`.
const _runPreview = bool.fromEnvironment('RENDER_PREVIEW');
const _previewDir =
    String.fromEnvironment('PREVIEW_DIR', defaultValue: '../screenshots/preview');

class _PreviewCubit extends MockCityCubit {
  _PreviewCubit(this.mailbox, this.bag);
  final MailboxData mailbox;
  final List<BagItem> bag;

  @override
  Future<MailboxData> fetchMail({String? category, int? battleReportId}) async =>
      mailbox;

  @override
  Future<List<BagItem>> fetchInventory() async => bag;
}

Future<void> _loadBundledFonts() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();

  final icons = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
  final iconLoader = FontLoader('MaterialIcons')..addFont(Future.value(icons));
  await iconLoader.load();
}

Future<void> _snap(WidgetTester tester, GlobalKey key, String name) async {
  // Let async asset images and custom painters decode fully before capturing.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 50));

  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.0));
  final bytes = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory(_previewDir);
  if (!dir.existsSync()) dir.createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

Widget _app(Widget child, {CityCubit? cubit, required GlobalKey key}) {
  final material = MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    theme: AppTheme.dark(),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const [
      AppStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  );
  final wrapped = cubit == null
      ? material
      : BlocProvider<CityCubit>.value(value: cubit, child: material);
  return RepaintBoundary(key: key, child: wrapped);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.utc(2026, 12, 29, 10, 42);

  final battleMail = MailItem(
    id: 1,
    category: MailCategory.battle,
    title: 'حصن الريحان',
    createdAt: DateTime.utc(2026, 12, 29, 10, 42),
    expiresAt: DateTime.utc(2027, 1, 12, 10, 42),
    battleReportId: 101,
    attachments: const Reward([]),
    hasAttachments: false,
    data: {
      'outcome': 'victory',
      'side': 'attacker',
      'mode': 'pvp',
      'attacker_name': 'مدينة ثائر',
      'defender_name': 'حصن الريحان',
      'attacker_hero_key': 'tariq_ibn_ziyad',
      'defender_hero_key': 'yusuf_ibn_tashfin',
      'attacker_coords': {'x': 210, 'y': 140},
      'defender_coords': {'x': 212, 'y': 148},
      'attacker': {
        'initial_power': 60000,
        'remaining_power': 50600,
        'initial_total': 60000,
        'wounded_total': 6700,
        'dead_total': 2300,
        'remaining_total': 51000,
        'formation': 'spearhead',
        'stacks': [
          {
            'type': 'infantry',
            'tier': 4,
            'initial': 25000,
            'remaining': 20000,
            'wounded': 3800,
            'dead': 1200,
          },
          {
            'type': 'archer',
            'tier': 4,
            'initial': 20000,
            'remaining': 18000,
            'wounded': 1500,
            'dead': 500,
          },
          {
            'type': 'cavalry',
            'tier': 3,
            'initial': 15000,
            'remaining': 13000,
            'wounded': 1400,
            'dead': 600,
          },
        ],
      },
      'defender': {
        'initial_power': 69300,
        'remaining_power': 11000,
        'initial_total': 48000,
        'wounded_total': 18700,
        'dead_total': 18300,
        'remaining_total': 11000,
        'formation': 'shield_wall',
        'stacks': [
          {
            'type': 'infantry',
            'tier': 3,
            'initial': 22000,
            'remaining': 5000,
            'wounded': 9000,
            'dead': 8000,
          },
          {
            'type': 'archer',
            'tier': 3,
            'initial': 14000,
            'remaining': 3500,
            'wounded': 5500,
            'dead': 5000,
          },
          {
            'type': 'cavalry',
            'tier': 2,
            'initial': 8000,
            'remaining': 1500,
            'wounded': 3000,
            'dead': 3500,
          },
          {
            'type': 'siege',
            'tier': 2,
            'initial': 4000,
            'remaining': 1000,
            'wounded': 1200,
            'dead': 1800,
          },
        ],
      },
      'loot': {
        'wheat': 1200000,
        'wood': 950000,
        'stone': 400000,
        'dinar': 180000,
        'iron': 60000,
      },
      'reasons': [
        {
          'code': 'type_counter',
          'favored': 'attacker',
          'dominant_type': 'infantry',
        },
        {'code': 'formation', 'favored': 'attacker', 'formation': 'spearhead'},
        {
          'code': 'heroes',
          'favored': 'attacker',
          'hero_key': 'tariq_ibn_ziyad',
        },
      ],
      'round_log': [
        {'round': 1, 'attacker_power': 58000, 'defender_power': 42000},
        {'round': 2, 'attacker_power': 55000, 'defender_power': 28000},
        {'round': 3, 'attacker_power': 50600, 'defender_power': 11000},
      ],
    },
  );

  final scoutMail = MailItem(
    id: 2,
    category: MailCategory.scout,
    title: 'حصن الريحان',
    createdAt: DateTime.utc(2026, 12, 29, 10, 40),
    expiresAt: DateTime.utc(2027, 1, 12, 10, 40),
    attachments: const Reward([]),
    hasAttachments: false,
    data: {
      'city_name': 'حصن الريحان',
      'palace_level': 20,
      'x': 212,
      'y': 148,
      'power': 1400000,
      'total_troops': 48000,
      'reinforcement_troops': 6000,
      'resources': {
        'wheat': 2100000,
        'wood': 1400000,
        'stone': 800000,
        'dinar': 300000,
        'iron': 90000,
      },
      'troops_detail': [
        {'type': 'infantry', 'tier': 3, 'count': 22000},
        {'type': 'archer', 'tier': 3, 'count': 14000},
        {'type': 'cavalry', 'tier': 2, 'count': 8000},
        {'type': 'siege', 'tier': 2, 'count': 4000},
      ],
    },
  );

  final mailbox = MailboxData(
    mails: [
      battleMail,
      MailItem(
        id: 3,
        category: MailCategory.battle,
        title: 'قلعة المرية',
        createdAt: DateTime.utc(2026, 12, 29, 9, 15),
        expiresAt: DateTime.utc(2027, 1, 12, 9, 15),
        attachments: const Reward([]),
        hasAttachments: false,
        data: {
          'outcome': 'victory',
          'side': 'defender',
          'mode': 'pvp',
          'attacker_name': 'قلعة المرية',
          'defender_name': 'مدينة ثائر',
          'attacker': {'dead_total': 12400},
          'defender': {'wounded_total': 1200, 'dead_total': 0},
        },
      ),
      MailItem(
        id: 4,
        category: MailCategory.battle,
        title: 'برج الثغر',
        createdAt: DateTime.utc(2026, 12, 28, 18, 0),
        expiresAt: DateTime.utc(2027, 1, 11, 18, 0),
        readAt: DateTime.utc(2026, 12, 28, 19, 0),
        attachments: const Reward([]),
        hasAttachments: false,
        data: {
          'outcome': 'defeat',
          'side': 'defender',
          'mode': 'pvp',
          'attacker_name': 'برج الثغر',
          'defender_name': 'مدينة ثائر',
          'loot': {'wheat': 640000},
        },
      ),
      MailItem(
        id: 5,
        category: MailCategory.battle,
        title: 'معسكر الغزاة الكبير',
        createdAt: DateTime.utc(2026, 12, 28, 14, 0),
        expiresAt: DateTime.utc(2027, 1, 11, 14, 0),
        readAt: DateTime.utc(2026, 12, 28, 15, 0),
        attachments: const Reward([]),
        hasAttachments: false,
        data: {
          'outcome': 'victory',
          'side': 'attacker',
          'mode': 'pve',
          'rally_id': 9,
          'target_label': 'big_raider_camp',
          'loot': {'wheat': 420000},
        },
      ),
      scoutMail,
    ],
    unread: const MailUnreadCounts(total: 3, battle: 2, scout: 1, system: 0),
    unclaimedCount: 0,
  );

  final bag = const [
    BagItem(
      itemKey: 'chest_wheat_small',
      category: 'resource_chest',
      nameAr: 'صندوق قمح صغير',
      nameEn: 'Small Wheat Chest',
      quantity: 5,
      resources: {'wheat': 1000},
    ),
    BagItem(
      itemKey: 'chest_wheat_50k',
      category: 'resource_chest',
      nameAr: 'صندوق قمح (50 ألف)',
      nameEn: 'Wheat Chest (50K)',
      quantity: 35,
      resources: {'wheat': 50000},
    ),
    BagItem(
      itemKey: 'chest_wood_500k',
      category: 'resource_chest',
      nameAr: 'صندوق خشب (500 ألف)',
      nameEn: 'Wood Chest (500K)',
      quantity: 5,
      resources: {'wood': 500000},
    ),
    BagItem(
      itemKey: 'chest_wood_5m',
      category: 'resource_chest',
      nameAr: 'صندوق خشب (5 مليون)',
      nameEn: 'Wood Chest (5M)',
      quantity: 1,
      resources: {'wood': 5000000},
    ),
    BagItem(
      itemKey: 'speedup_5m',
      category: 'speedup',
      nameAr: 'تسريع 5 دقائق',
      nameEn: '5m Speedup',
      quantity: 64,
      minutes: 5,
    ),
    BagItem(
      itemKey: 'speedup_60m',
      category: 'speedup',
      nameAr: 'تسريع ساعة',
      nameEn: '60m Speedup',
      quantity: 21,
      minutes: 60,
    ),
    BagItem(
      itemKey: 'shield_24h',
      category: 'shield',
      nameAr: 'درع 24 ساعة',
      nameEn: '24h Shield',
      quantity: 3,
      hours: 24,
    ),
    BagItem(
      itemKey: 'shield_3d',
      category: 'shield',
      nameAr: 'درع السلام الذهبي',
      nameEn: '3d Peace Shield',
      quantity: 1,
      hours: 72,
    ),
  ];

  testWidgets(
    'render UI-1 screens at 360x640 with real Cairo fonts and art into screenshots/',
    (tester) async {
      await tester.runAsync(_loadBundledFonts);
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final cubit = _PreviewCubit(mailbox, bag);
      whenListen(
        cubit,
        const Stream<CityState>.empty(),
        initialState: CityState(city: testCity({'gold': 28368}), now: now),
      );

      // 1. Battle Report Summary
      var key = GlobalKey();
      await tester.pumpWidget(_app(
        BattleReportScreen(
          mail: battleMail,
          now: now,
          onDelete: () {},
          onShowOnMap: () {},
        ),
        key: key,
      ));
      await _snap(tester, key, '01_battle_summary');
      expect(tester.takeException(), isNull);

      // 2. Battle Report Armies
      await tester.tap(find.text('تفاصيل الجيوش'));
      await tester.pump();
      await _snap(tester, key, '02_battle_armies');
      expect(tester.takeException(), isNull);

      // 3. Battle Log
      key = GlobalKey();
      await tester.pumpWidget(_app(const MailScreen(), cubit: cubit, key: key));
      await tester.pump();
      await tester.pump();
      await _snap(tester, key, '03_battle_log');
      expect(tester.takeException(), isNull);

      // 5. Inventory (with 5M wood chest tapped open)
      key = GlobalKey();
      await tester.pumpWidget(
        _app(const InventoryScreen(), cubit: cubit, key: key),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.bySemanticsLabel(RegExp(r'صندوق خشب \(5 مليون\)')));
      await tester.pump();
      await _snap(tester, key, '05_inventory');
      expect(tester.takeException(), isNull);

      // 23. Scout Report
      key = GlobalKey();
      await tester.pumpWidget(_app(
        ScoutReportScreen(
          mail: scoutMail,
          now: now,
          onDelete: () {},
          onShowOnMap: () {},
        ),
        key: key,
      ));
      await _snap(tester, key, '23_scout_report');
      expect(tester.takeException(), isNull);

      // 30. Reward Dialog
      key = GlobalKey();
      await tester.pumpWidget(_app(
        Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => showRewardDialog(
                  ctx,
                  const Reward([
                    RewardLine(RewardKind.gold, 100),
                    RewardLine(RewardKind.resource, 50000, key: 'wheat'),
                    RewardLine(RewardKind.resource, 50000, key: 'wood'),
                    RewardLine(
                      RewardKind.material,
                      4,
                      key: 'lantern',
                      tier: 'blue',
                    ),
                    RewardLine(RewardKind.anyGem, 3),
                    RewardLine(RewardKind.item, 1, key: 'shield_8h'),
                  ]),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        key: key,
      ));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pump();
      // Let fly-burst animation finish so tiles are unobstructed.
      await tester.pump(const Duration(milliseconds: 1400));
      await _snap(tester, key, '30_reward_dialog');
      expect(tester.takeException(), isNull);
    },
    skip: !_runPreview,
  );

  testWidgets(
    'render UI-2 screens and city states at 360x640 with real Cairo fonts and art into screenshots/',
    (tester) async {
      await tester.runAsync(_loadBundledFonts);
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      City buildPreviewCity({
        required int palaceLevel,
        bool constructingFarm = false,
      }) =>
          testCity({
            'palace_level': palaceLevel,
            'gold': 28368,
            'power': 1425000,
            'rules': {
              'builder_queues': palaceLevel >= 10 ? 2 : 1,
              'second_builder_palace_level': 10,
              'free_finish_seconds': 300,
              'speedup_gold_per_minute': 1,
            },
            'resources': [
              stock('wheat', 1200000, capacity: 4000000),
              stock('wood', 980000, capacity: 4000000),
              stock('stone', 650000, capacity: 4000000),
              stock('dinar', 310000, capacity: 4000000),
              stock('iron', 95000, capacity: 4000000),
            ],
            'buildings': [
              building(
                1,
                'palace',
                palaceLevel,
                next: palaceLevel < 25
                    ? {
                        'level': palaceLevel + 1,
                        'cost': {
                          'wheat': 420000,
                          'wood': 550000,
                          'stone': 210000,
                          if (palaceLevel >= 15) 'iron': 55000,
                        },
                        'seconds': 14400,
                        'power_gain': 420,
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
                  'cost': {'wheat': 180000, 'wood': 220000, 'stone': 750000},
                  'seconds': 7200,
                  'power_gain': 210,
                },
              ),
              building(8, 'forge', 6),
              building(9, 'warehouse', 14),
              building(10, 'mews', 6),
              building(11, 'watchtower', 10),
              building(12, 'wall', 12),
              building(21, 'farm', constructingFarm ? 0 : 10, plot: 1),
              building(22, 'sawmill', 10, plot: 2),
              building(23, 'quarry', 8, plot: 3),
              if (palaceLevel >= 15) building(29, 'iron_mine', 5, plot: 9),
            ],
            'plots': [
              {'plot': 1, 'opens_at_palace': 1, 'building_id': 21},
              {'plot': 2, 'opens_at_palace': 1, 'building_id': 22},
              {'plot': 3, 'opens_at_palace': 1, 'building_id': 23},
              for (var i = 4; i <= 8; i++) {'plot': i, 'opens_at_palace': 1},
              {
                'plot': 9,
                'opens_at_palace': 15,
                'only_type': 'iron_mine',
                if (palaceLevel >= 15) 'building_id': 29,
              },
            ],
            'actions': [
              if (constructingFarm)
                {
                  'id': 901,
                  'building_id': 21,
                  'building_type': 'farm',
                  'to_level': 1,
                  'started_at': now.toIso8601String(),
                  'finishes_at':
                      now.add(const Duration(minutes: 42)).toIso8601String(),
                },
            ],
            'troops': [
              {'type': 'infantry', 'tier': 4, 'count': 25000, 'wounded': 1400},
              {'type': 'archer', 'tier': 3, 'count': 18000, 'wounded': 600},
              {'type': 'cavalry', 'tier': 3, 'count': 12000, 'wounded': 0},
              {'type': 'siege', 'tier': 2, 'count': 4000, 'wounded': 200},
            ],
            'army': {
              'barracks_level': 12,
              'hospital_level': 12,
              'hospital_cap': 5000,
              'batch_cap': 2500,
              'upkeep_per_hour': 2400,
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
                {
                  'tier': 5,
                  'barracks': 22,
                  'cost_mult': 10.0,
                  'seconds': 24.0,
                  'power': 150.0,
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
                  'level': 5,
                  'max_level': 10,
                  'house_level': 1,
                  'x': 0,
                  'y': 0,
                  'effects': {'wheat_production': 0.1},
                  'next': {
                    'level': 6,
                    'requires_house': 10,
                    'cost': {'wheat': 30000, 'wood': 20000},
                    'seconds': 3600,
                    'power_gain': 35,
                    'missing_prereqs': {},
                  },
                },
                {
                  'key': 'forestry',
                  'branch': 'economy',
                  'level': 4,
                  'max_level': 10,
                  'house_level': 1,
                  'x': 1,
                  'y': 0,
                  'effects': {'wood_production': 0.08},
                  'next': {
                    'level': 5,
                    'requires_house': 10,
                    'cost': {'wheat': 24000, 'wood': 24000},
                    'seconds': 2800,
                    'power_gain': 30,
                    'missing_prereqs': {},
                  },
                },
                {
                  'key': 'storage',
                  'branch': 'economy',
                  'level': 3,
                  'max_level': 10,
                  'house_level': 4,
                  'x': 0,
                  'y': 1,
                  'requires': {'agriculture': 3},
                  'effects': {'warehouse_capacity': 0.15},
                  'next': {
                    'level': 4,
                    'requires_house': 12,
                    'cost': {'wheat': 35000, 'stone': 18000},
                    'seconds': 4200,
                    'power_gain': 40,
                    'missing_prereqs': {},
                  },
                },
                {
                  'key': 'masonry',
                  'branch': 'economy',
                  'level': 0,
                  'max_level': 10,
                  'house_level': 6,
                  'x': 1,
                  'y': 1,
                  'requires': {'storage': 4},
                  'effects': {'stone_production': 0.05},
                  'next': {
                    'level': 1,
                    'requires_house': 14,
                    'cost': {'stone': 40000, 'wood': 20000},
                    'seconds': 5400,
                    'power_gain': 50,
                    'missing_prereqs': {'storage': 4},
                  },
                },
              ],
              'actions': [],
            },
          });

      Widget cityWithHud(
        City city, {
        CitySlot? selected,
        bool radial = false,
        Offset? cameraCenter,
      }) =>
          Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: CityIsoScene(
                    state: CityState(city: city, now: now),
                    initialSelectedSlot: selected,
                    initialCameraCenter: cameraCenter,
                    onTapSlot: (_) {},
                    onRadialAction: radial ? (_, __) {} : null,
                  ),
                ),
                Positioned.fill(
                  child: CityHud(
                    state: CityState(city: city, now: now),
                    sideMenuOpen: true,
                    badges: const CityBadges(mail: 3),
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
              ],
            ),
          );

      final city15 = buildPreviewCity(palaceLevel: 15);
      final cubit15 = _PreviewCubit(mailbox, bag);
      whenListen(
        cubit15,
        const Stream<CityState>.empty(),
        initialState: CityState(city: city15, now: now),
      );

      final barracksSlot =
          CityIsoLayout.slots.firstWhere((s) => s.type == 'barracks');

      // 04. Training (Barracks)
      var key = GlobalKey();
      await tester.pumpWidget(_app(
        Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showArmySheet(ctx, initialTab: ArmyTab.train),
              child: const Text('open'),
            ),
          ),
        ),
        cubit: cubit15,
        key: key,
      ));
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await _snap(tester, key, '04_training');
      expect(tester.takeException(), isNull);

      // 33. Hospital (Heal)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showArmySheet(ctx, initialTab: ArmyTab.heal),
              child: const Text('open'),
            ),
          ),
        ),
        cubit: cubit15,
        key: key,
      ));
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await _snap(tester, key, '33_hospital');
      expect(tester.takeException(), isNull);

      // 31. Building upgrade (SlotSheet full-screen)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showSlotSheet(ctx, barracksSlot),
              child: const Text('open'),
            ),
          ),
        ),
        cubit: cubit15,
        key: key,
      ));
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await _snap(tester, key, '31_building_upgrade');
      expect(tester.takeException(), isNull);

      // 32. House of Wisdom
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const ResearchTreeScreen(),
        cubit: cubit15,
        key: key,
      ));
      await _snap(tester, key, '32_house_of_wisdom');
      expect(tester.takeException(), isNull);

      // 06. City with radial buttons around a centered visible building (barracks)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        cityWithHud(city15, selected: barracksSlot, radial: true),
        key: key,
      ));
      await tester.pump();
      await _snap(tester, key, '06_city_radial');
      expect(tester.takeException(), isNull);

      // City palace level 1 + construction_site
      final city1 = buildPreviewCity(palaceLevel: 1, constructingFarm: true);
      key = GlobalKey();
      await tester.pumpWidget(_app(
        cityWithHud(city1),
        key: key,
      ));
      await _snap(tester, key, 'city_palace_1_constructing');
      expect(tester.takeException(), isNull);

      // City palace level 25 + walking people + icons/menu HUD
      final city25 = buildPreviewCity(palaceLevel: 25);
      key = GlobalKey();
      await tester.pumpWidget(_app(
        cityWithHud(city25),
        key: key,
      ));
      await _snap(tester, key, 'city_palace_25_people');
      expect(tester.takeException(), isNull);

      // City courtyard focused around (724, 740) showing walking people on plaza tiles
      key = GlobalKey();
      await tester.pumpWidget(_app(
        cityWithHud(city25, cameraCenter: const Offset(724, 740)),
        key: key,
      ));
      await tester.pump();
      await _snap(tester, key, 'city_people');
      expect(tester.takeException(), isNull);
    },
    skip: !_runPreview,
  );
}
