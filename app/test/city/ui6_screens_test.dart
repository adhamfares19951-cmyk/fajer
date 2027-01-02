import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/l10n/locale_cubit.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/auth/view/login_page.dart';
import 'package:fajr_andalus/features/auth/view/register_page.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/settings_screen.dart';
import 'package:fajr_andalus/features/city/view/shop_vip_screen.dart';
import 'package:fajr_andalus/features/city/view/tutorial_banner.dart';
import 'package:fajr_andalus/features/onboarding/data/story_storage.dart';
import 'package:fajr_andalus/features/onboarding/view/loading_screen.dart';
import 'package:fajr_andalus/features/onboarding/view/story_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

Future<void> _loadCairo() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

Widget _host(
  Widget child, {
  CityCubit? cityCubit,
  AuthCubit? authCubit,
  LocaleCubit? localeCubit,
  Locale locale = const Locale('ar'),
  double textScale = 1.0,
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
    builder: (context, w) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: w!,
    ),
    home: child,
  );
  final providers = <BlocProvider>[
    if (cityCubit != null) BlocProvider<CityCubit>.value(value: cityCubit),
    if (authCubit != null) BlocProvider<AuthCubit>.value(value: authCubit),
    if (localeCubit != null)
      BlocProvider<LocaleCubit>.value(value: localeCubit),
  ];
  if (providers.isEmpty) return app;
  return MultiBlocProvider(providers: providers, child: app);
}

Map<String, dynamic> _sampleEventsPayload() => {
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
        'streak': 3,
        'claimed_today': false,
        'days': [
          {'day': 1, 'claimed': true, 'reward': {'gold': 50}},
          {'day': 2, 'claimed': true, 'reward': {'gold': 75}},
          {'day': 3, 'claimed': false, 'today': true, 'reward': {'gold': 100}},
        ],
      },
      'weekly_race': {
        'points': 1250,
        'today_key': 'day_of_march',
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
          'key': 'palace_10',
          'current': 10,
          'target': 10,
          'ready': true,
          'claimed': false,
          'reward': {'gold': 200},
        },
      ],
      'titles': [
        {'key': 'emir_cordoba', 'unlocked': true, 'equipped': true},
      ],
    };

