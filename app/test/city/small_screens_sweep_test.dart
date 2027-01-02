import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_client.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/l10n/locale_cubit.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/auth/view/login_page.dart';
import 'package:fajr_andalus/features/auth/view/register_page.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/battle_screen.dart';
import 'package:fajr_andalus/features/city/view/bonus_breakdown_screen.dart';
import 'package:fajr_andalus/features/city/view/building_levels_screen.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:fajr_andalus/features/city/view/emir_info_screen.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/social_screen.dart';
import 'package:fajr_andalus/features/city/view/revenge_screen.dart';
import 'package:fajr_andalus/features/city/view/palace_milestones_screen.dart';
import 'package:fajr_andalus/features/city/view/pets_hunt_screen.dart';
import 'package:fajr_andalus/features/city/view/power_breakdown_screen.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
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
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _SweepAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class _SweepLocaleStorage implements LocaleStorage {
  @override
  Future<String?> read() async => 'ar';
  @override
  Future<void> write(String code) async {}
}

class _SweepTokens implements TokenStorage {
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String token) async {}
}

class _SweepRallyRepo extends RallyRepository {
  _SweepRallyRepo() : super(api: ApiClient(tokenStorage: _SweepTokens()));
  @override
  Future<WarOverview> getWarOverview() async =>
      const WarOverview(rallies: [], incomingAttacks: [], history: []);
}

class _SweepReinforceRepo extends ReinforcementRepository {
  _SweepReinforceRepo() : super(api: ApiClient(tokenStorage: _SweepTokens()));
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

Future<void> _sweepLoadCairo() async {
  final loader = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await loader.load();
}

Widget _sweepApp(
  Widget home, {
  CityCubit? cubit,
  AuthCubit? auth,
  Locale locale = const Locale('ar'),
  double scale = 1.3,
  EdgeInsets viewPadding = EdgeInsets.zero,
}) {
  final localeCubit = LocaleCubit(_SweepLocaleStorage());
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
      RepositoryProvider<RallyRepository>.value(value: _SweepRallyRepo()),
      RepositoryProvider<ReinforcementRepository>.value(
          value: _SweepReinforceRepo()),
    ],
    child: wrapped,
  );
}

