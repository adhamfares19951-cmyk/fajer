import 'dart:async';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/app.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/confirm_dialog.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/city_page.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

const _en = AppStrings(Locale('en'));

Map<String, dynamic> _guide(String hint) => {
      'active': true,
      'skippable': true,
      'claimed_count': 0,
      'total_steps': 10,
      'current_step': {
        'key': 'x',
        'target_hint': hint,
        'reward': {'wheat': 500, 'wood': 500},
        'ready': false,
      },
    };

Map<String, dynamic> _upgrade({
  int id = 1,
  int building = 1,
  String type = 'palace',
  Duration left = const Duration(hours: 2),
}) =>
    {
      'id': id,
      'building_id': building,
      'building_type': type,
      'to_level': 6,
      'started_at': testNow.toIso8601String(),
      'finishes_at': testNow.add(left).toIso8601String(),
    };

City _city([Map<String, dynamic> extra = const {}]) => testCity({
      'gold': 35644,
      'rules': {
        'builder_queues': 1,
        'free_finish_seconds': 180,
        'speedup_gold_per_minute': 1,
      },
      'buildings': [building(1, 'palace', 5), building(2, 'barracks', 3)],
      ...extra,
    });

Future<MockCityCubit> _openCity(WidgetTester tester, City city,
    {Size size = const Size(360, 640), Locale? locale}) async {
  phone(tester, size);
  final cubit = mockCity(city);
  when(() => cubit.rewards).thenAnswer((_) => const Stream<Reward>.empty());
  when(() => cubit.destinations)
      .thenAnswer((_) => const Stream<CityDestination>.empty());
  await tester
      .pumpWidget(arabicApp(const CityPage(), cubit: cubit, locale: locale));
  // The bars are measured, then the city moves under them.
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return cubit;
}