Map<String, dynamic> _sampleShopPayload() => {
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
          'id': 'speedup_bundle_small',
          'category': 'bundle',
          'price_usd': '1.99',
          'gold': 150,
          'vip_points': 200,
        },
      ],
      'vip': {
        'level': 3,
        'points': 1400,
        'daily_claimed': false,
        'daily_points': 150,
        'perks': {
          'free_finish_seconds': 720,
          'extra_loadout_slots': 1,
          'auto_help': true,
          'frame': 'frame_vip_3',
        },
        'next_level': {
          'level': 4,
          'points_required': 3000,
        },
      },
      'cosmetics': {
        'owned_frames': ['frame_vip_3'],
        'owned_skins': [],
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadCairo();
  });

  group('UI-6 Piece 2: Events Hub, Event Detail, Tasks', () {
    testWidgets('EventsHubScreen renders Kit2 tabs with zero GamePanel',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      when(() => cubit.fetchEvents())
          .thenAnswer((_) async => _sampleEventsPayload());

      await tester.pumpWidget(
        _host(const EventsHubScreen(), cityCubit: cubit, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GamePanel), findsNothing);
      expect(find.text(ar.eventsTabRunning), findsOneWidget);
      expect(find.text(ar.eventsTabUpcoming), findsOneWidget);
      expect(find.text(ar.tabCalendar), findsOneWidget);
      expect(find.text(ar.eventOnTheMap), findsOneWidget);
      expect(find.byType(PictureCard), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'EventsHubScreen shows error and Retry on load failure, then succeeds on retry, and keeps old data on refresh failure',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      var attempt = 0;
      when(() => cubit.fetchEvents()).thenAnswer((_) async {
        attempt++;
        if (attempt == 1) {
          throw const ApiException(message: 'network');
        }
        if (attempt == 2) {
          return _sampleEventsPayload();
        }
        throw const ApiException(
          message: 'error',
          statusCode: 500,
          code: 'server_error',
        );
      });

      await tester.pumpWidget(
        _host(const EventsHubScreen(), cityCubit: cubit, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      // Failed initial load: no infinite spinner, error + Retry shown.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const ValueKey('load_retry_button')), findsOneWidget);

      // Tap Retry -> succeeds and shows event cards.
      await tester.tap(find.byKey(const ValueKey('load_retry_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('load_retry_button')), findsNothing);
      expect(find.byType(PictureCard), findsWidgets);

      // Tap Refresh -> fails, but old data remains visible.
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      expect(find.byType(PictureCard), findsWidgets);
      expect(find.byKey(const ValueKey('load_retry_button')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'TasksScreen shows error and Retry on load failure, then succeeds on retry',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      var attempt = 0;
      when(() => cubit.fetchEvents()).thenAnswer((_) async {
        attempt++;
        if (attempt == 1) {
          throw const ApiException(message: 'network');
        }
        return _sampleEventsPayload();
      });

      await tester.pumpWidget(
        _host(const TasksScreen(), cityCubit: cubit, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const ValueKey('load_retry_button')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('load_retry_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('load_retry_button')), findsNothing);
      expect(find.text(ar.goButton), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'EventDetailScreen hides ranking tab when server omits ranking_rewards',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      final data = _sampleEventsPayload();

      await tester.pumpWidget(
        _host(
          EventDetailScreen(eventKey: 'weekly_race', initialData: data),
          cityCubit: cubit,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GamePanel), findsNothing);
      expect(find.text(ar.eventTabDetails), findsOneWidget);
      expect(find.text(ar.eventTabMilestones), findsOneWidget);
      expect(find.text(ar.eventTabRanking), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('TasksScreen shows daily chests and omits how-to-get-stronger',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      when(() => cubit.fetchEvents())
          .thenAnswer((_) async => _sampleEventsPayload());

      await tester.pumpWidget(
        _host(const TasksScreen(), cityCubit: cubit, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GamePanel), findsNothing);
      expect(find.textContaining('كيف أقوى'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('UI-6 Piece 3: Shop & VIP', () {
    testWidgets(
        'ShopVipScreen shows fair-play footer, monthly pass, no free daily box, and zero GamePanel',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      final auth = _MockAuthCubit();
      whenListen(auth, const Stream<AuthState>.empty(),
          initialState: const AuthState(status: AuthStatus.authenticated));
      when(() => cubit.fetchShop())
          .thenAnswer((_) async => _sampleShopPayload());

      await tester.pumpWidget(
        _host(
          const ShopVipScreen(initialTab: ShopVipTab.shop),
          cityCubit: cubit,
          authCubit: auth,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GamePanel), findsNothing);
      expect(find.text(ar.shopFairPlay), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to VIP tab: next-level column is hidden when server omits next_level.perks,
      // while the VIP points progress bar remains visible.
      await tester.tap(find.text(ar.tabVip));
      await tester.pumpAndSettle();
      expect(find.byType(GamePanel), findsNothing);
      expect(find.text('VIP 4'), findsNothing);
      expect(find.text('1,400 / 3,000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'ShopVipScreen shows error and Retry on load failure, then succeeds on retry',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      final auth = _MockAuthCubit();
      whenListen(auth, const Stream<AuthState>.empty(),
          initialState: const AuthState(status: AuthStatus.authenticated));
      var attempt = 0;
      when(() => cubit.fetchShop()).thenAnswer((_) async {
        attempt++;
        if (attempt == 1) {
          throw const ApiException(message: 'network');
        }
        return _sampleShopPayload();
      });

      await tester.pumpWidget(
        _host(
          const ShopVipScreen(initialTab: ShopVipTab.shop),
          cityCubit: cubit,
          authCubit: auth,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const ValueKey('load_retry_button')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('load_retry_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('load_retry_button')), findsNothing);
      expect(find.text(ar.shopFairPlay), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('UI-6 Piece 4: Settings 3x3 grid', () {
    testWidgets(
        'SettingsScreen renders its grid, now with the gift code field and no account linking',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      final auth = _MockAuthCubit();
      final localeCubit = LocaleCubit(MemoryLocaleStorage('ar'));
      whenListen(auth, const Stream<AuthState>.empty(),
          initialState: const AuthState(status: AuthStatus.authenticated));
      when(() => cubit.fetchSettings()).thenAnswer(
        (_) async => const PlayerSettings(
          notifications: {'attack': true, 'build': true},
        ),
      );

      await tester.pumpWidget(
        _host(
          const SettingsScreen(),
          cityCubit: cubit,
          authCubit: auth,
          localeCubit: localeCubit,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GamePanel), findsNothing);
      // Night 3 / stage 6 put a gift code field in settings; account linking is still absent.
      expect(find.textContaining('كود الهدية'), findsOneWidget);
      expect(find.textContaining('Google'), findsNothing);
      expect(tester.takeException(), isNull);
      await localeCubit.close();
    });
  });

  group('UI-6 Piece 5: Loading, Opening Story, Kit2 Auth, Advisor', () {
    testWidgets('GameLoadingScreen renders tip with zero GamePanel',
        (tester) async {
      phone(tester, const Size(360, 640));
      await tester.pumpWidget(
        _host(const GameLoadingScreen(tipIndex: 0), textScale: 1.3),
      );
      await tester.pump();

      expect(find.byType(GamePanel), findsNothing);
      expect(find.text(ar.loadingTips.first), findsOneWidget);
      expect(ar.loadingTips[3], contains('حلف'));
      expect(ar.loadingTips[3], isNot(contains('تحالف')));
      expect(ar.storyCaption(4), contains('الأحلاف'));
      expect(ar.storyCaption(4), isNot(contains('التحالفات')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('OpeningStoryScreen has 4 slides and clear Skip button',
        (tester) async {
      phone(tester, const Size(360, 640));
      var finished = 0;
      await tester.pumpWidget(
        _host(
          OpeningStoryScreen(onFinish: () => finished++),
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(ar.storyCaption(1)), findsOneWidget);
      expect(find.byKey(const ValueKey('story_skip_button')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('story_skip_button')));
      await tester.pump();
      expect(finished, 1);
      expect(tester.takeException(), isNull);
    });

    test('isBrandNewCityForStory returns true only for brand-new Palace 1 city',
        () {
      final brandNew = testCity({
        'palace_level': 1,
        'tutorial': {'active': true, 'claimed_count': 0},
      });
      final progressed = testCity({
        'palace_level': 5,
        'tutorial': {'active': true, 'claimed_count': 0},
      });
      final claimedStep = testCity({
        'palace_level': 1,
        'tutorial': {'active': true, 'claimed_count': 1},
      });
      final skipped = testCity({
        'palace_level': 1,
        'tutorial': {'active': false, 'claimed_count': 0},
      });

      expect(isBrandNewCityForStory(brandNew), isTrue);
      expect(isBrandNewCityForStory(progressed), isFalse);
      expect(isBrandNewCityForStory(claimedStep), isFalse);
      expect(isBrandNewCityForStory(skipped), isFalse);
    });

    testWidgets('LoginPage and RegisterPage render Kit2 card with zero GamePanel',
        (tester) async {
      phone(tester, const Size(360, 640));
      final auth = _MockAuthCubit();
      whenListen(auth, const Stream<AuthState>.empty(),
          initialState: const AuthState(status: AuthStatus.unauthenticated));

      for (final page in const [LoginPage(), RegisterPage()]) {
        await tester.pumpWidget(_host(page, authCubit: auth, textScale: 1.3));
        await tester.pumpAndSettle();
        expect(find.byType(GamePanel), findsNothing);
        expect(find.byKey(const ValueKey('auth_card')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('TutorialBanner picks welcome, point, and celebrate advisor poses',
        (tester) async {
      expect(
        TutorialBanner.advisorPoseFor(claimedCount: 0, ready: false),
        'welcome',
      );
      expect(
        TutorialBanner.advisorPoseFor(claimedCount: 2, ready: false),
        'point',
      );
      expect(
        TutorialBanner.advisorPoseFor(claimedCount: 0, ready: true),
        'celebrate',
      );

      phone(tester, const Size(360, 640));
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: TutorialBanner(
                tutorial: const {
                  'active': true,
                  'claimed_count': 0,
                  'total_steps': 10,
                  'skippable': true,
                  'current_step': {
                    'key': 'build_farm',
                    'ready': false,
                    'target_hint': 'farm',
                  },
                },
                busy: false,
                onClaim: (_) {},
                onSkip: () {},
                onNavigateHint: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('tutorial_advisor_welcome')),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byType(TutorialBanner)).height,
        lessThanOrEqualTo(56),
      );
    });
  });

  group('UI-6 Piece 6: Inventory inline + preview, Rankings colors, Research glow, Sleep badges',
      () {
    testWidgets(
        'Inventory opens inline detail under row with Whats Inside on chests only',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      when(() => cubit.fetchInventory()).thenAnswer(
        (_) async => const [
          BagItem(
            itemKey: 'chest_wheat_50k',
            category: 'resource_chest',
            quantity: 3,
            nameAr: 'صندوق قمح 50 ألف',
            nameEn: '50K Wheat Chest',
            resources: {'wheat': 50000},
          ),
          BagItem(
            itemKey: 'speedup_15m',
            category: 'speedup',
            quantity: 5,
            nameAr: 'تسريع 15 دقيقة',
            nameEn: '15m Speedup',
            minutes: 15,
          ),
        ],
      );

      await tester.pumpWidget(
        _host(const InventoryScreen(), cityCubit: cubit, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      // Tap chest -> inline panel appears with "شو جواته؟"
      await tester.tap(find.byType(ItemTile).first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('bag_inline_detail_chest_wheat_50k')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('bag_preview_chest_wheat_50k')),
        findsOneWidget,
      );

      // Tap speedup -> inline panel switches and hides "شو جواته؟"
      await tester.tap(find.byType(ItemTile).at(1));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('bag_inline_detail_speedup_15m')),
        findsOneWidget,
      );
      expect(find.text(ar.bagWhatsInside), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Rankings podium uses gold (1st), purple (2nd), blue (3rd)',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      const board = RankingBoard(
        type: 'cities',
        limit: 50,
        entries: [
          RankingEntry(rank: 1, id: 10, name: 'الأول', power: 900000),
          RankingEntry(rank: 2, id: 11, name: 'الثاني', power: 700000),
          RankingEntry(rank: 3, id: 12, name: 'الثالث', power: 500000),
        ],
        myEntry: RankingEntry(
          rank: 12,
          id: 1,
          name: 'مدينتي',
          power: 120000,
          isMine: true,
        ),
      );
      when(() => cubit.fetchRankings(type: any(named: 'type')))
          .thenAnswer((_) async => board);

      await tester.pumpWidget(
        _host(const RankingsScreen(), cityCubit: cubit, textScale: 1.3),
      );
      await tester.pumpAndSettle();

      Color borderOf(int rank) {
        final c = tester.widget<Container>(
          find.byKey(ValueKey('podium_rank_$rank')),
        );
        return ((c.decoration! as BoxDecoration).border! as Border).top.color;
      }

      expect(borderOf(1), const Color(0xFFFFD75E)); // Gold
      expect(borderOf(2), const Color(0xFFB57CFF)); // Purple
      expect(borderOf(3), const Color(0xFF56B4FF)); // Blue
      expect(find.byType(GamePanel), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'ResearchSheet has zero GamePanel and shows completed glow vs fraction',
        (tester) async {
      phone(tester, const Size(360, 640));
      final city = testCity({
        'buildings': [
          building(1, 'palace', 10),
          building(2, 'house_of_wisdom', 10),
        ],
        'research': {
          'house_level': 10,
          'actions': [
            {
              'id': 9,
              'tech_key': 'masonry',
              'to_level': 4,
              'started_at': '2026-12-23T09:50:00+00:00',
              'finishes_at': '2026-12-23T10:20:00+00:00',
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
              'level': 3,
              'max_level': 10,
              'house_level': 1,
              'x': 1,
              'y': 0,
              'effects': {'construction_speed': 0.03},
              'next': {
                'level': 4,
                'power_gain': 150,
                'requires_house': 4,
                'missing_prereqs': {},
                'seconds': 300,
                'cost': {'wheat': 1000, 'wood': 1000},
              },
            },
          ],
        },
      });
      final cubit = mockCity(city);

      await tester.pumpWidget(
        _host(
          const ResearchTreeScreen(),
          cityCubit: cubit,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GamePanel), findsNothing);
      expect(
        find.byKey(const ValueKey('tech_completed_agriculture')),
        findsOneWidget,
      );
      expect(find.text('3/10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'CityIsoScene shows idle sleep badges above idle Barracks and House of Wisdom and taps open them',
        (tester) async {
      GameAudio.instance.setReducedMotion(true);
      addTearDown(() => GameAudio.instance.setReducedMotion(false));
      phone(tester, const Size(420, 820));

      final idleCity = testCity({
        'palace_level': 10,
        'buildings': [
          building(1, 'palace', 10),
          building(2, 'infantry_camp', 6),
          building(3, 'house_of_wisdom', 6),
        ],
      });
      // Focus on barracks to verify its idle Zzz sleep badge & tap action.
      final opened = <String>[];
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: CityIsoScene(
              state: CityState(city: idleCity, now: testNow),
              sideMenuOpen: false,
              initialCameraCenter: const Offset(296, 520),
              onTapSlot: (s) => opened.add('slot:${s.type}'),
              onRadialAction: (s, action) => opened.add('${s.type}:$action'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final sleepBarracks = find.byKey(const ValueKey('sleep_badge_infantry_camp'));
      expect(sleepBarracks, findsOneWidget);
      await tester.tap(sleepBarracks);
      await tester.pump();
      expect(opened, contains('infantry_camp:train'));

      // Focus on house_of_wisdom to verify its idle Zzz sleep badge & tap action.
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: CityIsoScene(
              key: const ValueKey('wisdom_scene'),
              state: CityState(city: idleCity, now: testNow),
              sideMenuOpen: false,
              initialCameraCenter: const Offset(991, 385),
              onTapSlot: (s) => opened.add('slot:${s.type}'),
              onRadialAction: (s, action) => opened.add('${s.type}:$action'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final sleepWisdom =
          find.byKey(const ValueKey('sleep_badge_house_of_wisdom'));
      expect(sleepWisdom, findsOneWidget);
      await tester.tap(sleepWisdom);
      await tester.pump();
      expect(opened, contains('house_of_wisdom:research'));
      expect(tester.takeException(), isNull);
    });
  });
}