City _sweepCity() => testCity({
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

MockCityCubit _sweepCubit(City city) {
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
  when(() => cubit.fetchBuildingLevels(any())).thenAnswer((_) async => {
        'type': 'warehouse',
        'levels': [
          for (var level = 1; level <= 25; level++)
            {
              'level': level,
              'power': 6 * level,
              'cost': {'wheat': 150 * level, 'wood': 250 * level},
              'base_seconds': 60 * level,
              'requires_palace': level == 1 ? null : level,
              'effects': [
                {'key': 'capacity', 'value': 10000 * level},
                {'key': 'protected', 'value': 1000 * level},
              ],
            },
        ],
      });
  when(() => cubit.fetchPalaceMilestones()).thenAnswer((_) async => {
        'palace_level': 5,
        'milestones': [
          {
            'level': 2,
            'reached': true,
            'opens': [
              {'kind': 'building', 'key': 'warehouse', 'value': 2},
            ],
          },
          {
            'level': 6,
            'reached': false,
            'opens': [
              {'kind': 'building', 'key': 'wall', 'value': 6},
              {'kind': 'requires', 'key': 'any_camp', 'value': 5},
            ],
          },
          {
            'level': 10,
            'reached': false,
            'opens': [
              {'kind': 'builder', 'key': 'queues', 'value': 2},
              {'kind': 'plot', 'key': '6', 'value': 10},
            ],
          },
        ],
      });
  when(() => cubit.fetchCityRecord()).thenAnswer((_) async => {
        'record': {
          'attack_wins': 4,
          'attack_losses': 1,
          'defense_wins': 3,
          'defense_losses': 2,
          'pve_wins': 10,
          'pve_losses': 0,
        },
      });
  when(() => cubit.fetchPowerBreakdown()).thenAnswer((_) async => {
        'total': 1000000,
        'parts': [
          {'key': 'buildings', 'power': 250000},
          {'key': 'troops', 'power': 600000},
        ],
      });
  return cubit;
}


/// Night 1 / stage 5: every screen, on the smallest phones, with big text, in
/// both languages. Only a layout that overflows can fail this test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sizes = [Size(320, 568), Size(360, 640), Size(412, 915)];
  const scales = [1.0, 1.3];
  const locales = [Locale('ar'), Locale('en')];

  late City city;
  late MockCityCubit cubit;
  late AuthCubit auth;

  setUpAll(() async {
    await _sweepLoadCairo();
    city = _sweepCity();
    cubit = _sweepCubit(city);
    auth = _SweepAuthCubit();
    whenListen(auth, const Stream<AuthState>.empty(),
        initialState: const AuthState(status: AuthStatus.unauthenticated));
  });

  Map<String, Widget> screens() => {
        'LoginPage': const LoginPage(),
        'RegisterPage': const RegisterPage(),
        'CityHud': Scaffold(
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
        'SlotSheet (palace)': Scaffold(
          body: Builder(
            builder: (ctx) => SlotSheet(
              slot: CityLayout.slots.firstWhere((s) => s.type == 'palace'),
              hostContext: ctx,
            ),
          ),
        ),
        'ArmySheet (overview)': const Scaffold(body: ArmySheet()),
        'ArmySheet (train)':
            const Scaffold(body: ArmySheet(initialTab: ArmyTab.train)),
        'ArmySheet (heal)':
            const Scaffold(body: ArmySheet(initialTab: ArmyTab.heal)),
        'ResearchTreeScreen': const ResearchTreeScreen(),
        'HeroesScreen': const HeroesScreen(),
        'EmirForgeScreen': const EmirForgeScreen(),
        'AllianceScreen': const AllianceScreen(),
        'AllianceChatScreen': const AllianceChatScreen(
          allianceName: 'فرسان الفجر',
          allianceTag: 'FJR',
          enablePolling: false,
        ),
        'WarScreen': BlocProvider(
          create: (_) => WarCubit(_SweepRallyRepo())..load(),
          child: const WarScreen(),
        ),
        'ReinforcementScreen': BlocProvider(
          create: (_) => ReinforcementCubit(_SweepReinforceRepo())..load(),
          child: const ReinforcementScreen(),
        ),
        'WorldMapScreen':
            const WorldMapScreen(initialX: 200, initialY: 200),
        'RankingsScreen': const RankingsScreen(),
        'EventsScreen': const EventsScreen(),
        'ShopVipScreen': const ShopVipScreen(),
        'PetsHuntScreen': const PetsHuntScreen(),
        'SettingsScreen': const SettingsScreen(),
        'BonusBreakdownScreen': const BonusBreakdownScreen(),
        'BattleScreen': const BattleScreen(),
        'MailScreen': const MailScreen(),
        'SocialScreen': const SocialScreen(),
        'RevengeScreen': const RevengeScreen(),
        'InventoryScreen': const InventoryScreen(),
        'PowerBreakdownScreen': const PowerBreakdownScreen(),
        'BuildingLevelsScreen':
            const BuildingLevelsScreen(type: 'warehouse', myLevel: 7),
        'PalaceMilestonesScreen': const PalaceMilestonesScreen(),
        'EmirInfoScreen': const EmirInfoScreen(),
      };

  testWidgets('no screen overflows on any small phone, in either language',
      (tester) async {
    final all = screens();
    for (final locale in locales) {
      for (final size in sizes) {
        for (final scale in scales) {
          for (final entry in all.entries) {
            phone(tester, size);
            await tester.pumpWidget(_sweepApp(
              entry.value,
              cubit: cubit,
              auth: auth,
              locale: locale,
              scale: scale,
            ));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            final ex = tester.takeException();
            expect(
              ex,
              isNull,
              reason: '${entry.key} overflowed at ${size.width.toInt()}x'
                  '${size.height.toInt()} x$scale ${locale.languageCode}: $ex',
            );
          }
        }
      }
    }
  });
}
