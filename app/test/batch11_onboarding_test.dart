import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/l10n/locale_cubit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/guide_step.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/guide_spotlight.dart';
import 'package:fajr_andalus/features/city/view/settings_screen.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:fajr_andalus/features/city/view/tutorial_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'support/city_harness.dart';

class _MockLocaleCubit extends MockCubit<Locale> implements LocaleCubit {}

Widget _wrap(Widget child, {CityCubit? cubit}) {
  final app = MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const [
      AppStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );
  if (cubit == null) return app;
  final localeCubit = _MockLocaleCubit();
  when(() => localeCubit.state).thenReturn(const Locale('ar'));
  return MultiBlocProvider(
    providers: [
      BlocProvider<CityCubit>.value(value: cubit),
      BlocProvider<LocaleCubit>.value(value: localeCubit),
    ],
    child: app,
  );
}

void main() {
  testWidgets('TutorialBanner requires confirmation before skipping',
      (tester) async {
    var skipped = false;
    final tutorial = {
      'active': true,
      'skippable': true,
      'skipped': false,
      'completed': false,
      'claimed_count': 0,
      'total_steps': 10,
      'current_step': {
        'key': 'upgrade_palace_2',
        'order': 1,
        'target_hint': 'palace',
        'reward': {'wheat': 500, 'wood': 500},
        'claimed': false,
        'ready': false,
      },
    };

    await tester.pumpWidget(_wrap(
      TutorialBanner(
        tutorial: tutorial,
        busy: false,
        onClaim: (_) {},
        onSkip: () => skipped = true,
        onNavigateHint: (_) {},
      ),
    ));
    await tester.pumpAndSettle();

    // Expand banner and verify reward preview chip renders.
    await tester.tap(find.text('0/10'));
    await tester.pumpAndSettle();
    expect(find.text('+500'), findsWidgets);

    // Tap Skip -> confirmation dialog opens, onSkip not called yet.
    await tester.tap(find.text('تخطي'));
    await tester.pumpAndSettle();
    expect(find.text('تخطي دليل البداية؟'), findsOneWidget);
    expect(skipped, isFalse);

    // Confirm -> onSkip fires.
    await tester.tap(find.text('تخطي').last);
    await tester.pumpAndSettle();
    expect(skipped, isTrue);
  });

  testWidgets('GuideSpotlight shows active glow+arrow only when active',
      (tester) async {
    await tester.pumpWidget(_wrap(
      const GuideSpotlight(active: false, child: Text('زر')),
    ));
    expect(find.byKey(const Key('guide_spotlight_active')), findsNothing);

    await tester.pumpWidget(_wrap(
      const GuideSpotlight(active: true, child: Text('زر')),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('guide_spotlight_active')), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
  });

  testWidgets('a list scrolls to the button the guide wants', (tester) async {
    Future<void> show({required bool low}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              GuideSpotlight(active: !low, child: const Text('high')),
              const SizedBox(height: 900),
              GuideSpotlight(active: low, child: const Text('low')),
              const SizedBox(height: 400),
            ]),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    await show(low: true);
    expect(tester.getRect(find.text('low')).bottom, lessThanOrEqualTo(600));
    // The next step's button is further up.
    await show(low: false);
    expect(tester.getRect(find.text('high')).top, greaterThanOrEqualTo(0));
  });

  testWidgets('SettingsScreen shows resume tutorial button when skipped',
      (tester) async {
    final cubit = MockCityCubit();
    final city = testCity({
      'tutorial': {
        'active': false,
        'skippable': true,
        'skipped': true,
        'completed': false,
        'claimed_count': 1,
        'total_steps': 10,
      },
    });
    final state = CityState(city: city, now: testNow);
    when(() => cubit.state).thenReturn(state);
    when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.fetchSettings()).thenAnswer(
      (_) async => const PlayerSettings(
        notifications: {'timers': true},
        blocked: [],
      ),
    );
    when(() => cubit.resumeTutorial()).thenAnswer((_) async {});

    await tester.pumpWidget(_wrap(const SettingsScreen(), cubit: cubit));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('إعادة دليل البداية'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('إعادة دليل البداية'), findsOneWidget);

    await tester.tap(find.text('إعادة دليل البداية'));
    await tester.pumpAndSettle();
    verify(() => cubit.resumeTutorial()).called(1);
  });

  testWidgets('EventsScreen Starter tab shows 3 days, Go button, and Day 2 lock',
      (tester) async {
    final cubit = MockCityCubit();
    final city = testCity({
      'palace_level': 2,
      'tutorial': {
        'active': true,
        'starter_day': 1,
        'starter_active': true,
        'starter_quests': [
          {
            'key': 'd1_palace_3',
            'day': 1,
            'unlocked': true,
            'progress': 2,
            'target': 3,
            'target_hint': 'palace',
            'reward': {'wheat': 1200},
            'claimed': false,
            'ready': false,
          },
          {
            'key': 'd2_join_or_create_alliance',
            'day': 2,
            'unlocked': false,
            'progress': 0,
            'target': 1,
            'target_hint': 'alliance',
            'reward': {'gold': 40},
            'claimed': false,
            'ready': false,
          },
        ],
      },
    });
    final state = CityState(city: city, now: testNow);
    when(() => cubit.state).thenReturn(state);
    when(() => cubit.stream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.fetchEvents()).thenAnswer((_) async => {
          'day': '2026-12-23',
          'kingdom_timezone': 'Asia/Riyadh',
          'daily': {'points': 0, 'chests': [], 'quests': []},
          'sign_in': {'streak_day': 0, 'claimed_today': false, 'days': []},
          'achievements': [],
          'titles': [],
          'weekly_race': {'day_name': 'اليوم', 'points': 0, 'milestones': []},
          'seasonal': [],
        });

    await tester.pumpWidget(_wrap(
      const EventsScreen(initialTab: EventsTab.starter),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.text('مهام البداية (أول 3 أيام)'), findsOneWidget);
    expect(find.text('ارفع القصر إلى المستوى 3'), findsOneWidget);
    expect(find.text('روح'), findsOneWidget);
    expect(find.text('انضم أو أنشئ تحالفاً'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });

  final next = {
    'level': 2,
    'cost': {'wheat': 100},
    'seconds': 120,
    'power_gain': 5,
  };

  Future<void> show(WidgetTester tester, City city, Widget home) async {
    phone(tester);
    await tester.pumpWidget(arabicApp(home, cubit: mockCity(city)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder spotlightOn(String text) => find.ancestor(
        of: find.text(text),
        matching: find.byKey(const Key('guide_spotlight_active')),
      );

  testWidgets('the city shows the arrow over every building the guide names',
      (tester) async {
    for (final (key, hint) in const [
      ('upgrade_palace_2', 'palace'),
      ('build_warehouse', 'warehouse'),
      ('build_hero_hall', 'hero_hall'),
      ('first_research', 'research'),
    ]) {
      final city = testCity({
        'tutorial': _guideAt(key, hint),
        'buildings': [building(1, 'palace', 2, next: next)],
      });
      CitySlot? tapped;
      await show(
        tester,
        city,
        Scaffold(
          body: CityScene(
            state: CityState(city: city, now: testNow),
            onTapSlot: (slot) => tapped = slot,
          ),
        ),
      );

      final arrow = find.byKey(const Key('guide_building_arrow'));
      expect(arrow, findsOneWidget, reason: key);
      final at = tester.getCenter(arrow);
      expect(at.dx, inInclusiveRange(24, 376), reason: key);
      expect(at.dy, inInclusiveRange(140, 660), reason: key);

      await tester.tap(arrow);
      expect(tapped?.type, hint == 'research' ? 'house_of_wisdom' : hint);
    }
  });

  testWidgets('a finished step moves the arrow to the claim button',
      (tester) async {
    final guide = _guideAt('upgrade_palace_2', 'palace', ready: true);
    expect(GuideStep.of(testCity({'tutorial': guide}))!.building, isNull);

    await tester.pumpWidget(_wrap(TutorialBanner(
      tutorial: guide,
      busy: false,
      onClaim: (_) {},
      onSkip: () {},
      onNavigateHint: (_) {},
    )));
    await tester.pump(const Duration(milliseconds: 300));
    expect(spotlightOn('استلام المكافأة'), findsOneWidget);
  });

  testWidgets('inside the palace sheet the arrow is on the upgrade button',
      (tester) async {
    final city = testCity({
      'tutorial': _guideAt('upgrade_palace_2', 'palace'),
      'resources': [stock('wheat', 5000)],
      'buildings': [building(1, 'palace', 1, next: next)],
    });
    await show(
      tester,
      city,
      Scaffold(
        body: Builder(
          builder: (context) => SlotSheet(
            slot: CityLayout.slots.firstWhere((s) => s.type == 'palace'),
            hostContext: context,
          ),
        ),
      ),
    );
    expect(spotlightOn(ar.upgrade), findsOneWidget);
  });

  test('starter speed-ups count only for paid timers up to 15 minutes', () {
    int left(Duration d, {int n = 5}) => testCity({
          'tutorial': _guideAt('x', 'palace', speedups: n),
        }).starterSpeedupsFor(d);

    expect(left(const Duration(minutes: 15)), 5);
    expect(left(const Duration(minutes: 15, milliseconds: 1)), 0);
    expect(left(const Duration(seconds: 1)), 0);
    expect(left(const Duration(minutes: 10), n: 0), 0);
    expect(testCity().starterSpeedupsFor(const Duration(minutes: 10)), 0);
  });
}

Map<String, dynamic> _guideAt(String key, String hint,
        {bool ready = false, int speedups = 5}) =>
    {
      'active': true,
      'skippable': true,
      'claimed_count': 0,
      'total_steps': 10,
      'free_speedups_remaining': speedups,
      'free_speedups_max_seconds': 900,
      'current_step': {
        'key': key,
        'target_hint': hint,
        'reward': <String, dynamic>{},
        'ready': ready,
      },
    };
