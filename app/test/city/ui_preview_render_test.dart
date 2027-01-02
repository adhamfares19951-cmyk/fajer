import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/l10n/locale_cubit.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/auth/view/login_page.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_badges.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/battle_report_screen.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/pets_hunt_screen.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/reward_dialog.dart';
import 'package:fajr_andalus/features/city/view/scout_report_screen.dart';
import 'package:fajr_andalus/features/city/view/settings_screen.dart';
import 'package:fajr_andalus/features/city/view/shop_vip_screen.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:fajr_andalus/features/city/view/tutorial_banner.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/onboarding/view/loading_screen.dart';
import 'package:fajr_andalus/features/onboarding/view/story_screen.dart';
import 'package:fajr_andalus/features/rally/bloc/war_cubit.dart';
import 'package:fajr_andalus/features/rally/data/rally_models.dart';
import 'package:fajr_andalus/features/rally/view/war_screen.dart';
import 'package:fajr_andalus/features/reinforcement/bloc/reinforcement_cubit.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_models.dart';
import 'package:fajr_andalus/features/reinforcement/view/reinforcement_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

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

class _PreviewWarCubit extends MockCubit<WarState> implements WarCubit {}

class _PreviewReinfCubit extends MockCubit<ReinforcementState>
    implements ReinforcementCubit {}

class _PreviewAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class _PreviewCubit extends MockCityCubit {
  _PreviewCubit(
    this.mailbox,
    this.bag, {
    this.eventsData,
    this.failEvents = false,
    this.shopData,
    this.petsData,
    this.allianceData,
    this.directoryData,
    this.chatPage,
    this.cityRankings,
  });
  final MailboxData mailbox;
  final List<BagItem> bag;
  final Map<String, dynamic>? eventsData;
  final bool failEvents;
  final Map<String, dynamic>? shopData;
  final Map<String, dynamic>? petsData;
  final Map<String, dynamic>? allianceData;
  final Map<String, dynamic>? directoryData;
  final AllianceChatPage? chatPage;
  final RankingBoard? cityRankings;

  @override
  Future<Map<String, dynamic>> fetchMapChunk({int? x, int? y}) async =>
      _previewMapChunk;

  @override
  Future<MailboxData> fetchMail({String? category, int? battleReportId}) async =>
      mailbox;

  @override
  Future<List<BagItem>> fetchInventory() async => bag;

  @override
  Future<Map<String, dynamic>> fetchEvents() async {
    if (failEvents) {
      throw const ApiException(message: 'network');
    }
    return eventsData ?? const {};
  }

  @override
  Future<Map<String, dynamic>> fetchShop() async => shopData ?? const {};

  @override
  Future<PlayerSettings> fetchSettings() async => const PlayerSettings(
        notifications: {'attack': true, 'build': true},
      );

  @override
  Future<Map<String, dynamic>> fetchPets() async => petsData ?? const {};

  @override
  Future<Map<String, dynamic>?> fetchMyAlliance() async => allianceData;

  @override
  Future<Map<String, dynamic>> fetchAlliances({String? q}) async =>
      directoryData ?? const {'alliances': [], 'rules': {}};

  @override
  Future<AllianceChatPage> fetchAllianceChat({
    int? afterId,
    int? beforeId,
    int? limit,
  }) async =>
      chatPage ??
      const AllianceChatPage(
        messages: [],
        hasMore: false,
        nextBeforeId: null,
        lastScannedId: 0,
        pollIntervalSeconds: 5,
        maxLength: 300,
      );

  @override
  Future<RankingBoard> fetchRankings({String type = 'cities'}) async =>
      cityRankings ??
      RankingBoard(type: type, limit: 50, entries: const []);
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

Widget _app(
  Widget child, {
  CityCubit? cubit,
  AuthCubit? authCubit,
  LocaleCubit? localeCubit,
  double textScale = 1.0,
  required GlobalKey key,
}) {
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
    builder: textScale == 1.0
        ? null
        : (context, w) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: w!,
            ),
    home: child,
  );
  final providers = <BlocProvider>[
    if (cubit != null) BlocProvider<CityCubit>.value(value: cubit),
    if (authCubit != null) BlocProvider<AuthCubit>.value(value: authCubit),
    if (localeCubit != null)
      BlocProvider<LocaleCubit>.value(value: localeCubit),
  ];
  final wrapped = providers.isEmpty
      ? material
      : MultiBlocProvider(providers: providers, child: material);
  return RepaintBoundary(key: key, child: wrapped);
}

Map<String, dynamic> _mapTile(int x, int y, String type, int level,
        {Map<String, dynamic> data = const {}, Map<String, dynamic>? city}) =>
    {
      'id': x * 1000 + y,
      'x': x,
      'y': y,
      'type': type,
      'level': level,
      'remaining': 185000,
      'data': data,
      'city': city,
    };

Map<String, dynamic> _mapCity(int id, String name, int palace,
        {bool mine = false, bool ally = false, bool shielded = false}) =>
    {
      'id': id,
      'name': name,
      'palace_level': palace,
      'power': 128400,
      'is_mine': mine,
      'is_ally': ally,
      'alliance_tag': ally ? 'FJR' : 'QRT',
      'shielded': shielded,
    };

