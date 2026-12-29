import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_client.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/l10n/locale_cubit.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/auth/view/login_page.dart';
import 'package:fajr_andalus/features/auth/view/register_page.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/battle_report_screen.dart';
import 'package:fajr_andalus/features/city/view/battle_screen.dart';
import 'package:fajr_andalus/features/city/view/bonus_breakdown_screen.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/pets_hunt_screen.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/scout_report_screen.dart';
import 'package:fajr_andalus/features/city/view/settings_screen.dart';
import 'package:fajr_andalus/features/city/view/shop_vip_screen.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/rally/bloc/war_cubit.dart';
import 'package:fajr_andalus/features/rally/data/rally_models.dart';
import 'package:fajr_andalus/features/rally/data/rally_repository.dart';
import 'package:fajr_andalus/features/rally/view/war_screen.dart';
import 'package:fajr_andalus/features/reinforcement/bloc/reinforcement_cubit.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_models.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_repository.dart';
import 'package:fajr_andalus/features/reinforcement/view/reinforcement_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class _MemoryLocaleStorage implements LocaleStorage {
  @override
  Future<String?> read() async => 'ar';
  @override
  Future<void> write(String code) async {}
}

class _NullTokens implements TokenStorage {
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String token) async {}
}

class _StubRallyRepo extends RallyRepository {
  _StubRallyRepo() : super(api: ApiClient(tokenStorage: _NullTokens()));
  @override
  Future<WarOverview> getWarOverview() async =>
      const WarOverview(rallies: [], incomingAttacks: [], history: []);
}

class _StubReinforceRepo extends ReinforcementRepository {
  _StubReinforceRepo() : super(api: ApiClient(tokenStorage: _NullTokens()));
  @override
  Future<ReinforcementOverview> fetchOverview() async =>
      const ReinforcementOverview(
        embassyLevel: 5,
        capacity: 10000,
        incomingCount: 0,
        garrisonedCount: 0,
        usedCapacity: 0,
        incoming: [],
        garrisoned: [],
        outgoing: [],
      );
}

Future<void> _loadRealCairo() async {
  final loader = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await loader.load();
}

Widget _cairoApp(
  Widget home, {
  CityCubit? cubit,
  AuthCubit? auth,
  Locale locale = const Locale('ar'),
  double scale = 1.3,
  EdgeInsets viewPadding = EdgeInsets.zero,
}) {
  final localeCubit = LocaleCubit(_MemoryLocaleStorage());
  Widget child = MaterialApp(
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
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        padding: viewPadding,
        viewPadding: viewPadding,
      ),
      child: w!,
    ),
    home: home,
  );
  Widget wrapped = BlocProvider<LocaleCubit>.value(
    value: localeCubit,
    child: child,
  );
  if (cubit != null) {
    wrapped = BlocProvider<CityCubit>.value(value: cubit, child: wrapped);
  }
  if (auth != null) {
    wrapped = BlocProvider<AuthCubit>.value(value: auth, child: wrapped);
  }
  return MultiRepositoryProvider(
    providers: [
      RepositoryProvider.value(value: ServerClock()..sync(testNow)),
      RepositoryProvider<RallyRepository>.value(value: _StubRallyRepo()),
      RepositoryProvider<ReinforcementRepository>.value(
          value: _StubReinforceRepo()),
    ],
    child: wrapped,
  );
}

City _richCity() => testCity({
      'palace_level': 20,
      'power': 82168,
      'gold': 28368,
      'resources': [
        stock('wheat', 500000, capacity: 7100000),
        stock('wood', 500000, capacity: 7100000),
        stock('stone', 500000, capacity: 7100000),
        stock('dinar', 500000, capacity: 7100000),
        stock('iron', 50000, capacity: 7100000),
      ],
      'buildings': [
        building(1, 'palace', 20, next: {
          'level': 21,
          'cost': {'wheat': 10000, 'wood': 10000, 'iron': 1000},
          'seconds': 3600,
          'power_gain': 500,
        }),
        building(2, 'barracks', 15),
        building(3, 'hospital', 12),
        building(4, 'house_of_wisdom', 12),
        building(5, 'hero_hall', 12),
        building(6, 'forge', 10),
        building(7, 'embassy', 10),
        building(8, 'warehouse', 19),
      ],
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 20000, 'wounded': 500},
        {'type': 'archer', 'tier': 2, 'count': 15000, 'wounded': 200},
        {'type': 'cavalry', 'tier': 2, 'count': 10000, 'wounded': 0},
      ],
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
    });

