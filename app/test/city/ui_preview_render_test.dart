import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/battle_report_screen.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/reward_dialog.dart';
import 'package:fajr_andalus/features/city/view/scout_report_screen.dart';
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
}