/// A block of the mountains, where the ground used to swallow the castles.
final _previewMapChunk = <String, dynamic>{
  'map_size': 500,
  'radius': 6,
  'center_x': 100,
  'center_y': 100,
  'tiles': [
    _mapTile(100, 100, 'city', 12, city: _mapCity(1, 'غرناطة', 12, mine: true)),
    _mapTile(103, 105, 'city', 9, city: _mapCity(2, 'فرسان إشبيلية', 9, ally: true)),
    _mapTile(97, 98, 'city', 17, city: _mapCity(3, 'طليطلة', 17, shielded: true)),
    _mapTile(103, 101, 'enemy', 4, data: {'enemy_key': 'bandits'}),
    _mapTile(100, 102, 'resource', 5, data: {'resource': 'wood'}),
    _mapTile(104, 103, 'big_raider_camp', 3),
  ],
};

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
          CityIsoLayout.slots.firstWhere((s) => s.type == 'infantry_camp');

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

  testWidgets(
    'render UI-3 screens (07..12, 34, reveal) at 360x640 with real Cairo fonts and art',
    (tester) async {
      await tester.runAsync(_loadBundledFonts);
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final ui3City = testCity({
        'palace_level': 20,
        'gold': 28368,
        'power': 1425000,
        'resources': [
          stock('wheat', 1200000, capacity: 4000000),
          stock('wood', 980000, capacity: 4000000),
          stock('stone', 650000, capacity: 4000000),
          stock('dinar', 310000, capacity: 4000000),
          stock('iron', 95000, capacity: 4000000),
        ],
        'heroes': {
          'hall_level': 12,
          'level_cap': 40,
          'recruit': {
            'advanced_pity': 26,
            'pity_threshold': 40,
            'summon_seals': 12,
            'universal_shards': 8,
            'legendary_universal_weekly_cap': 10,
            'legendary_universal_weekly_used': 3,
            'hero_of_the_month': 'tariq_ibn_ziyad',
            'free_basic_at':
                now.subtract(const Duration(hours: 2)).toIso8601String(),
            'free_advanced_at':
                now.subtract(const Duration(hours: 2)).toIso8601String(),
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
              'level': 28,
              'stars': 4,
              'shards': 24,
              'recruit_shards': 10,
              'next_star_shards': 30,
              'level_up_dinar': 4500,
              'stats': {
                'attack': 186,
                'defense': 142,
                'leadership': 168,
                'power': 6400,
              },
              'skills': [
                {
                  'key': 'burn_the_ships',
                  'stat': 'infantry_attack',
                  'value': 0.16,
                  'unlock_star': 1,
                  'unlocked': true,
                },
                {
                  'key': 'jabal_tariq',
                  'stat': 'all_defense',
                  'value': 0.07,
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
              'key': 'al_mansur',
              'rarity': 'legendary',
              'troop_type': 'cavalry',
              'specialty': 'cavalry_attack',
              'scope': 'march',
              'recruited': true,
              'level': 24,
              'stars': 3,
              'shards': 12,
              'recruit_shards': 10,
              'next_star_shards': 20,
              'level_up_dinar': 3200,
              'stats': {
                'attack': 170,
                'defense': 128,
                'leadership': 150,
                'power': 5200,
              },
              'skills': [
                {
                  'key': 'summer_campaign',
                  'stat': 'cavalry_attack',
                  'value': 0.14,
                  'unlock_star': 1,
                  'unlocked': true,
                },
                {
                  'key': 'unbroken_charge',
                  'stat': 'all_attack',
                  'value': 0.06,
                  'unlock_star': 3,
                  'unlocked': true,
                },
                {
                  'key': 'victorious_standard',
                  'stat': 'cavalry_attack',
                  'value': 0.05,
                  'unlock_star': 5,
                  'unlocked': false,
                },
              ],
            },
            {
              'id': 3,
              'key': 'musa_ibn_nusayr',
              'rarity': 'rare',
              'troop_type': 'city',
              'specialty': 'training',
              'scope': 'city',
              'recruited': true,
              'level': 20,
              'stars': 3,
              'shards': 8,
              'recruit_shards': 10,
              'next_star_shards': 20,
              'level_up_dinar': 2100,
              'stats': {
                'attack': 140,
                'defense': 115,
                'leadership': 130,
                'power': 3900,
              },
              'skills': [
                {
                  'key': 'grand_muster',
                  'stat': 'training_speed',
                  'value': 0.09,
                  'unlock_star': 1,
                  'unlocked': true,
                },
                {
                  'key': 'campaign_logistics',
                  'stat': 'hospital_capacity',
                  'value': 0.06,
                  'unlock_star': 3,
                  'unlocked': true,
                },
                {
                  'key': 'supreme_rally',
                  'stat': 'training_speed',
                  'value': 0.05,
                  'unlock_star': 5,
                  'unlocked': false,
                },
              ],
            },
            {
              'id': 4,
              'key': 'abd_al_mumin_ibn_ali',
              'rarity': 'legendary',
              'troop_type': 'siege',
              'specialty': 'siege_attack',
              'scope': 'march',
              'recruited': true,
              'level': 22,
              'stars': 3,
              'shards': 9,
              'recruit_shards': 10,
              'next_star_shards': 20,
              'level_up_dinar': 2600,
              'stats': {
                'attack': 162,
                'defense': 104,
                'leadership': 138,
                'power': 4600,
              },
              'skills': [
                {
                  'key': 'marrakesh_siege',
                  'stat': 'siege_attack',
                  'value': 0.14,
                  'unlock_star': 1,
                  'unlocked': true,
                },
                {
                  'key': 'almohad_engines',
                  'stat': 'siege_defense',
                  'value': 0.06,
                  'unlock_star': 3,
                  'unlocked': true,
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
              'shards': 7,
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
              'key': 'abd_al_rahman_i',
              'rarity': 'legendary',
              'troop_type': 'city',
              'specialty': 'all_command',
              'scope': 'city',
              'recruited': false,
              'level': 1,
              'stars': 1,
              'shards': 4,
              'recruit_shards': 10,
              'stats': {
                'attack': 80,
                'defense': 95,
                'leadership': 130,
                'power': 2200,
              },
              'skills': [
                {
                  'key': 'falcon_of_quraysh',
                  'stat': 'all_attack',
                  'value': 0.07,
                  'unlock_star': 1,
                  'unlocked': false,
                },
                {
                  'key': 'emirate_banner',
                  'stat': 'all_defense',
                  'value': 0.07,
                  'unlock_star': 3,
                  'unlocked': false,
                },
                {
                  'key': 'cordoba_legacy',
                  'stat': 'all_attack',
                  'value': 0.06,
                  'unlock_star': 5,
                  'unlocked': false,
                },
              ],
            },
            {
              'key': 'abbas_ibn_firnas',
              'rarity': 'rare',
              'troop_type': 'city',
              'specialty': 'research',
              'scope': 'city',
              'recruited': false,
              'level': 1,
              'stars': 1,
              'shards': 6,
              'recruit_shards': 10,
              'stats': {
                'attack': 65,
                'defense': 75,
                'leadership': 105,
                'power': 1600,
              },
              'skills': [
                {
                  'key': 'wings_of_cordoba',
                  'stat': 'research_speed',
                  'value': 0.06,
                  'unlock_star': 1,
                  'unlocked': false,
                },
                {
                  'key': 'crystal_optics',
                  'stat': 'healing_speed',
                  'value': 0.06,
                  'unlock_star': 3,
                  'unlocked': false,
                },
                {
                  'key': 'polymath_genius',
                  'stat': 'research_speed',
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
              'shards': 3,
              'recruit_shards': 10,
              'stats': {
                'attack': 55,
                'defense': 65,
                'leadership': 95,
                'power': 1400,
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
          'level': 42,
          'max_level': 100,
          'xp': 7400,
          'xp_next': 10000,
          'energy': 92,
          'max_energy': 100,
          'starter_chest_claimed': false,
          'daily_chest_at':
              now.subtract(const Duration(hours: 1)).toIso8601String(),
          'set_counts': {'zahra_builders': 4, 'murabitun': 2},
          'loadout_slots': 2,
          'loadout_max_slots': 4,
          'loadout_unlock_gold': 500,
          'loadouts': [
            {'slot_index': 1, 'name': 'طقم البناء', 'slots': {}},
            {'slot_index': 2, 'name': 'طقم الحرب', 'slots': {}},
          ],
          'items': [
            {
              'id': 1,
              'set_key': 'zahra_builders',
              'slot_type': 'head',
              'quality': 'blue',
              'equipped_slot': 'head',
              'stats': {
                'construction_speed': 0.036,
                'stone_production': 0.0288,
              },
              'power': 680,
              'gems': [],
            },
            {
              'id': 2,
              'set_key': 'murabitun',
              'slot_type': 'chest',
              'quality': 'purple',
              'equipped_slot': 'chest',
              'stats': {
                'all_defense': 0.051,
                'hospital_capacity': 0.0408,
              },
              'power': 960,
              'gems': [],
            },
            {
              'id': 3,
              'set_key': 'murabitun',
              'slot_type': 'weapon',
              'quality': 'gold',
              'equipped_slot': 'weapon',
              'stats': {
                'infantry_attack': 0.072,
                'all_defense': 0.0384,
              },
              'power': 1520,
              'gems': [],
            },
            {
              'id': 4,
              'set_key': 'zahra_builders',
              'slot_type': 'gloves',
              'quality': 'green',
              'equipped_slot': 'gloves',
              'stats': {
                'construction_speed': 0.0288,
                'stone_production': 0.016,
              },
              'power': 380,
              'gems': [],
            },
            {
              'id': 5,
              'set_key': 'zahra_builders',
              'slot_type': 'boots',
              'quality': 'green',
              'equipped_slot': 'boots',
              'stats': {
                'construction_speed': 0.0192,
                'wood_production': 0.0224,
              },
              'power': 400,
              // Two stones in one piece, so the slot tile shows them without opening it.
              'gems': [
                {
                  'socket': 0,
                  'gem_key': 'ruby',
                  'grade': 3,
                  'stat': 'attack',
                  'bonus': 0.012,
                },
                {
                  'socket': 1,
                  'gem_key': 'topaz',
                  'grade': 2,
                  'stat': 'defense',
                  'bonus': 0.009,
                },
              ],
            },
            {
              'id': 6,
              'set_key': 'zahra_builders',
              'slot_type': 'accessory',
              'quality': 'blue',
              'equipped_slot': 'accessory_1',
              'stats': {
                'construction_speed': 0.0336,
                'warehouse_capacity': 0.0288,
              },
              'power': 640,
              'gems': [],
            },
            {
              'id': 7,
              'set_key': 'zahra_builders',
              'slot_type': 'gloves',
              'quality': 'purple',
              'equipped_slot': null,
              'stats': {
                'construction_speed': 0.0612,
                'stone_production': 0.034,
              },
              'power': 920,
              'gems': [],
            },
          ],
          'materials': [
            {'material_key': 'lantern', 'quality': 'grey', 'quantity': 12},
            {'material_key': 'map_scroll', 'quality': 'grey', 'quantity': 8},
            {'material_key': 'hilt', 'quality': 'grey', 'quantity': 6},
            {'material_key': 'manuscript', 'quality': 'grey', 'quantity': 4},
            {'material_key': 'bone', 'quality': 'grey', 'quantity': 5},
          ],
          'gems': [
            {
              'gem_key': 'ruby_infantry',
              'grade': 3,
              'quantity': 4,
              'stat': 'infantry_attack',
              'bonus': 0.06,
            },
          ],
          'skills': {
            'available_points': 6,
            'spent_points': 10,
            'reset_at': now.subtract(const Duration(days: 1)).toIso8601String(),
            'stage_requirements': {'1': 0, '2': 5, '3': 12},
            'active': [
              {'key': 'al_nafir', 'stage': 1, 'cooldown_hours': 12},
            ],
            'nodes': [
              {
                'key': 'emir_construction',
                'stage': 1,
                'level': 4,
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
                'key': 'emir_training',
                'stage': 1,
                'level': 3,
                'max_level': 5,
                'stat': 'training_speed',
                'per_level': 0.015,
              },
              {
                'key': 'emir_cavalry',
                'stage': 2,
                'level': 2,
                'max_level': 5,
                'stat': 'cavalry_attack',
                'per_level': 0.02,
              },
              {
                'key': 'emir_archer',
                'stage': 2,
                'level': 1,
                'max_level': 5,
                'stat': 'archer_attack',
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
          'level': 10,
          'queues': 1,
          'merge_ratio': 4,
          'split_ratio': 3,
          'dismantle_return': 0.5,
          'gem_merge_ratio': 3,
          'actions': [],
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
              'key': 'purple',
              'rank': 4,
              'emir_level': 30,
              'enabled': true,
              'craft_seconds': 14400,
              'stone': 18000,
              'dinar': 9000,
            },
            {
              'key': 'gold',
              'rank': 5,
              'emir_level': 40,
              'enabled': true,
              'craft_seconds': 43200,
              'stone': 50000,
              'dinar': 25000,
            },
            {
              'key': 'red',
              'rank': 6,
              'emir_level': 60,
              'enabled': false,
              'craft_seconds': 86400,
              'stone': 100000,
              'dinar': 50000,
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
            {
              'key': 'cordoba_scholars',
              'enemy': 'caravan_events',
              'recipe_materials': {
                'manuscript': 1,
                'map_scroll': 1,
                'lantern': 1,
                'fang': 1,
              },
              'set_bonuses': {
                '2': {'research_speed': 0.04},
                '4': {'dinar_production': 0.06, 'wheat_production': 0.05},
                '6': {'research_speed': 0.08},
              },
            },
          ],
        },
      });

      final ui3Cubit = _PreviewCubit(
        mailbox,
        bag,
        eventsData: {
          'titles': [
            {'key': 'banner_bearer', 'unlocked': true, 'equipped': true},
            {'key': 'city_builder', 'unlocked': true, 'equipped': false},
          ],
        },
        petsData: {
          'unlocked': true,
          'wallet': {
            'pet_food': 480,
            'hunt_tokens': 160,
            'weekly_hunt_points': 1240,
          },
          'hunt': {'arrows_remaining': 14, 'daily_arrows': 20},
          'pets': [
            {
              'key': 'saker_falcon',
              'unlocked': true,
              'active': true,
              'level': 18,
              'max_level': 60,
              'shards': 0,
              'recruit_shards': 10,
              'next_food_cost': 120,
              'stat': 'scouting_speed',
              'bonuses': {'scouting_speed': 0.028},
            },
            {
              'key': 'arabian_horse',
              'unlocked': true,
              'active': false,
              'level': 12,
              'max_level': 60,
              'shards': 0,
              'recruit_shards': 10,
              'next_food_cost': 90,
              'stat': 'march_speed',
              'bonuses': {'march_speed': 0.022},
            },
            {
              'key': 'saluki',
              'unlocked': false,
              'active': false,
              'level': 1,
              'max_level': 60,
              'shards': 6,
              'recruit_shards': 10,
              'stat': 'gather_speed',
              'bonuses': {'gather_speed': 0.001},
            },
            {
              'key': 'andalusian_lynx',
              'unlocked': false,
              'active': false,
              'level': 1,
              'max_level': 60,
              'shards': 3,
              'recruit_shards': 10,
              'stat': 'cavalry_attack',
              'bonuses': {'cavalry_attack': 0.001},
            },
            {
              'key': 'desert_eagle',
              'unlocked': false,
              'active': false,
              'level': 1,
              'max_level': 60,
              'shards': 2,
              'recruit_shards': 10,
              'stat': 'archer_attack',
              'bonuses': {'archer_attack': 0.001},
            },
          ],
          'shop': [
            {'key': 'pet_food_pack', 'cost_tokens': 50},
          ],
        },
      );
      whenListen(
        ui3Cubit,
        const Stream<CityState>.empty(),
        initialState: CityState(city: ui3City, now: now),
      );

      // 07. Heroes Roster (4-col HeroTile + unrecruited section)
      var key = GlobalKey();
      await tester.pumpWidget(_app(
        const HeroesScreen(initialTab: HeroesTab.roster),
        cubit: ui3Cubit,
        key: key,
      ));
      await _snap(tester, key, '07_heroes');
      expect(tester.takeException(), isNull);

      // 08. Hero Detail (full-screen on inside_hero_hall)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const HeroDetailScreen(heroKey: 'tariq_ibn_ziyad'),
        cubit: ui3Cubit,
        key: key,
      ));
      await _snap(tester, key, '08_hero_detail');
      expect(tester.takeException(), isNull);

      // 12. Hero Summon (summon_background + hero of the month + odds + pity + 2 buttons)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const HeroesScreen(initialTab: HeroesTab.recruit),
        cubit: ui3Cubit,
        key: key,
      ));
      await _snap(tester, key, '12_summon');
      expect(tester.takeException(), isNull);

      // 12b. Summon Reveal Dialog (Kit2 unified congrats style)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => showHeroPullReveal(
                  ctx,
                  const HeroPullResult(
                    banner: 'advanced',
                    heroKey: 'tariq_ibn_ziyad',
                    rarity: 'legendary',
                    isDuplicate: false,
                    shardsGained: 0,
                    advancedPity: 0,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        cubit: ui3Cubit,
        key: key,
      ));
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await _snap(tester, key, '12b_summon_reveal');
      expect(tester.takeException(), isNull);

      // 09. Emir (inside_palace + 8 ItemTiles + title + XP + loadouts)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const EmirForgeScreen(initialTab: EmirForgeTab.emir),
        cubit: ui3Cubit,
        key: key,
      ));
      await tester.pump();
      await tester.pump();
      await _snap(tester, key, '09_emir');
      expect(tester.takeException(), isNull);

      // 11. Emir Skills (active + circular nodes by stage 1/2/3 + bottom detail)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const EmirForgeScreen(initialTab: EmirForgeTab.skills),
        cubit: ui3Cubit,
        key: key,
      ));
      await tester.pump();
      await _snap(tester, key, '11_emir_skills');
      expect(tester.takeException(), isNull);

      // 10. Forge (inside_forge + slots + quality + craftable filter + set rows)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const EmirForgeScreen(initialTab: EmirForgeTab.forge),
        cubit: ui3Cubit,
        key: key,
      ));
      await tester.pump();
      await _snap(tester, key, '10_forge');
      expect(tester.takeException(), isNull);

      // 34. Pets & Hunt (My Pets on inside_mews + progress + skills + pet row + pinned buttons)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const PetsHuntScreen(initialTab: PetsHuntTab.pets),
        cubit: ui3Cubit,
        key: key,
      ));
      await tester.pump();
      await tester.pump();
      await _snap(tester, key, '34_pets_hunt');
      expect(tester.takeException(), isNull);
    },
    skip: !_runPreview,
  );

  testWidgets(
    'render UI-4 previews at 360x640 with Cairo font',
    (tester) async {
      await _loadBundledFonts();
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final ui4City = testCity({
        'id': 1,
        'name': 'مدينة ثائر',
        'gold': 4850,
        'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
        'buildings': [
          building(1, 'palace', 21),
          building(2, 'barracks', 18),
          building(3, 'hospital', 15),
          building(4, 'embassy', 15),
        ],
        'troops': [
          {'type': 'infantry', 'tier': 4, 'count': 25000, 'wounded': 1200},
          {'type': 'cavalry', 'tier': 4, 'count': 18000, 'wounded': 0},
          {'type': 'archer', 'tier': 3, 'count': 14000, 'wounded': 400},
          {'type': 'siege', 'tier': 2, 'count': 2500, 'wounded': 0},
        ],
        'army': {
          'barracks_level': 18,
          'hospital_level': 15,
          'hospital_capacity': 40000,
          'march_cap': 120000,
          'defense_line_cap': 240000,
          'upkeep_per_hour': 2450.0,
          'batch_cap': 5000,
        },
      });

      final allianceDetail = <String, dynamic>{
        'id': 1,
        'name': 'فرسان الفجر',
        'tag': 'FJR',
        'emblem': 'sword',
        'join_mode': 'open',
        'power': 3420500,
        'max_members': 50,
        'rejoin_cooldown_hours': 24,
        'my_rank': 5,
        'my_honor': 12400,
        'donations_today': 4,
        'daily_donations_cap': 10,
        'donations': {
          'wheat': {'amount': 500, 'xp': 100, 'honor': 50},
          'wood': {'amount': 500, 'xp': 100, 'honor': 50},
          'stone': {'amount': 400, 'xp': 120, 'honor': 60},
          'dinar': {'amount': 300, 'xp': 150, 'honor': 80},
        },
        'members': [
          {
            'id': 1,
            'city_id': 1,
            'city_name': 'ثائر',
            'power': 82168,
            'palace_level': 21,
            'rank': 5,
            'honor_points': 12400,
            'is_me': true,
            'last_active_at': now.subtract(const Duration(minutes: 2)).toIso8601String(),
          },
          {
            'id': 2,
            'city_id': 12,
            'city_name': 'أحمد',
            'power': 78400,
            'palace_level': 20,
            'rank': 4,
            'honor_points': 6200,
            'is_me': false,
            'last_active_at': now.subtract(const Duration(minutes: 15)).toIso8601String(),
          },
          {
            'id': 3,
            'city_id': 13,
            'city_name': 'سالم',
            'power': 71050,
            'palace_level': 20,
            'rank': 4,
            'honor_points': 5400,
            'is_me': false,
            'last_active_at': now.subtract(const Duration(hours: 3)).toIso8601String(),
          },
          {
            'id': 4,
            'city_id': 14,
            'city_name': 'يوسف',
            'power': 64300,
            'palace_level': 19,
            'rank': 3,
            'honor_points': 3900,
            'is_me': false,
            'last_active_at': now.subtract(const Duration(hours: 1)).toIso8601String(),
          },
          {
            'id': 5,
            'city_id': 15,
            'city_name': 'نور',
            'power': 61900,
            'palace_level': 19,
            'rank': 3,
            'honor_points': 3100,
            'is_me': false,
            'last_active_at': now.subtract(const Duration(hours: 5)).toIso8601String(),
          },
          {
            'id': 6,
            'city_id': 16,
            'city_name': 'خالد',
            'power': 58200,
            'palace_level': 18,
            'rank': 2,
            'honor_points': 2200,
            'is_me': false,
            'last_active_at': now.subtract(const Duration(hours: 6)).toIso8601String(),
          },
          {
            'id': 7,
            'city_id': 17,
            'city_name': 'ليث',
            'power': 55700,
            'palace_level': 18,
            'rank': 1,
            'honor_points': 1400,
            'is_me': false,
            'last_active_at': now.subtract(const Duration(days: 1)).toIso8601String(),
          },
        ],
        'requests': const [],
        'helps': [
          {
            'id': 101,
            'city_name': 'يوسف',
            'type': 'building_upgrade',
            'label_key': 'palace',
            'helps': 6,
            'max_helps': 10,
            'can_help': true,
            'finishes_at': now.add(const Duration(hours: 2)).toIso8601String(),
          },
          {
            'id': 102,
            'city_name': 'نور',
            'type': 'research',
            'label_key': 'infantry_tactics',
            'helps': 4,
            'max_helps': 10,
            'can_help': true,
            'finishes_at': now.add(const Duration(hours: 1)).toIso8601String(),
          },
          {
            'id': 103,
            'city_name': 'سالم',
            'type': 'troop_heal',
            'label_key': 'cavalry',
            'helps': 2,
            'max_helps': 10,
            'can_help': true,
            'finishes_at': now.add(const Duration(minutes: 40)).toIso8601String(),
          },
        ],
        'techs': [
          {
            'key': 'collective_builders',
            'level': 4,
            'max_level': 5,
            'xp': 1250,
            'xp_next': 2000,
            'effects': {'construction_speed': 0.02},
          },
          {
            'key': 'scholars_guild',
            'level': 3,
            'max_level': 5,
            'xp': 700,
            'xp_next': 1280,
            'effects': {'research_speed': 0.02},
          },
          {
            'key': 'brotherhood_steel',
            'level': 3,
            'max_level': 5,
            'xp': 450,
            'xp_next': 1280,
            'effects': {'all_attack': 0.015},
          },
          {
            'key': 'united_granaries',
            'level': 2,
            'max_level': 5,
            'xp': 640,
            'xp_next': 800,
            'effects': {
              'wheat_production': 0.02,
              'wood_production': 0.02,
              'stone_production': 0.02,
              'dinar_production': 0.02,
            },
          },
        ],
        'shop': [
          {'key': 'shield_8h', 'honor': 400, 'reward_type': 'shield'},
          {'key': 'material_chest', 'honor': 300, 'reward_type': 'materials'},
          {'key': 'universal_shard', 'honor': 500, 'reward_type': 'universal_shard', 'weekly_cap': 5, 'weekly_bought': 2},
          {'key': 'summon_seal', 'honor': 400, 'reward_type': 'summon_seal', 'weekly_cap': 2, 'weekly_bought': 1},
        ],
        'events': [
          {
            'id': 1,
            'type': 'joined',
            'actor_name': 'أحمد',
            'created_at': now.subtract(const Duration(minutes: 5)).toIso8601String(),
          },
        ],
      };

      final chatPage = AllianceChatPage(
        messages: [
          AllianceChatMessage(
            id: 1,
            allianceId: 1,
            clientMessageId: 'm1',
            senderCityId: 12,
            senderName: 'أحمد',
            senderRank: 4,
            body: 'السلام عليكم، في حشد على المعسكر الكبير بعد 5 دقائق',
            isMine: false,
            createdAt: now.subtract(const Duration(minutes: 8)),
          ),
          AllianceChatMessage(
            id: 2,
            allianceId: 1,
            clientMessageId: 'm2',
            senderCityId: 14,
            senderName: 'يوسف',
            senderRank: 3,
            body: 'جاهز معي 40 ألف فارس',
            isMine: false,
            createdAt: now.subtract(const Duration(minutes: 6)),
          ),
          AllianceChatMessage(
            id: 3,
            allianceId: 1,
            clientMessageId: 'm3',
            senderCityId: 1,
            senderName: 'ثائر',
            senderRank: 5,
            body: 'ممتاز، كلكم انضموا للحشد',
            isMine: true,
            createdAt: now.subtract(const Duration(minutes: 4)),
          ),
          AllianceChatMessage(
            id: 4,
            allianceId: 1,
            clientMessageId: 'm4',
            senderCityId: 12,
            senderName: 'أحمد',
            senderRank: 4,
            type: 'rally_open',
            body: '',
            meta: const {
              'rally_id': 7,
              'leader_name': 'أحمد',
              'target_type': 'big_raider_camp',
              'target_label': 'معسكر الغزاة',
              'target_level': 14,
              'target_x': 214,
              'target_y': 146,
              'duration_minutes': 5,
            },
            isMine: false,
            createdAt: now.subtract(const Duration(minutes: 2)),
          ),
        ],
        hasMore: false,
        nextBeforeId: null,
        lastScannedId: 4,
        pollIntervalSeconds: 5,
        maxLength: 300,
      );

      final cityRankings = const RankingBoard(
        type: 'cities',
        limit: 50,
        entries: [
          RankingEntry(rank: 1, id: 1, name: 'ثائر', power: 82168, isMine: true),
          RankingEntry(rank: 2, id: 12, name: 'أحمد', power: 78400),
          RankingEntry(rank: 3, id: 13, name: 'سالم', power: 71050),
          RankingEntry(rank: 4, id: 14, name: 'يوسف', power: 64300),
          RankingEntry(rank: 5, id: 15, name: 'نور', power: 61900),
          RankingEntry(rank: 6, id: 16, name: 'خالد', power: 58200),
          RankingEntry(rank: 7, id: 17, name: 'ليث', power: 55700),
        ],
        myEntry: RankingEntry(
          rank: 1,
          id: 1,
          name: 'ثائر',
          power: 82168,
          isMine: true,
        ),
      );

      final ui4Cubit = _PreviewCubit(
        mailbox,
        bag,
        allianceData: allianceDetail,
        chatPage: chatPage,
        cityRankings: cityRankings,
      );
      whenListen(
        ui4Cubit,
        const Stream<CityState>.empty(),
        initialState: CityState(city: ui4City, now: now),
      );

      // 13. Alliance Hub
      var key = GlobalKey();
      await tester.pumpWidget(_app(
        const AllianceScreen(initialSection: AllianceSection.hub),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '13_alliance');
      expect(tester.takeException(), isNull);

      // 13b. No Alliance (Browse)
      final noAllianceCubit = _PreviewCubit(
        mailbox,
        bag,
        allianceData: null,
        directoryData: {
          'rules': {
            'create_cost_dinar': 500,
            'emblems': ['crescent', 'falcon', 'castle', 'sword', 'palm', 'star'],
          },
          'alliances': [
            {
              'id': 1,
              'name': 'فرسان الفجر',
              'tag': 'FJR',
              'emblem': 'sword',
              'join_mode': 'open',
              'power': 3420500,
              'members_count': 42,
              'max_members': 50,
              'requested': false,
            },
            {
              'id': 2,
              'name': 'صقور قرطبة',
              'tag': 'QRT',
              'emblem': 'falcon',
              'join_mode': 'approval',
              'power': 2890100,
              'members_count': 37,
              'max_members': 50,
              'requested': false,
            },
            {
              'id': 3,
              'name': 'حماة الزهراء',
              'tag': 'ZHR',
              'emblem': 'castle',
              'join_mode': 'open',
              'power': 1940000,
              'members_count': 28,
              'max_members': 50,
              'requested': true,
            },
          ],
        },
      );
      whenListen(
        noAllianceCubit,
        const Stream<CityState>.empty(),
        initialState: CityState(city: ui4City, now: now),
      );
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const AllianceScreen(),
        cubit: noAllianceCubit,
        key: key,
      ));
      await _snap(tester, key, '13b_no_alliance');
      expect(tester.takeException(), isNull);

      // 14. Alliance Members
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const AllianceScreen(initialSection: AllianceSection.members),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '14_members');
      expect(tester.takeException(), isNull);

      // 16. Alliance Tech & Donations
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const AllianceScreen(initialSection: AllianceSection.tech),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '16_alliance_tech');
      expect(tester.takeException(), isNull);

      // 18b. Alliance Help
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const AllianceScreen(initialSection: AllianceSection.help),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '18b_alliance_help');
      expect(tester.takeException(), isNull);

      // 17. Alliance Chat
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const AllianceChatScreen(
          allianceName: 'فرسان الفجر',
          allianceTag: 'FJR',
          enablePolling: false,
        ),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '17_alliance_chat');
      expect(tester.takeException(), isNull);

      // 15. War Hall
      final warCubit = _PreviewWarCubit();
      final warOverview = WarOverview(
        rallies: [
          RallyInfo(
            id: 7,
            leaderCityId: 12,
            leaderName: 'أحمد',
            leaderX: 205,
            leaderY: 138,
            targetType: 'big_raider_camp',
            targetX: 214,
            targetY: 146,
            targetLabel: 'معسكر الغزاة',
            targetLevel: 14,
            formation: 'spearhead',
            durationMinutes: 5,
            status: 'gathering',
            maxTroops: 250000,
            currentTroops: 180000,
            participantsCount: 4,
            maxParticipants: 10,
            minParticipants: 2,
            launchesAt: now.add(const Duration(minutes: 4, seconds: 12)),
            isLeader: false,
            isParticipant: false,
            canJoin: true,
            canWithdraw: false,
            canCancel: false,
            participants: [
              RallyParticipantInfo(
                id: 1,
                cityId: 12,
                cityName: 'أحمد',
                isLeader: true,
                status: 'joined',
                troopsCount: 80000,
                arrivesAtLeader: now,
                canKick: false,
              ),
              RallyParticipantInfo(
                id: 2,
                cityId: 14,
                cityName: 'يوسف',
                isLeader: false,
                status: 'joined',
                troopsCount: 60000,
                arrivesAtLeader: now,
                canKick: false,
              ),
              RallyParticipantInfo(
                id: 3,
                cityId: 15,
                cityName: 'نور',
                isLeader: false,
                status: 'joined',
                troopsCount: 40000,
                arrivesAtLeader: now,
                canKick: false,
              ),
            ],
          ),
          RallyInfo(
            id: 8,
            leaderCityId: 1,
            leaderName: 'ثائر',
            leaderX: 210,
            leaderY: 140,
            targetType: 'city',
            targetCityId: 99,
            targetX: 212,
            targetY: 148,
            targetLabel: 'حصن الريحان',
            formation: 'balanced',
            durationMinutes: 10,
            status: 'gathering',
            maxTroops: 250000,
            currentTroops: 90000,
            participantsCount: 2,
            maxParticipants: 10,
            minParticipants: 2,
            launchesAt: now.add(const Duration(minutes: 11, seconds: 40)),
            isLeader: true,
            isParticipant: true,
            canJoin: false,
            canWithdraw: false,
            canCancel: true,
            participants: [
              RallyParticipantInfo(
                id: 4,
                cityId: 1,
                cityName: 'ثائر',
                isLeader: true,
                status: 'joined',
                troopsCount: 90000,
                arrivesAtLeader: now,
                canKick: false,
              ),
            ],
          ),
        ],
        incomingAttacks: [
          IncomingAttackInfo(
            kind: 'solo',
            marchId: 55,
            attackerName: 'حصن الريحان',
            targetCityId: 12,
            targetCityName: 'أحمد',
            targetX: 205,
            targetY: 138,
            arrivesAt: now.add(const Duration(minutes: 6, seconds: 20)),
            canReinforce: true,
          ),
        ],
        history: const [],
      );
      whenListen(
        warCubit,
        const Stream<WarState>.empty(),
        initialState: WarState(overview: warOverview),
      );
      when(() => warCubit.load()).thenAnswer((_) async {});

      final clock = ServerClock()..sync(now);
      key = GlobalKey();
      await tester.pumpWidget(_app(
        RepositoryProvider<ServerClock>.value(
          value: clock,
          child: BlocProvider<WarCubit>.value(
            value: warCubit,
            child: const WarScreen(),
          ),
        ),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '15_war_hall');
      expect(tester.takeException(), isNull);

      // 18. Reinforcements (Garrisoned with ItemTiles)
      final reinfCubit = _PreviewReinfCubit();
      final reinfOverview = ReinforcementOverview(
        embassyLevel: 15,
        capacity: 40000,
        incomingCount: 0,
        garrisonedCount: 2,
        usedCapacity: 18000,
        incoming: const [],
        garrisoned: [
          ReinforcementMarch(
            id: 21,
            direction: 'garrisoned',
            status: 'garrisoned',
            fromCityId: 12,
            fromCityName: 'أحمد',
            targetCityId: 1,
            targetCityName: 'مدينة ثائر',
            fromX: 205,
            fromY: 138,
            toX: 210,
            toY: 140,
            troopsCount: 9000,
            woundedCount: 0,
            troops: const [
              ReinforcementTroopStack(type: 'infantry', tier: 4, count: 4000),
              ReinforcementTroopStack(type: 'archer', tier: 3, count: 3000),
              ReinforcementTroopStack(type: 'cavalry', tier: 3, count: 2000),
            ],
            departsAt: now.subtract(const Duration(hours: 2)),
            arrivesAt: now.subtract(const Duration(hours: 1)),
          ),
          ReinforcementMarch(
            id: 22,
            direction: 'garrisoned',
            status: 'garrisoned',
            fromCityId: 13,
            fromCityName: 'سالم',
            targetCityId: 1,
            targetCityName: 'مدينة ثائر',
            fromX: 208,
            fromY: 142,
            toX: 210,
            toY: 140,
            troopsCount: 9000,
            woundedCount: 0,
            troops: const [
              ReinforcementTroopStack(type: 'infantry', tier: 3, count: 5000),
              ReinforcementTroopStack(type: 'archer', tier: 2, count: 2500),
              ReinforcementTroopStack(type: 'cavalry', tier: 2, count: 1500),
            ],
            departsAt: now.subtract(const Duration(hours: 4)),
            arrivesAt: now.subtract(const Duration(hours: 3)),
          ),
        ],
        outgoing: const [],
      );
      whenListen(
        reinfCubit,
        const Stream<ReinforcementState>.empty(),
        initialState: ReinforcementState(overview: reinfOverview),
      );
      when(() => reinfCubit.load()).thenAnswer((_) async {});

      key = GlobalKey();
      await tester.pumpWidget(_app(
        BlocProvider<ReinforcementCubit>.value(
          value: reinfCubit,
          child: const ReinforcementScreen(),
        ),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '18_reinforcements');
      expect(tester.takeException(), isNull);

      // 24. Rankings (Emirs Podium + List + Pinned Me)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const RankingsScreen(),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, '24_rankings');
      expect(tester.takeException(), isNull);

      // Army Overview Tab (Piece 0)
      key = GlobalKey();
      await tester.pumpWidget(_app(
        const Kit2Screen(
          title: 'الثكنة',
          trailing: Kit2GoldBalance(gold: 4850),
          body: ArmySheet(initialTab: ArmyTab.overview, fullScreen: true),
        ),
        cubit: ui4Cubit,
        key: key,
      ));
      await _snap(tester, key, 'army_overview');
      expect(tester.takeException(), isNull);
    },
    skip: !_runPreview,
  );

  testWidgets(
    'renders UI-6 screens at 360x640 Arabic 1.0 and 1.3 with Cairo',
    (tester) async {
      await _loadBundledFonts();
      GameAudio.instance.setReducedMotion(true);
      addTearDown(() => GameAudio.instance.setReducedMotion(false));

      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ui6City = testCity({
        'name': 'قرطبة',
        'palace_level': 18,
        'gold': 4850,
        'power': 2450000,
        'buildings': [
          building(1, 'palace', 18),
          building(2, 'barracks', 14),
          building(3, 'house_of_wisdom', 14),
          building(4, 'hospital', 12),
          building(5, 'warehouse', 14),
          building(6, 'wall', 14),
          building(7, 'forge', 12),
        ],
        'research': {
          'house_level': 14,
          'actions': [
            {
              'id': 9,
              'tech_key': 'masonry',
              'to_level': 7,
              'started_at': '2026-12-29T09:50:00+00:00',
              'finishes_at': '2026-12-29T12:15:00+00:00',
            },
          ],
          'techs': [
            {
              'key': 'agriculture',
              'branch': 'economy',
              'level': 10,
              'max_level': 10,
              'house_level': 1,
              'x': 0,
              'y': 0,
              'effects': {'wheat_production': 0.05},
              'next': null,
            },
            {
              'key': 'masonry',
              'branch': 'economy',
              'level': 6,
              'max_level': 10,
              'house_level': 1,
              'x': 1,
              'y': 0,
              'effects': {'construction_speed': 0.03},
              'next': {
                'level': 7,
                'power_gain': 800,
                'requires_house': 8,
                'missing_prereqs': {},
                'seconds': 7200,
                'cost': {'wheat': 120000, 'wood': 180000},
              },
            },
            {
              'key': 'forestry',
              'branch': 'economy',
              'level': 4,
              'max_level': 10,
              'house_level': 1,
              'x': 0,
              'y': 1,
              'effects': {'wood_production': 0.04},
              'next': {
                'level': 5,
                'power_gain': 450,
                'requires_house': 6,
                'missing_prereqs': {},
                'seconds': 3600,
                'cost': {'wheat': 60000, 'wood': 90000},
              },
            },
          ],
        },
        'tutorial': {
          'active': true,
          'claimed_count': 2,
          'total_steps': 10,
          'skippable': true,
          'current_step': {
            'key': 'train_first_troops',
            'ready': false,
            'target_hint': 'barracks',
            'reward': {'wheat': 5000, 'gold': 50},
          },
        },
      });

      final ui6Events = <String, dynamic>{
        'day': '2026-12-29',
        'daily': {
          'points': 65,
          'max_points': 100,
          'quests': [
            {
              'key': 'upgrade_building',
              'current': 1,
              'target': 1,
              'points': 25,
              'done': true,
            },
            {
              'key': 'train_troops',
              'current': 40,
              'target': 100,
              'points': 20,
              'done': false,
            },
            {
              'key': 'start_research',
              'current': 0,
              'target': 1,
              'points': 20,
              'done': false,
            },
          ],
          'chests': [
            {
              'threshold': 30,
              'claimed': true,
              'ready': false,
              'reward': {'gold': 50},
            },
            {
              'threshold': 60,
              'claimed': false,
              'ready': true,
              'reward': {
                'resources': {'wheat': 50000},
                'gold': 100,
              },
            },
            {
              'threshold': 100,
              'claimed': false,
              'ready': false,
              'reward': {'summon_seals': 1},
            },
          ],
        },
        'sign_in': {
          'streak_day': 3,
          'can_claim_today': true,
          'next_day': 4,
          'rewards': [
            {'day': 1, 'reward': {'gold': 50}},
            {'day': 2, 'reward': {'resources': {'wheat': 50000}}},
            {'day': 3, 'reward': {'gold': 75}},
            {'day': 4, 'reward': {'gold': 100, 'summon_seals': 1}},
            {'day': 5, 'reward': {'resources': {'wood': 100000}}},
            {'day': 6, 'reward': {'gold': 150}},
            {'day': 7, 'reward': {'gold': 250, 'summon_seals': 2}},
          ],
        },
        'weekly_race': {
          'points': 1450,
          'today_key': 'day_of_march',
          'schedule': [
            {'key': 'zahra_architecture', 'is_today': false},
            {'key': 'toledo_councils', 'is_today': false},
            {'key': 'cordoba_knights', 'is_today': false},
            {'key': 'thughur_camps', 'is_today': false},
            {'key': 'cordoba_market', 'is_today': false},
            {'key': 'day_of_march', 'is_today': true},
            {'key': 'grand_citadel', 'is_today': false},
          ],
          'milestones': [
            {
              'points': 500,
              'claimed': true,
              'ready': false,
              'reward': {'gold': 80},
            },
            {
              'points': 1000,
              'claimed': false,
              'ready': true,
              'reward': {'summon_seals': 1},
            },
            {
              'points': 2500,
              'claimed': false,
              'ready': false,
              'reward': {'gold': 250},
            },
          ],
        },
        'seasonal': [
          {
            'key': 'ramadan',
            'active': true,
            'claimed_today': false,
            'starts_at': '2026-12-20',
            'ends_at': '2027-01-19',
            'daily_gift': {'gold': 100},
          },
          {
            'key': 'eid_al_fitr',
            'active': false,
            'claimed_today': false,
            'starts_at': '2027-01-20',
            'ends_at': '2027-01-25',
            'daily_gift': {'gold': 200},
          },
        ],
        'achievements': [
          {
            'key': 'palace_builder',
            'current': 5,
            'target': 5,
            'ready': true,
            'claimed': false,
            'reward': {'gold': 200},
          },
          {
            'key': 'lord_of_hosts',
            'current': 1000,
            'target': 1000,
            'ready': false,
            'claimed': true,
            'reward': {'gold': 150},
          },
          {
            'key': 'wisdom_seeker',
            'current': 2,
            'target': 3,
            'ready': false,
            'claimed': false,
            'reward': {'summon_seals': 1},
          },
        ],
        'titles': [
          {'key': 'architect_of_zahra', 'unlocked': true, 'equipped': true},
          {'key': 'sword_of_andalus', 'unlocked': true, 'equipped': false},
          {'key': 'scholar_of_cordoba', 'unlocked': false, 'equipped': false},
        ],
      };

      final ui6Shop = <String, dynamic>{
        'billing_enabled': true,
        'products': [
          {
            'id': 'monthly_andalus_pass',
            'category': 'subscription',
            'price_usd': '4.99',
            'gold': 300,
            'daily_gold': 100,
            'days': 30,
            'vip_points': 500,
          },
          {
            'id': 'gold_pouch_100',
            'category': 'gold',
            'price_usd': '0.99',
            'gold': 100,
            'vip_points': 100,
          },
          {
            'id': 'gold_chest_500',
            'category': 'gold',
            'price_usd': '4.99',
            'gold': 550,
            'vip_points': 500,
          },
          {
            'id': 'speedup_bundle_small',
            'category': 'bundle',
            'price_usd': '1.99',
            'gold': 150,
            'vip_points': 200,
          },
          {
            'id': 'castle_skin_zahra',
            'category': 'cosmetic',
            'price_usd': '9.99',
            'gold': 0,
            'vip_points': 800,
          },
        ],
        'vip': {
          'level': 4,
          'points': 2150,
          'daily_claimed': false,
          'daily_points': 200,
          'perks': {
            'free_finish_seconds': 900,
            'extra_loadout_slots': 2,
            'auto_help': true,
            'frame': 'frame_vip_4',
          },
          'next_level': {
            'level': 5,
            'points_required': 4000,
          },
        },
        'cosmetics': {
          'owned_frames': ['frame_vip_4'],
          'owned_skins': [],
        },
      };

      final ui6Bag = const [
        BagItem(
          itemKey: 'chest_wheat_50k',
          category: 'resource_chest',
          quantity: 6,
          nameAr: 'صندوق قمح 50 ألف',
          nameEn: '50K Wheat Chest',
          resources: {'wheat': 50000},
        ),
        BagItem(
          itemKey: 'chest_iron_50k',
          category: 'resource_chest',
          quantity: 2,
          nameAr: 'صندوق حديد 50 ألف',
          nameEn: '50K Iron Chest',
          resources: {'iron': 50000},
        ),
        BagItem(
          itemKey: 'speedup_60m',
          category: 'speedup',
          quantity: 9,
          nameAr: 'تسريع 60 دقيقة',
          nameEn: '60m Speedup',
          minutes: 60,
        ),
        BagItem(
          itemKey: 'shield_24h',
          category: 'shield',
          quantity: 3,
          nameAr: 'درع 24 ساعة',
          nameEn: '24h Shield',
          hours: 24,
        ),
      ];

      const ui6Rankings = RankingBoard(
        type: 'cities',
        limit: 50,
        entries: [
          RankingEntry(rank: 1, id: 10, name: 'طارق بن زياد', power: 9850000),
          RankingEntry(rank: 2, id: 11, name: 'عبد الرحمن الناصر', power: 8420000),
          RankingEntry(rank: 3, id: 12, name: 'المنصور بن عامر', power: 7910000),
          RankingEntry(rank: 4, id: 13, name: 'قلعة إشبيلية', power: 6150000),
          RankingEntry(rank: 5, id: 14, name: 'حصن غرناطة', power: 5400000),
        ],
        myEntry: RankingEntry(
          rank: 14,
          id: 1,
          name: 'قرطبة',
          power: 2450000,
          isMine: true,
        ),
      );

      final ui6Cubit = _PreviewCubit(
        const MailboxData(
          mails: [],
          unread: MailUnreadCounts(),
          unclaimedCount: 0,
        ),
        ui6Bag,
        eventsData: ui6Events,
        shopData: ui6Shop,
        cityRankings: ui6Rankings,
      );
      whenListen(
        ui6Cubit,
        const Stream<CityState>.empty(),
        initialState: CityState(city: ui6City, now: now),
      );

      final authCubit = _PreviewAuthCubit();
      whenListen(
        authCubit,
        const Stream<AuthState>.empty(),
        initialState: const AuthState(status: AuthStatus.unauthenticated),
      );
      final localeCubit = LocaleCubit(MemoryLocaleStorage('ar'));

      for (final (scale, suffix) in const [(1.0, '1x'), (1.3, '13x')]) {
        Future<void> capture(
          String name,
          Widget screen, {
          Future<void> Function()? afterPump,
        }) async {
          final key = GlobalKey();
          await tester.pumpWidget(_app(
            screen,
            cubit: ui6Cubit,
            authCubit: authCubit,
            localeCubit: localeCubit,
            textScale: scale,
            key: key,
          ));
          await tester.pumpAndSettle();
          if (afterPump != null) {
            await afterPump();
            await tester.pumpAndSettle();
          }
          await _snap(tester, key, '${name}_$suffix');
          expect(tester.takeException(), isNull, reason: '${name}_$suffix');
        }

        await capture('25_events', const EventsHubScreen());
        await capture(
          '25b_calendar',
          const EventsHubScreen(initialTab: EventsHubTab.calendar),
        );
        await capture(
          '26_event_detail',
          EventDetailScreen(eventKey: 'weekly_race', initialData: ui6Events),
        );
        await capture('27_tasks', const TasksScreen());
        await capture(
          '27b_sign_in',
          const TasksScreen(initialTab: EventsTab.signIn),
        );
        await capture(
          '27c_titles',
          const TasksScreen(initialTab: EventsTab.titles),
        );
        await capture('28_shop', const ShopVipScreen(initialTab: ShopVipTab.shop));
        await capture('29_vip', const ShopVipScreen(initialTab: ShopVipTab.vip));
        await capture('36_settings', const SettingsScreen());
        await capture('loading_screen', const GameLoadingScreen(tipIndex: 3));
        await capture(
          'story_intro',
          OpeningStoryScreen(initialPage: 3, onFinish: () {}),
        );
        await capture('auth_login', const LoginPage());
        await capture(
          '05_inventory_inline',
          const InventoryScreen(),
          afterPump: () async {
            await tester.tap(find.byType(ItemTile).first);
          },
        );
        await capture('24_rankings_ui6', const RankingsScreen());
        await capture('32_research_ui6', const ResearchTreeScreen());

        // Error + Retry state (EventsHubScreen on network failure)
        final failCubit = _PreviewCubit(
          const MailboxData(
            mails: [],
            unread: MailUnreadCounts(),
            unclaimedCount: 0,
          ),
          const [],
          failEvents: true,
        );
        whenListen(
          failCubit,
          const Stream<CityState>.empty(),
          initialState: CityState(city: ui6City, now: now),
        );
        final errKey = GlobalKey();
        await tester.pumpWidget(_app(
          const EventsHubScreen(),
          cubit: failCubit,
          textScale: scale,
          key: errKey,
        ));
        await tester.pumpAndSettle();
        await _snap(tester, errKey, 'error_retry_$suffix');
        expect(tester.takeException(), isNull, reason: 'error_retry_$suffix');

        // Advisor expanded inside TutorialBanner over City scene
        final advKey = GlobalKey();
        await tester.pumpWidget(_app(
          Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: CityIsoScene(
                    state: CityState(city: ui6City, now: now),
                    sideMenuOpen: false,
                    onTapSlot: (_) {},
                    onRadialAction: (_, __) {},
                  ),
                ),
                SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TutorialBanner(
                        tutorial: ui6City.tutorial!,
                        busy: false,
                        onClaim: (_) {},
                        onSkip: () {},
                        onNavigateHint: (_) {},
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          cubit: ui6Cubit,
          textScale: scale,
          key: advKey,
        ));
        await tester.pump();
        await tester.tap(find.byType(TutorialBanner));
        await tester.pumpAndSettle();
        await _snap(tester, advKey, 'advisor_guide_$suffix');
        expect(tester.takeException(), isNull, reason: 'advisor_guide_$suffix');

        // Unmount previous CityIsoScene cleanly before mounting the next one.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // City with idle sleep badges (barracks & house_of_wisdom idle)
        final cityKey = GlobalKey();
        final idleCity = testCity({
          'name': 'قرطبة',
          'palace_level': 18,
          'buildings': [
            building(1, 'palace', 18),
            building(2, 'barracks', 14),
            building(3, 'house_of_wisdom', 14),
            building(4, 'hospital', 12),
            building(5, 'forge', 12),
          ],
        });
        await tester.pumpWidget(_app(
          Scaffold(
            body: CityIsoScene(
              state: CityState(city: idleCity, now: now),
              sideMenuOpen: false,
              initialCameraCenter: const Offset(950, 410),
              onTapSlot: (_) {},
              onRadialAction: (_, __) {},
            ),
          ),
          cubit: ui6Cubit,
          textScale: scale,
          key: cityKey,
        ));
        await _snap(tester, cityKey, 'city_sleep_badges_$suffix');
        expect(tester.takeException(), isNull,
            reason: 'city_sleep_badges_$suffix');
      }

      await localeCubit.close();
    },
    skip: !_runPreview,
  );

  for (final (scale, suffix) in const [(1.0, '1x'), (1.3, '13x')]) {
    testWidgets(
      'renders UI-6 congrats reward dialog at Arabic $scale with Cairo',
      (tester) async {
        await _loadBundledFonts();
        GameAudio.instance.setReducedMotion(true);
        addTearDown(() => GameAudio.instance.setReducedMotion(false));

        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final congratsKey = GlobalKey();
        await tester.pumpWidget(_app(
          Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showRewardDialog(
                    ctx,
                    const Reward([
                      RewardLine(RewardKind.gold, 250),
                      RewardLine(RewardKind.resource, 50000, key: 'wheat'),
                      RewardLine(RewardKind.summonSeals, 2),
                    ]),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          textScale: scale,
          key: congratsKey,
        ));
        await tester.pump();
        await tester.pump();
        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await _snap(tester, congratsKey, '30_reward_congrats_$suffix');
        expect(tester.takeException(), isNull,
            reason: '30_reward_congrats_$suffix');
      },
      skip: !_runPreview,
    );
  }

  testWidgets(
    'renders UI-7 screens (world map, forge, heroes, events) at 360x640',
    (tester) async {
      await _loadBundledFonts();
      GameAudio.instance.setReducedMotion(true);
      addTearDown(() => GameAudio.instance.setReducedMotion(false));

      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final mapCubit = _PreviewCubit(mailbox, bag);
      whenListen(
        mapCubit,
        const Stream<CityState>.empty(),
        initialState: CityState(
          city: testCity({'x': 100, 'y': 100, 'palace_level': 15}),
          now: now,
        ),
      );

      final mapKey = GlobalKey();
      await tester.pumpWidget(
          _app(const WorldMapScreen(), cubit: mapCubit, key: mapKey));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      await _snap(tester, mapKey, '35_world_map');
      expect(tester.takeException(), isNull);

      final eventsCubit = _PreviewCubit(
        mailbox,
        bag,
        eventsData: {
          'titles': [
            {'key': 'sword_of_andalus', 'unlocked': true, 'equipped': true},
            {'key': 'architect_of_zahra', 'unlocked': true, 'equipped': false},
            {'key': 'banner_bearer', 'unlocked': true, 'equipped': false},
            {'key': 'scholar_of_cordoba', 'unlocked': false, 'equipped': false},
            {'key': 'master_smith', 'unlocked': false, 'equipped': false},
            {'key': 'ally_of_honor', 'unlocked': false, 'equipped': false},
          ],
          // The real achievements behind these titles, from server/config/game/events.php.
          'achievements': [
            {
              'key': 'forge_master',
              'title': 'master_smith',
              'current': 0,
              'target': 1,
              'claimed': false,
              'ready': false,
              'reward': {
                'resources': {'dinar': 1500}
              },
            },
            {
              'key': 'wisdom_seeker',
              'title': 'scholar_of_cordoba',
              'current': 2,
              'target': 3,
              'claimed': false,
              'ready': false,
              'reward': {
                'resources': {'wood': 800}
              },
            },
            {
              'key': 'brotherhood_pillar',
              'title': 'ally_of_honor',
              'current': 0,
              'target': 1,
              'claimed': false,
              'ready': false,
              'reward': {
                'resources': {'stone': 800}
              },
            },
          ],
        },
      );
      whenListen(
        eventsCubit,
        const Stream<CityState>.empty(),
        initialState: CityState(city: testCity({'gold': 28368}), now: now),
      );

      final eventsKey = GlobalKey();
      await tester.pumpWidget(_app(
        const EventsScreen(initialTab: EventsTab.titles),
        cubit: eventsCubit,
        key: eventsKey,
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      await _snap(tester, eventsKey, '36_events_titles');
      expect(tester.takeException(), isNull);

      // What a locked medal opens: the achievement behind it and how far it has got.
      await tester.tap(find.text(ar.titleName('master_smith')));
      await tester.pumpAndSettle();
      // The sheet slides up: give the animation its last frames before the picture.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await _snap(tester, eventsKey, '39_title_sheet_locked');
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();

      // And what an unlocked medal opens: the same panel, with the action to wear it.
      await tester.tap(find.text(ar.titleName('architect_of_zahra')));
      await tester.pumpAndSettle();
      await _snap(tester, eventsKey, '40_title_sheet_unlocked');
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();

      // The two states the owner asked to see: a locked stage in the skill tree, and the
      // set-bonus total under the ready loadouts.
      final emirCubit = _PreviewCubit(mailbox, bag);
      whenListen(
        emirCubit,
        const Stream<CityState>.empty(),
        initialState: CityState(
          city: testCity({
            'gold': 28368,
            'emir': {
              'level': 42,
              'xp': 7400,
              'xp_next': 10000,
              'set_counts': {'zahra_builders': 4},
              'items': [
                for (final slot in ['head', 'chest', 'weapon', 'gloves'])
                  {
                    'id': slot.hashCode.abs() % 900,
                    'set_key': 'zahra_builders',
                    'slot_type': slot,
                    'quality': 'blue',
                    'equipped_slot': slot,
                    'stats': {'all_attack': 0.012},
                    'power': 420,
                    'gems': [
                      {'socket': 0, 'gem_key': 'ruby_infantry', 'grade': 3},
                      {'socket': 1, 'gem_key': 'onyx_defense', 'grade': 4},
                    ],
                  },
              ],
              'loadout_slots': 2,
              'loadout_max_slots': 4,
              'skills': {
                'available_points': 6,
                'spent_points': 8,
                'stage_requirements': {'1': 0, '2': 5, '3': 10},
                'nodes': [
                  for (final (k, lvl) in [
                    ('emir_construction', 3),
                    ('emir_research', 2),
                    ('emir_infantry', 1),
                    ('emir_training', 2),
                    // A locked stage shows its skills at zero, not part-way.
                    ('emir_cavalry', 0),
                  ])
                    {
                      'key': k,
                      'stage': switch (k) {
                        'emir_training' => 2,
                        'emir_cavalry' => 3,
                        _ => 1,
                      },
                      'level': lvl,
                      'max_level': 5,
                      'stat': 'construction_speed',
                      'per_level': 0.02,
                    },
                ],
                'active': [],
              },
            },
            'forge': {
              'level': 6,
              'sets': [
                {
                  'key': 'zahra_builders',
                  'enemy': 'caravan_events',
                  'recipe_materials': {},
                  // forge.php, zahra_builders: 2 pieces construction 4%, 4 pieces stone
                  // and wood 5%, 6 pieces construction 8%.
                  'set_bonuses': {
                    '2': {'construction_speed': 0.04},
                    '4': {'stone_production': 0.05, 'wood_production': 0.05},
                    '6': {'construction_speed': 0.08},
                  },
                },
              ],
            },
          }),
          now: now,
        ),
      );

      // A tall phone, so the whole screen is in one picture without scrolling.
      tester.view.physicalSize = const Size(360, 1500);

      final emirKey = GlobalKey();
      await tester.pumpWidget(_app(
        const EmirForgeScreen(),
        cubit: emirCubit,
        key: emirKey,
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      await _snap(tester, emirKey, '37_set_bonus_total');
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(360, 2000);
      await tester.tap(find.text(ar.skillsTab));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _snap(tester, emirKey, '38_skills_stage3_locked');
      expect(tester.takeException(), isNull);
    },
    skip: !_runPreview,
  );
}