MockCityCubit _wiredCubit(City city) {
  final cubit = mockCity(city);
  when(() => cubit.fetchInventory()).thenAnswer((_) async => const [
        BagItem(
          itemKey: 'chest_wheat_small',
          category: 'resource_chest',
          nameAr: 'صندوق قمح صغير',
          nameEn: 'Small Wheat Chest',
          quantity: 5,
          resources: {'wheat': 1000},
        ),
        BagItem(
          itemKey: 'chest_wood_50k',
          category: 'resource_chest',
          nameAr: 'صندوق خشب 50 ألف',
          nameEn: 'Wood Chest 50K',
          quantity: 28,
          resources: {'wood': 50000},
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
          itemKey: 'shield_3d',
          category: 'shield',
          nameAr: 'درع 3 أيام',
          nameEn: '3d Shield',
          quantity: 1,
          hours: 72,
        ),
      ]);
  when(() => cubit.fetchMail(
        category: any(named: 'category'),
        battleReportId: any(named: 'battleReportId'),
      )).thenAnswer((_) async => const MailboxData(
        mails: [],
        unread: MailUnreadCounts(),
        unclaimedCount: 0,
      ));
  when(cubit.fetchMyAlliance).thenAnswer((_) async => {
        'id': 1,
        'name': 'فرسان الفجر',
        'tag': 'FJR',
        'my_rank': 5,
        'my_honor': 1250,
        'members': [
          {
            'id': 1,
            'city_name': 'مدينة ثائر',
            'rank': 5,
            'is_me': true,
            'power': 82168,
            'honor_points': 1250,
          },
        ],
      });
  when(() => cubit.fetchAllianceChat(
        beforeId: any(named: 'beforeId'),
        afterId: any(named: 'afterId'),
        limit: any(named: 'limit'),
      )).thenAnswer((_) async => const AllianceChatPage(
        messages: [],
        hasMore: false,
        lastScannedId: 0,
        nextBeforeId: null,
        pollIntervalSeconds: 5,
        maxLength: 300,
      ));
  when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
      .thenAnswer((_) async => {
            'map_size': 500,
            'radius': 6,
            'region': 'plains',
            'tiles': <dynamic>[],
          });
  when(() => cubit.fetchRankings(type: any(named: 'type')))
      .thenAnswer((_) async => RankingBoard.fromJson(const {
            'type': 'cities',
            'kingdom_id': 1,
            'top': [
              {
                'rank': 1,
                'city_id': 1,
                'name': 'مدينة ثائر',
                'power': 82168,
                'palace_level': 20,
                'is_mine': true,
              },
            ],
            'me': {
              'rank': 1,
              'city_id': 1,
              'name': 'مدينة ثائر',
              'power': 82168,
              'palace_level': 20,
              'is_mine': true,
            },
          }));
  when(cubit.fetchSettings).thenAnswer((_) async => const PlayerSettings(
        notifications: {
          'construction': true,
          'under_attack': true,
          'events': true,
        },
        blocked: [],
      ));
  when(cubit.fetchBonusBreakdown).thenAnswer((_) async => {
        'stats': <dynamic>[],
      });
  when(cubit.fetchBattleReports).thenAnswer((_) async => const []);
  when(cubit.fetchArmyPresets).thenAnswer((_) async => const []);
  return cubit;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Cairo font is set in AppTheme, OFL license is registered, and unused kit2 pieces are removed',
      () async {
    expect(AppTheme.dark().textTheme.bodyMedium?.fontFamily, 'Cairo');
    expect(File('assets/ui/kit2/header_bar.webp').existsSync(), isFalse);
    expect(File('assets/ui/kit2/section_ribbon.webp').existsSync(), isFalse);
    expect(File('assets/ui/kit2/header_strip.webp').existsSync(), isTrue);

    AppTheme.registerFontLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final cairo = entries.where((e) => e.packages.contains('Cairo')).toList();
    expect(cairo, isNotEmpty);
    final text = cairo.first.paragraphs.map((p) => p.text).join('\n');
    expect(text, contains('SIL OPEN FONT LICENSE'));
  });

  testWidgets(
      'BattleReportSummary shows Loot tiles without scrolling on 360x640, tabs have 44dp touch target, and small chests & scout troops match UI-1 fix',
      (tester) async {
    await tester.runAsync(_loadRealCairo);
    phone(tester, const Size(360, 640));

    final battleMail = MailItem(
      id: 1,
      category: MailCategory.battle,
      title: 'حصن الريحان',
      createdAt: testNow,
      expiresAt: testNow.add(const Duration(days: 14)),
      attachments: const Reward([]),
      hasAttachments: false,
      data: {
        'mode': 'pvp',
        'side': 'attacker',
        'outcome': 'victory',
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
        },
        'defender': {
          'initial_power': 69300,
          'remaining_power': 11000,
          'initial_total': 48000,
          'wounded_total': 18700,
          'dead_total': 18300,
          'remaining_total': 11000,
        },
        'loot': {
          'wheat': 1200000,
          'wood': 950000,
          'stone': 400000,
          'dinar': 180000,
          'iron': 60000,
        },
      },
    );

    // 1) Battle Report Summary on 360x640 with 24dp top status bar: Loot visible without scrolling!
    await tester.pumpWidget(_cairoApp(
      BattleReportScreen(
        mail: battleMail,
        now: testNow,
        onDelete: () {},
        onShowOnMap: () {},
      ),
      scale: 1.0,
      viewPadding: const EdgeInsets.only(top: 24),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Tab touch targets are >= 44dp even though visual tab height is 40dp.
    final tabDetectors = find.descendant(
      of: find.byWidgetPredicate((w) => w is Kit2Tabs),
      matching: find.byType(GestureDetector),
    );
    expect(tester.getSize(tabDetectors.first).height, greaterThanOrEqualTo(44));

    // Full-width Kit2Header stretches edge-to-edge (360dp).
    expect(tester.getSize(find.byType(Kit2Header)).width, 360);

    // Loot section and loot tiles appear above the bottom action bar without scrolling.
    final barTop = tester.getTopLeft(find.byType(Kit2ActionBar)).dy;
    final lootHeaderBottom = tester.getBottomLeft(find.text('الغنائم')).dy;
    final lootTileBottom =
        tester.getBottomLeft(find.byType(ItemTile).first).dy;
    expect(lootHeaderBottom, lessThan(barTop));
    expect(lootTileBottom, lessThanOrEqualTo(barTop + 1));

    // 2) Small resource chest shows server amount (1,000) in InventoryScreen.
    final cubit = _wiredCubit(_richCity());
    await tester.pumpWidget(_cairoApp(
      const InventoryScreen(),
      cubit: cubit,
      scale: 1.0,
    ));
    await tester.pumpAndSettle();
    final smallTile = tester.widget<ItemTile>(find.byWidgetPredicate(
      (w) => w is ItemTile && w.name == 'صندوق قمح صغير',
    ));
    expect(smallTile.top, '1,000');

    // 3) ScoutReportScreen uses gold cornerBadge for tier and Kit2ActionBar at bottom.
    final scoutMail = MailItem(
      id: 2,
      category: MailCategory.scout,
      title: 'حصن الريحان',
      createdAt: testNow,
      expiresAt: testNow.add(const Duration(days: 14)),
      attachments: const Reward([]),
      hasAttachments: false,
      data: {
        'city_name': 'حصن الريحان',
        'palace_level': 20,
        'x': 212,
        'y': 148,
        'power': 1400000,
        'total_troops': 48000,
        'resources': {'wheat': 2100000},
        'troops_detail': [
          {'type': 'infantry', 'tier': 3, 'count': 22000},
        ],
      },
    );
    await tester.pumpWidget(_cairoApp(
      ScoutReportScreen(
        mail: scoutMail,
        now: testNow,
        onDelete: () {},
        onShowOnMap: () {},
      ),
      scale: 1.0,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(Kit2ActionBar), findsOneWidget);
    final troopTile = tester.widget<ItemTile>(find.byWidgetPredicate(
      (w) => w is ItemTile && w.cornerBadge == '3',
    ));
    expect(troopTile.top, isNull);
    expect(troopTile.cornerBadge, '3');
  });

  testWidgets('every screen in the game renders cleanly with real Cairo at 360x640 and 1.3x text scale',
      (tester) async {
    await tester.runAsync(_loadRealCairo);
    phone(tester, const Size(360, 640));

    final city = _richCity();
    final cubit = _wiredCubit(city);
    final auth = _MockAuthCubit();
    whenListen(auth, const Stream<AuthState>.empty(),
        initialState: const AuthState(status: AuthStatus.unauthenticated));

    Future<void> check(String label, Widget widget) async {
      await tester.pumpWidget(_cairoApp(widget, cubit: cubit, auth: auth));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final ex = tester.takeException();
      expect(ex, isNull, reason: 'Cairo 360x640 @ 1.3x failed on $label: $ex');
    }

    await check('LoginPage', const LoginPage());
    await check('RegisterPage', const RegisterPage());
    await check(
      'CityHud',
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
    await check(
      'SlotSheet (palace)',
      Scaffold(
        body: Builder(
          builder: (ctx) => SlotSheet(
            slot: CityLayout.slots.firstWhere((s) => s.type == 'palace'),
            hostContext: ctx,
          ),
        ),
      ),
    );
    await check('ArmySheet (overview)', const Scaffold(body: ArmySheet()));
    await check(
      'ArmySheet (train)',
      const Scaffold(body: ArmySheet(initialTab: ArmyTab.train)),
    );
    await check(
      'ArmySheet (heal)',
      const Scaffold(body: ArmySheet(initialTab: ArmyTab.heal)),
    );
    await check('ResearchTreeScreen', const ResearchTreeScreen());
    await check('HeroesScreen', const HeroesScreen());
    await check('EmirForgeScreen', const EmirForgeScreen());
    await check('AllianceScreen', const AllianceScreen());
    await check(
      'AllianceChatScreen',
      const AllianceChatScreen(
        allianceName: 'فرسان الفجر',
        allianceTag: 'FJR',
        enablePolling: false,
      ),
    );
    await check(
      'WarScreen',
      BlocProvider(
        create: (_) => WarCubit(_StubRallyRepo())..load(),
        child: const WarScreen(),
      ),
    );
    await check(
      'ReinforcementScreen',
      BlocProvider(
        create: (_) => ReinforcementCubit(_StubReinforceRepo())..load(),
        child: const ReinforcementScreen(),
      ),
    );
    await check('WorldMapScreen', const WorldMapScreen(initialX: 200, initialY: 200));
    await check('RankingsScreen', const RankingsScreen());
    await check('EventsScreen', const EventsScreen());
    await check('ShopVipScreen', const ShopVipScreen());
    await check('PetsHuntScreen', const PetsHuntScreen());
    await check('SettingsScreen', const SettingsScreen());
    await check('BonusBreakdownScreen', const BonusBreakdownScreen());
    await check('BattleScreen', const BattleScreen());
    await check('MailScreen', const MailScreen());
    await check('InventoryScreen', const InventoryScreen());
  });
}