Matrix4 _view(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!
    .value;

double _palaceTop(WidgetTester tester) {
  final view = _view(tester);
  return view.entry(1, 3) + CityIsoLayout.palaceTop * view.entry(0, 0);
}

/// The lowest edge of anything standing over the city at the top.
double _barsBottom(WidgetTester tester) =>
    tester
        .getBottomLeft(find.byWidgetPredicate((w) =>
            w is GameAssetImage && w.assetPath == GameArt.menu('settings')))
        .dy +
    6;

/// The guide's arrow never stops moving, so nothing here ever settles.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  group('palace under the bars', () {
    for (final size in const [Size(360, 640), Size(400, 860)]) {
      for (final guided in [false, true]) {
        testWidgets('opens in full: $size, guide $guided', (tester) async {
          await _openCity(
            tester,
            _city({
              if (guided) 'tutorial': _guide('palace'),
              'actions': [_upgrade()],
            }),
            size: size,
          );
          expect(_palaceTop(tester), greaterThanOrEqualTo(_barsBottom(tester)));

          final timer = tester.getRect(
            find
                .descendant(
                    of: find.byType(CityScene),
                    matching:
                        find.text(ar.formatClock(const Duration(hours: 2))))
                .first,
          );
          final name = tester.getRect(find
              .descendant(
                  of: find.byType(CityScene),
                  matching: find.text(ar.building('palace')))
              .first);
          final pill =
              tester.getRect(find.byKey(const Key('builder_speedup_1')));
          expect(timer.top, greaterThan(_barsBottom(tester)));
          expect(name.bottom, lessThan(pill.top));
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('the zoom changes nothing: it always comes down in full',
        (tester) async {
      await _openCity(tester, _city({'tutorial': _guide('palace')}));
      final viewer =
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      for (final scale in [viewer.minScale, 0.8, viewer.maxScale]) {
        viewer.transformationController!.value =
            Matrix4.diagonal3Values(scale, scale, scale)
              ..setEntry(0, 3, -(724 * scale - 180))
              ..setEntry(1, 3, -200);
        await tester.pump();
        for (var i = 0; i < 3; i++) {
          await tester.dragFrom(const Offset(120, 330), const Offset(0, 250));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(_palaceTop(tester), greaterThanOrEqualTo(_barsBottom(tester)),
            reason: 'zoom $scale');
        // And the sky never comes lower than the bars need.
        expect(_view(tester).entry(1, 3), lessThan(_barsBottom(tester) + 12),
            reason: 'zoom $scale');
      }
    });

    testWidgets('two fingers zoom out to the whole city from the opening view',
        (tester) async {
      await _openCity(tester, _city({'tutorial': _guide('palace')}));
      final viewer =
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      final a = await tester.startGesture(const Offset(100, 333), pointer: 1);
      final b = await tester.startGesture(const Offset(340, 333), pointer: 2);
      for (var i = 0; i < 20; i++) {
        await a.moveBy(const Offset(5.5, 0));
        await b.moveBy(const Offset(-5.5, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await _settle(tester);
      expect(_view(tester).entry(0, 0), closeTo(viewer.minScale, .01));
    });

    testWidgets('the sky covers everything above the picture', (tester) async {
      await _openCity(tester, _city({'tutorial': _guide('palace')}));
      final viewer =
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      final scale = viewer.minScale;
      viewer.transformationController!.value =
          Matrix4.diagonal3Values(scale, scale, scale)..setEntry(1, 3, 9999);
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(const Key('iso_sky'))).dy,
          lessThanOrEqualTo(0.5));
    });

    testWidgets('opening the guide pushes the palace down with it',
        (tester) async {
      await _openCity(tester, _city({'tutorial': _guide('palace')}));
      final before = _palaceTop(tester);
      await tester.tap(find.text('0/10'));
      await _settle(tester);
      expect(_palaceTop(tester), greaterThan(before + 10));
      expect(_palaceTop(tester), greaterThanOrEqualTo(_barsBottom(tester)));
    });

    for (final size in const [Size(360, 640), Size(360, 740)]) {
      testWidgets('the open guide leaves the palace and its name clear: $size',
          (tester) async {
        // The phone's status bar, and the 48 pixels real text adds to the open guide.
        tester.view.padding = const FakeViewPadding(top: 72);
        await _openCity(
          tester,
          _city({
            'tutorial': _guide('palace'),
            'actions': [_upgrade()],
          }),
          size: size,
        );
        final opening = _view(tester).clone();
        await tester.tap(find.text('0/10'));
        await _settle(tester);
        await _settle(tester);

        final name = tester.getRect(find
            .descendant(
                of: find.byType(CityScene),
                matching: find.text(ar.building('palace')))
            .first);
        expect(_palaceTop(tester), greaterThanOrEqualTo(_barsBottom(tester)));
        // Real text is 22 high, and the builder slots start 148 above the edge.
        expect(name.top + 22, lessThan(size.height - 148));

        // Folding the guide brings the opening view back.
        await tester.tap(find.text('0/10'));
        await _settle(tester);
        await _settle(tester);
        expect(_view(tester).entry(0, 0), closeTo(opening.entry(0, 0), .001));
        expect(_view(tester).entry(1, 3), closeTo(opening.entry(1, 3), 1));
      });
    }
  });

  group('guide arrow', () {
    final arrow = find.byKey(const Key('guide_building_arrow'));

    testWidgets('stands on the palace and opens it', (tester) async {
      await _openCity(tester, _city({'tutorial': _guide('palace')}));
      final view = _view(tester);
      final center = tester.getCenter(arrow);
      final palace = CityIsoLayout.slots.firstWhere((s) => s.type == 'palace');
      final base = MatrixUtils.transformPoint(view, palace.center);
      expect(center.dx, closeTo(base.dx, 1));
      expect(center.dy, inExclusiveRange(_palaceTop(tester), base.dy));

      await tester.tap(arrow);
      await _settle(tester);
      expect(find.byKey(const Key('iso_radial_menu')), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byKey(const Key('radial_action_details')),
        matching: find.byType(Kit2RoundButton),
      ));
      await _settle(tester);
      final sheet = tester.widget<SlotSheet>(find.byType(SlotSheet));
      expect(sheet.slot.type, 'palace');
    });

    testWidgets('running timers never cover the building buttons',
        (tester) async {
      Map<String, dynamic> run(int id, String type) => {
            'id': id,
            'type': type,
            'troop_type': 'infantry',
            'tier': 1,
            'count': 50,
            'started_at': testNow.toIso8601String(),
            'finishes_at':
                testNow.add(const Duration(hours: 1)).toIso8601String(),
          };
      await _openCity(
          tester,
          _city({
            'buildings': [
              building(1, 'palace', 5),
              building(2, 'infantry_camp', 3, next: {
                'level': 4,
                'cost': {'wheat': 100},
                'seconds': 7200,
                'power_gain': 10,
              }),
            ],
            'army': {
              'train_actions': [run(8, 'troop_train')],
              'heal_actions': [run(9, 'troop_heal')],
            },
          }));
      // Three buttons, the middle one hanging lowest, just over the timers.
      final barracks =
          CityIsoLayout.slots.firstWhere((s) => s.type == 'infantry_camp');
      final viewer =
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      final view = viewer.transformationController!.value.clone();
      final now = MatrixUtils.transformPoint(view, barracks.center);
      final timers = tester.getTopLeft(find.byIcon(Icons.military_tech)).dy;
      final low = Offset(180, timers - 62);
      viewer.transformationController!.value = view
        ..setEntry(0, 3, view.entry(0, 3) + low.dx - now.dx)
        ..setEntry(1, 3, view.entry(1, 3) + low.dy - now.dy);
      await tester.pump();
      await tester.tapAt(low);
      await _settle(tester);
      for (final key in ['details', 'train', 'upgrade']) {
        final button = find.byKey(Key('radial_action_$key'));
        expect(button, findsOneWidget);
        expect(tester.getRect(button).bottom, lessThanOrEqualTo(timers),
            reason: key);
      }
    });

    testWidgets('the back button closes the building menu, not the game',
        (tester) async {
      await _openCity(tester, _city({'tutorial': _guide('palace')}));
      // Nothing open: asks before leaving the game.
      expect(await tester.binding.handlePopRoute(), isTrue);
      await _settle(tester);
      expect(find.text(ar.exitGameMessage), findsOneWidget);
      await tester.tap(find.text(ar.cancel));
      await _settle(tester);
      expect(find.text(ar.exitGameMessage), findsNothing);

      // Building menu open: back closes the menu without asking to exit.
      await tester.tap(arrow);
      await _settle(tester);
      expect(find.byKey(const Key('iso_radial_menu')), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await _settle(tester);
      expect(find.byKey(const Key('iso_radial_menu')), findsNothing);
      expect(find.text(ar.exitGameMessage), findsNothing);
      expect(find.byType(CityPage), findsOneWidget);
    });

    testWidgets('no arrow over the buttons when the palace is out of sight',
        (tester) async {
      await _openCity(tester, _city({'tutorial': _guide('palace')}));
      expect(arrow, findsOneWidget);
      final viewer =
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      viewer.transformationController!.value =
          viewer.transformationController!.value.clone()..setEntry(1, 3, -600);
      await tester.pump();
      expect(arrow, findsNothing);
    });

    testWidgets('a far place is brought into sight', (tester) async {
      await _openCity(
          tester,
          _city({
            'tutorial': _guide('research'),
            'buildings': [
              building(1, 'palace', 5),
              building(2, 'house_of_wisdom', 3),
            ],
          }));
      expect(arrow, findsOneWidget);
      await tester.tap(arrow);
      await _settle(tester);
      expect(find.byKey(const Key('iso_radial_menu')), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byKey(const Key('radial_action_details')),
        matching: find.byType(Kit2RoundButton),
      ));
      await _settle(tester);
      expect(tester.widget<SlotSheet>(find.byType(SlotSheet)).slot.type,
          'house_of_wisdom');
    });
  });

  group('side buttons', () {
    for (final height in [560.0, 640.0, 860.0]) {
      testWidgets('never touch the builder slot: height $height',
          (tester) async {
        await _openCity(
          tester,
          _city({
            'tutorial': _guide('palace'),
            'actions': [_upgrade()],
          }),
          size: Size(360, height),
        );
        await tester.tap(find.text('0/10'));
        await _settle(tester);
        final menu = tester.getRect(find.byType(SideMenu));
        final slot = tester.getRect(find.byKey(const Key('builder_speedup_1')));
        expect(menu.overlaps(slot), isFalse);
        expect(menu.bottom, lessThanOrEqualTo(slot.top));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('gold is never spent by one tap', () {
    Future<MockCityCubit> open(WidgetTester tester) async {
      phone(tester);
      final cubit = mockCity(_city({
        'actions': [_upgrade()],
      }));
      registerFallbackValue(cubit.state.city!.actions.first);
      when(() => cubit.speedup(any(), withGold: any(named: 'withGold')))
          .thenAnswer((_) async {});
      await tester.pumpWidget(arabicApp(
        Scaffold(
          body: Builder(
            builder: (context) => SlotSheet(
              slot: CityLayout.slots.firstWhere((s) => s.type == 'palace'),
              hostContext: context,
            ),
          ),
        ),
        cubit: cubit,
      ));
      await tester.pump(const Duration(milliseconds: 400));
      return cubit;
    }

    testWidgets('the question shows the price and the balance after it',
        (tester) async {
      final cubit = await open(tester);
      await tester.tap(find.text(ar.finishGold(120)));
      await _settle(tester);
      expect(find.text('120'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const Key('gold_after')),
              matching: find.text('35,524')),
          findsOneWidget);

      await tester.tap(find.text(ar.cancel));
      await _settle(tester);
      verifyNever(() => cubit.speedup(any(), withGold: true));

      await tester.tap(find.text(ar.finishGold(120)));
      await _settle(tester);
      await tester.tap(find.text(ar.get('spend_gold_confirm')));
      await _settle(tester);
      verify(() => cubit.speedup(any(), withGold: true)).called(1);
    });

    testWidgets('a double tap asks once and pays once', (tester) async {
      phone(tester);
      var paid = 0;
      await tester.pumpWidget(arabicApp(Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            if (await confirmGoldSpend(context,
                what: 'x', price: 10, balance: 50)) {
              paid++;
            }
          },
          child: const Text('buy'),
        ),
      )));
      await _settle(tester);
      final button = tester.widget<TextButton>(find.byType(TextButton));
      button.onPressed!();
      button.onPressed!();
      await _settle(tester);
      expect(find.byType(GameDialog), findsOneWidget);

      final pay = tester.widget<GameButton>(
          find.widgetWithText(GameButton, ar.get('spend_gold_confirm')));
      pay.onTap!();
      pay.onTap!();
      await _settle(tester);
      expect(paid, 1);
      expect(find.text('buy'), findsOneWidget);
    });

    testWidgets('with too little gold the pay button is off', (tester) async {
      phone(tester);
      await tester.pumpWidget(arabicApp(Builder(
        builder: (context) => TextButton(
          onPressed: () => unawaited(
              confirmGoldSpend(context, what: 'x', price: 60, balance: 50)),
          child: const Text('buy'),
        ),
      )));
      await _settle(tester);
      await tester.tap(find.text('buy'));
      await _settle(tester);
      expect(
          tester
              .widget<GameButton>(
                  find.widgetWithText(GameButton, ar.get('spend_gold_confirm')))
              .onTap,
          isNull);
    });

    testWidgets('the finish button is not where the upgrade button was',
        (tester) async {
      phone(tester);
      Future<Rect> find1(City city, String label) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(arabicApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showSlotSheet(context,
                  CityLayout.slots.firstWhere((s) => s.type == 'palace')),
              child: const Text('open'),
            ),
          ),
          cubit: mockCity(city),
        ));
        await _settle(tester);
        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        return tester.getRect(find.widgetWithText(GameButton, label));
      }

      final upgrade = await find1(
          _city({
            'resources': [stock('wheat', 5000)],
            'buildings': [
              building(1, 'palace', 5, next: {
                'level': 6,
                'cost': {'wheat': 100},
                'seconds': 7200,
                'power_gain': 10,
              }),
            ],
          }),
          ar.upgrade);
      final finish = await find1(
          _city({
            'actions': [_upgrade()],
          }),
          ar.finishGold(120));
      expect(finish.overlaps(upgrade), isFalse);
    });
  });

  group('every other place that spends gold', () {
    final twoHours = {
      'started_at': testNow.toIso8601String(),
      'finishes_at': testNow.add(const Duration(hours: 2)).toIso8601String(),
    };
    final troop = {
      'id': 7,
      'type': 'train',
      'troop_type': 'infantry',
      'tier': 1,
      'count': 10,
      ...twoHours,
    };

    setUpAll(() {
      registerFallbackValue(TroopAction.fromJson(troop));
      registerFallbackValue(ResearchAction.fromJson(
          {'id': 8, 'tech_key': 'agriculture', 'to_level': 2, ...twoHours}));
      registerFallbackValue(ForgeAction.fromJson({
        'id': 9,
        'set_key': 'zahra_builders',
        'slot_type': 'head',
        'quality': 'green',
        ...twoHours,
      }));
    });

    final places = <String,
        ({
      Map<String, dynamic> city,
      Widget screen,
      String button,
      Future<void> Function(MockCityCubit) pay,
      int left,
    })>{
      'army training': (
        city: {
          'army': {
            'barracks_level': 3,
            'train_actions': [troop]
          },
        },
        screen: const Scaffold(body: ArmySheet(initialTab: ArmyTab.train)),
        button: ar.finishGold(120),
        pay: (c) => c.speedupTroop(any(), withGold: true),
        left: 35524,
      ),
      'army healing': (
        city: {
          'army': {
            'hospital_level': 3,
            'heal_actions': [
              {...troop, 'type': 'heal'}
            ]
          },
        },
        screen: const Scaffold(body: ArmySheet(initialTab: ArmyTab.heal)),
        button: ar.finishGold(120),
        pay: (c) => c.speedupTroop(any(), withGold: true),
        left: 35524,
      ),
      'research': (
        city: {
          'research': {
            'house_level': 3,
            'actions': [
              {'id': 8, 'tech_key': 'agriculture', 'to_level': 2, ...twoHours}
            ],
          },
        },
        screen: const ResearchTreeScreen(),
        button: ar.exactAmount(120),
        pay: (c) => c.speedupResearch(any(), withGold: true),
        left: 35524,
      ),
      'forge': (
        city: {
          'forge': {
            'level': 3,
            'actions': [
              {
                'id': 9,
                'set_key': 'zahra_builders',
                'slot_type': 'head',
                'quality': 'green',
                ...twoHours,
              }
            ],
          },
        },
        screen: const EmirForgeScreen(initialTab: EmirForgeTab.forge),
        button: ar.finishGold(120),
        pay: (c) => c.speedupForge(any(), withGold: true),
        left: 35524,
      ),
      'loadout slot': (
        city: {
          'emir': {
            'level': 5,
            'loadout_slots': 2,
            'loadout_max_slots': 4,
            'loadout_unlock_gold': 500,
          },
        },
        screen: const EmirForgeScreen(),
        button: ar.unlockLoadout(500),
        pay: (c) => c.unlockLoadout(),
        left: 35144,
      ),
    };

    for (final MapEntry(key: name, value: place) in places.entries) {
      testWidgets('$name: cancel is free, a double tap pays once',
          (tester) async {
        phone(tester, const Size(400, 1600));
        final cubit = mockCity(_city(place.city));
        when(() => place.pay(cubit)).thenAnswer((_) async {});
        await tester.pumpWidget(arabicApp(place.screen, cubit: cubit));
        await _settle(tester);
        final button = find.text(place.button);
        final dialog = find.byType(GameDialog);
        Finder inDialog(String text) =>
            find.descendant(of: dialog, matching: find.text(text));

        await tester.tap(button);
        await _settle(tester);
        expect(
            find.descendant(
                of: find.byKey(const Key('gold_after')),
                matching: find.text(ar.exactAmount(place.left))),
            findsOneWidget);
        await tester.tap(inDialog(ar.cancel));
        await _settle(tester);
        expect(dialog, findsNothing);
        verifyNever(() => place.pay(cubit));

        // Two quick taps on the button, then two on "pay".
        await tester.tap(button);
        await tester.tap(button, warnIfMissed: false);
        await _settle(tester);
        expect(dialog, findsOneWidget);
        final pay = inDialog(ar.get('spend_gold_confirm'));
        await tester.tap(pay);
        await tester.tap(pay, warnIfMissed: false);
        await _settle(tester);
        expect(dialog, findsNothing);
        verify(() => place.pay(cubit)).called(1);
        expect(tester.takeException(), isNull);
      });
    }

    for (final ready in [true, false]) {
      testWidgets('skills reset is free or not offered: ready $ready',
          (tester) async {
        phone(tester, const Size(400, 1600));
        final cubit = mockCity(_city({
          'emir': {
            'level': 5,
            'skills': {
              'spent_points': 3,
              'reset_at':
                  testNow.add(Duration(days: ready ? -1 : 3)).toIso8601String(),
            },
          },
        }));
        await tester.pumpWidget(arabicApp(
            const EmirForgeScreen(initialTab: EmirForgeTab.skills),
            cubit: cubit));
        await _settle(tester);
        expect(find.text(ar.skillPointsLeft(0)), findsOneWidget);
        expect(find.text(ar.resetFree), ready ? findsOneWidget : findsNothing);
        expect(find.textContaining('200'), findsNothing);
      });
    }
  });

  group('time and numbers', () {
    test('Arabic days and hours follow the count and read right to left', () {
      String t(int d, [int h = 0]) => ar
          .formatClock(Duration(days: d, hours: h))
          .replaceAll(RegExp('[\u2066-\u2069]'), '');
      expect(t(1), 'يوم');
      expect(t(1, 1), 'يوم وساعة');
      expect(t(2, 2), 'يومان وساعتان');
      expect(t(3, 10), '3 أيام 10 ساعات');
      expect(t(11, 11), '11 يوم 11 ساعة');
      expect(t(103, 23), '103 أيام 23 ساعة');
      expect(ar.formatClock(const Duration(days: 4)), startsWith('\u2067'));
      expect(ar.formatClock(const Duration(hours: 3)), '\u20663:00:00\u2069');
      expect(_en.formatClock(const Duration(days: 4, hours: 2)), '4d 2h');
    });

    test('long numbers use the language of the screen', () {
      expect(ar.compactAmount(710000), '710 ألف');
      expect(_en.compactAmount(710000), '710K');
      expect(ar.finishGold(1234), contains('1,234'));
      expect(ar.exactAmount(35644), '35,644');
    });

    testWidgets('a resource number stays off the ornament', (tester) async {
      for (final dir in TextDirection.values) {
        await tester.pumpWidget(MaterialApp(
          home: Directionality(
            textDirection: dir,
            child: const Center(
              child: SizedBox(
                width: 68,
                child: GameResourceBar(
                    icon: SizedBox(), text: '710 ألف', height: 26),
              ),
            ),
          ),
        ));
        final bar = tester.getRect(find.byType(GameResourceBar));
        final text = tester.getRect(find.byType(FittedBox).last);
        final far = dir == TextDirection.rtl
            ? text.left - bar.left
            : bar.right - text.right;
        expect(far, greaterThanOrEqualTo(26 * 43 / 208), reason: '$dir');
      }
    });
  });

  testWidgets('the army sheet keeps one height in every tab', (tester) async {
    phone(tester, const Size(360, 640));
    final cubit = mockCity(testCity({
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 20, 'wounded': 5},
      ],
    }));
    await tester.pumpWidget(arabicApp(
      const Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: ArmySheet()),
      ),
      cubit: cubit,
    ));
    await _settle(tester);
    final tabs = find.byType(Kit2Tabs<ArmyTab>);
    final rect = tester.getRect(tabs);
    for (final label in [
      ar.tabTrain,
      ar.siegeTab,
      ar.tabHeal,
      ar.armyOverview,
    ]) {
      await tester
          .tap(find.descendant(of: tabs, matching: find.textContaining(label)));
      await _settle(tester);
      expect(tester.getRect(tabs), rect, reason: label);
    }
  });

  group('login and register at 360 with large text', () {
    for (final register in [false, true]) {
      testWidgets(register ? 'register' : 'login', (tester) async {
        phone(tester, const Size(360, 640));
        // Test glyphs are about twice as wide as real ones: 0.7 here is 1.4 there.
        tester.platformDispatcher.textScaleFactorTestValue = 0.7;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(FajrApp(tokenStorage: MemoryTokenStorage()));
        await _settle(tester);
        if (register) {
          await tester.ensureVisible(find.text(ar.noAccount));
          await tester.tap(find.text(ar.noAccount));
          await _settle(tester);
        }
        expect(find.byType(GamePanel), findsNothing);
        final card = tester.getRect(find.byKey(const ValueKey('auth_card')));
        for (final field in find.byType(TextFormField).evaluate()) {
          final box = field.renderObject! as RenderBox;
          final left = box.localToGlobal(Offset.zero).dx;
          expect(left - card.left, greaterThanOrEqualTo(16));
          expect(card.right - left - box.size.width, greaterThanOrEqualTo(16));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}
