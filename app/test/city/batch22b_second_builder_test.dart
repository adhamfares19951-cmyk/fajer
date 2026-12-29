import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_page.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

Widget _hud(
  City city, {
  Locale locale = const Locale('ar'),
  void Function(BuildAction action)? onBuilderTap,
}) {
  return arabicApp(
    locale: locale,
    Scaffold(
      body: CityHud(
        state: CityState(city: city, now: testNow),
        sideMenuOpen: false,
        onToggleSideMenu: () {},
        onAvatar: () {},
        onBuilderTap: onBuilderTap ?? (_) {},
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
}

void main() {
  testWidgets(
      'below Palace 10: second builder shows locked with unlock requirement and 1 active action fills builders',
      (tester) async {
    phone(tester, const Size(360, 800));
    final city = testCity({
      'palace_level': 9,
      'rules': {
        'builder_queues': 1,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [
        building(1, 'palace', 9),
        building(2, 'farm', 5, plot: 1),
      ],
      'actions': [
        {
          'id': 11,
          'building_id': 2,
          'building_type': 'farm',
          'to_level': 6,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow.add(const Duration(minutes: 45)).toIso8601String(),
        },
      ],
    });

    expect(city.builderBusy, isTrue);
    expect(city.rules.secondBuilderPalaceLevel, 10);

    await tester.pumpWidget(_hud(city));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('builder_slot_1')), findsOneWidget);
    expect(find.byKey(const Key('builder_slot_2')), findsOneWidget);
    expect(find.text('يُفتح عند القصر 10'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.byKey(const Key('builder_speedup_1')), findsOneWidget);
    expect(find.byKey(const Key('builder_speedup_2')), findsNothing);

    await tester.pumpWidget(_hud(city, locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Unlocks at palace 10'), findsOneWidget);
  });

  testWidgets(
      'at Palace 10+: two builders run independently on 360px, speedup taps target the right action, and 1 busy keeps upgrade enabled',
      (tester) async {
    phone(tester, const Size(360, 800));

    final oneBusyCity = testCity({
      'palace_level': 10,
      'resources': [
        stock('wheat', 500000, capacity: 1000000),
        stock('wood', 500000, capacity: 1000000),
        stock('stone', 500000, capacity: 1000000),
        stock('dinar', 500000, capacity: 1000000),
      ],
      'rules': {
        'builder_queues': 2,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [
        building(1, 'palace', 10),
        building(2, 'farm', 5, plot: 1),
        building(3, 'sawmill', 5, plot: 2, next: {
          'level': 6,
          'cost': {'wheat': 1000, 'wood': 1000},
          'seconds': 300,
          'power_gain': 50,
          'requires_palace': 6,
        }),
      ],
      'actions': [
        {
          'id': 11,
          'building_id': 2,
          'building_type': 'farm',
          'to_level': 6,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow.add(const Duration(hours: 2)).toIso8601String(),
        },
      ],
    });

    expect(oneBusyCity.builderBusy, isFalse);

    // SlotSheet for sawmill stays enabled when only 1 of 2 builders is busy.
    final sawmillSlot = CityLayout.slots.firstWhere((s) => s.plot == 2);
    await tester.pumpWidget(
      arabicApp(
        cubit: mockCity(oneBusyCity),
        Scaffold(
          body: Builder(
            builder: (ctx) => SlotSheet(slot: sawmillSlot, hostContext: ctx),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final upgradeBtn = tester.widget<GameButton>(
      find.widgetWithText(GameButton, ar.upgrade),
    );
    expect(upgradeBtn.onTap, isNotNull);

    // Both builders busy: 2 distinct buildings, timers & speedup buttons on 360px.
    final twoBusyCity = testCity({
      'palace_level': 10,
      'rules': {
        'builder_queues': 2,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [
        building(1, 'palace', 10),
        building(2, 'farm', 5, plot: 1),
        building(3, 'sawmill', 5, plot: 2),
      ],
      'actions': [
        {
          'id': 11,
          'building_id': 2,
          'building_type': 'farm',
          'to_level': 6,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow
              .add(const Duration(days: 119, hours: 18))
              .toIso8601String(),
        },
        {
          'id': 22,
          'building_id': 3,
          'building_type': 'sawmill',
          'to_level': 6,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow.add(const Duration(hours: 2)).toIso8601String(),
        },
      ],
    });
    expect(twoBusyCity.builderBusy, isTrue);

    final tappedActions = <int>[];
    await tester.pumpWidget(
      _hud(twoBusyCity, onBuilderTap: (a) => tappedActions.add(a.id)),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('builder_speedup_1')), findsOneWidget);
    expect(find.byKey(const Key('builder_speedup_2')), findsOneWidget);
    expect(find.text('\u2067119 يوم 18 ساعة\u2069'), findsOneWidget);

    // Sorted stably by startedAt then id: slot 1 = farm (11), slot 2 = sawmill (22).
    await tester.tap(find.byKey(const Key('builder_speedup_1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('builder_speedup_2')));
    await tester.pump();
    expect(tappedActions, [11, 22]);
  });

  testWidgets('CityScene draws timer bubbles for both active buildings',
      (tester) async {
    phone(tester, const Size(400, 800));
    final city = testCity({
      'palace_level': 10,
      'rules': {
        'builder_queues': 2,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [
        building(1, 'palace', 10),
        building(2, 'hero_hall', 4),
      ],
      'actions': [
        {
          'id': 1,
          'building_id': 1,
          'building_type': 'palace',
          'to_level': 11,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow.add(const Duration(hours: 3)).toIso8601String(),
        },
        {
          'id': 2,
          'building_id': 2,
          'building_type': 'hero_hall',
          'to_level': 5,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow.add(const Duration(hours: 5)).toIso8601String(),
        },
      ],
    });

    await tester.pumpWidget(
      arabicApp(
        Scaffold(
          body: CityScene(
            state: CityState(city: city, now: testNow),
            onTapSlot: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('\u20663:00:00\u2069'), findsOneWidget);
    expect(find.text('\u20665:00:00\u2069'), findsOneWidget);
  });

  testWidgets('CityPage shows short unlock message when 2nd builder unlocks',
      (tester) async {
    phone(tester, const Size(360, 800));
    final controller = StreamController<CityState>.broadcast();
    addTearDown(controller.close);

    final cubit = MockCityCubit();
    when(() => cubit.rewards).thenAnswer((_) => const Stream<Reward>.empty());
    when(() => cubit.destinations)
        .thenAnswer((_) => const Stream<CityDestination>.empty());

    final city9 = testCity({
      'palace_level': 9,
      'rules': {
        'builder_queues': 1,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [building(1, 'palace', 9)],
    });
    final city10 = testCity({
      'palace_level': 10,
      'rules': {
        'builder_queues': 2,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [building(1, 'palace', 10)],
    });

    whenListen(
      cubit,
      controller.stream,
      initialState: CityState(city: city9, now: testNow),
    );

    await tester.pumpWidget(arabicApp(const CityPage(), cubit: cubit));
    await tester.pump();

    controller.add(CityState(city: city10, now: testNow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text(ar.secondBuilderUnlocked), findsOneWidget);
  });

  testWidgets(
      '_BuilderPill sorts by startedAt then id so slots do not swap after speedup',
      (tester) async {
    phone(tester, const Size(360, 800));

    // Action 20 started FIRST (t-10m) and finishes LATER (t+2h).
    // Action 21 started SECOND (t-2m) and was sped up so it finishes SOONER (t+10m).
    // Slot 1 MUST stay Action 20 (farm), Slot 2 MUST stay Action 21 (sawmill).
    final city = testCity({
      'palace_level': 10,
      'rules': {
        'builder_queues': 2,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [
        building(1, 'palace', 10),
        building(2, 'farm', 5, plot: 1),
        building(3, 'sawmill', 5, plot: 2),
      ],
      'actions': [
        {
          'id': 21,
          'building_id': 3,
          'building_type': 'sawmill',
          'to_level': 6,
          'started_at':
              testNow.subtract(const Duration(minutes: 2)).toIso8601String(),
          'finishes_at':
              testNow.add(const Duration(minutes: 10)).toIso8601String(),
        },
        {
          'id': 20,
          'building_id': 2,
          'building_type': 'farm',
          'to_level': 6,
          'started_at':
              testNow.subtract(const Duration(minutes: 10)).toIso8601String(),
          'finishes_at': testNow.add(const Duration(hours: 2)).toIso8601String(),
        },
      ],
    });

    await tester.pumpWidget(_hud(city));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(const Key('builder_slot_1')),
        matching: find.textContaining(ar.building('farm')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('builder_slot_2')),
        matching: find.textContaining(ar.building('sawmill')),
      ),
      findsOneWidget,
    );

    // Equal startedAt tie-breaks by ascending id.
    final sameStartCity = testCity({
      'palace_level': 10,
      'rules': {
        'builder_queues': 2,
        'second_builder_palace_level': 10,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [
        building(1, 'palace', 10),
        building(2, 'farm', 5, plot: 1),
        building(3, 'sawmill', 5, plot: 2),
      ],
      'actions': [
        {
          'id': 35,
          'building_id': 3,
          'building_type': 'sawmill',
          'to_level': 6,
          'started_at': testNow.toIso8601String(),
          'finishes_at':
              testNow.add(const Duration(minutes: 5)).toIso8601String(),
        },
        {
          'id': 30,
          'building_id': 2,
          'building_type': 'farm',
          'to_level': 6,
          'started_at': testNow.toIso8601String(),
          'finishes_at': testNow.add(const Duration(hours: 3)).toIso8601String(),
        },
      ],
    });

    await tester.pumpWidget(_hud(sameStartCity));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(const Key('builder_slot_1')),
        matching: find.textContaining(ar.building('farm')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('builder_slot_2')),
        matching: find.textContaining(ar.building('sawmill')),
      ),
      findsOneWidget,
    );
  });
}
