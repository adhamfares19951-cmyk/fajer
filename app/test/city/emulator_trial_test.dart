import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/guide_spotlight.dart';
import 'package:fajr_andalus/features/city/view/research_sheet.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

// What the ui-3 trial on the emulator found.

const _en = AppStrings(Locale('en'));

Map<String, dynamic> _army({
  List<Map<String, dynamic>> heal = const [],
  List<Map<String, dynamic>> train = const [],
}) =>
    {
      'barracks_level': 5,
      'hospital_level': 5,
      'batch_cap': 1000,
      'upkeep_per_hour': 324.02,
      'heal_actions': heal,
      'train_actions': train,
      'heal_cost_factor': 1.0,
      'types': [
        for (final type in ['infantry', 'archer', 'cavalry'])
          {
            'type': type,
            'base_cost': {'wheat': 5, 'wood': 4},
          },
      ],
      'tiers': [
        for (final tier in [1, 2, 3])
          {
            'tier': tier,
            'barracks': 1,
            'cost_mult': 1,
            'seconds': 12,
            'power': 1,
            'upkeep': 0.2,
          },
      ],
    };

City _city([Map<String, dynamic> extra = const {}]) => testCity({
      'gold': 5000,
      'rules': {
        'builder_queues': 1,
        'free_finish_seconds': 0,
        'speedup_gold_per_minute': 1,
      },
      'resources': [stock('wheat', 9000), stock('wood', 9000)],
      'buildings': [
        building(1, 'palace', 5),
        building(2, 'barracks', 5),
        building(3, 'hospital', 5),
      ],
      'troops': [
        for (final type in ['infantry', 'archer', 'cavalry'])
          for (final tier in [1, 2, 3])
            {'type': type, 'tier': tier, 'count': 200, 'wounded': 100},
      ],
      'army': _army(),
      ...extra,
    });

MockCityCubit _mock(City city, {ApiException? error}) {
  final cubit = MockCityCubit();
  whenListen(cubit, const Stream<CityState>.empty(),
      initialState: CityState(city: city, now: testNow, actionError: error));
  return cubit;
}

Future<void> _pumpArmy(WidgetTester tester, CityCubit cubit, ArmyTab tab) async {
  phone(tester, const Size(360, 640));
  await tester.pumpWidget(arabicApp(
    Scaffold(body: ArmySheet(initialTab: tab)),
    cubit: cubit,
  ));
  await tester.pump(const Duration(seconds: 1));
}

Map<String, dynamic> _troopAction(String type, String troop) => {
      'id': 9,
      'type': type,
      'troop_type': troop,
      'tier': 1,
      'count': 50,
      'started_at': testNow.toIso8601String(),
      'finishes_at': testNow.add(const Duration(hours: 1)).toIso8601String(),
    };

Future<void> _loadCairo() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

void main() {
  testWidgets('the hospital shows both prices: the chosen soldiers and all',
      (tester) async {
    await _pumpArmy(tester, _mock(_city()), ArmyTab.heal);
    final army = _city().army;
    final all = find.byKey(const Key('heal_all_cost'), skipOffstage: false);
    final wheat = 9 * army.healingCost('infantry', 1, 100)['wheat']!;
    expect(wheat, greaterThan(100));
    expect(
      find.descendant(
          of: all,
          matching: find.text(ar.compactAmount(wheat), skipOffstage: false),
          skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('${ar.healAll} (${ar.compactAmount(900)})',
        skipOffstage: false), findsOneWidget);
    expect(find.text(ar.cost, skipOffstage: false), findsOneWidget);
  });

  testWidgets('a lost connection is told where the player is looking',
      (tester) async {
    await _pumpArmy(
      tester,
      _mock(_city(), error: const ApiException(message: 'network')),
      ArmyTab.heal,
    );
    final message = find.text(ar.error(null, network: true));
    expect(message.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(message).dy,
        lessThan(tester.getTopLeft(find.text(ar.healAll)).dy));
  });

  testWidgets('a building page also pins its error', (tester) async {
    phone(tester, const Size(360, 640));
    final city = _city({
      'buildings': [
        building(1, 'palace', 5, next: {
          'level': 6,
          'cost': {'wheat': 100, 'wood': 100},
          'seconds': 7200,
          'power_gain': 10,
        }),
      ],
    });
    await tester.pumpWidget(arabicApp(
      Scaffold(
        body: Builder(
          builder: (context) => SlotSheet(
            hostContext: context,
            slot: CityLayout.slots.firstWhere((s) => s.type == 'palace'),
          ),
        ),
      ),
      cubit: _mock(city, error: const ApiException(message: 'network')),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(
        find.text(ar.error(null, network: true)).hitTestable(), findsOneWidget);
  });

  testWidgets('a new building says "under construction" once', (tester) async {
    phone(tester, const Size(360, 640));
    final city = _city({
      'buildings': [building(1, 'palace', 5), building(4, 'hero_hall', 0)],
      'actions': [
        {
          'id': 1,
          'building_id': 4,
          'building_type': 'hero_hall',
          'to_level': 1,
          'started_at': testNow.toIso8601String(),
          'finishes_at':
              testNow.add(const Duration(hours: 1)).toIso8601String(),
        }
      ],
    });
    await tester.pumpWidget(arabicApp(
      Scaffold(
        body: Builder(
          builder: (context) => SlotSheet(
            hostContext: context,
            slot: CityLayout.slots.firstWhere((s) => s.type == 'hero_hall'),
          ),
        ),
      ),
      cubit: _mock(city),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(ar.underConstruction, skipOffstage: false), findsOneWidget);
  });

  for (final (type, troop, key) in [
    ('troop_heal', 'infantry', 'spend_gold_heal'),
    ('troop_heal', 'siege', 'spend_gold_repair'),
    ('troop_train', 'infantry', 'spend_gold_train'),
  ]) {
    testWidgets('paying gold for $type of $troop asks in plain words',
        (tester) async {
      final heal = type == 'troop_heal';
      await _pumpArmy(
        tester,
        _mock(_city({
          'army': _army(
            heal: [if (heal) _troopAction(type, troop)],
            train: [if (!heal) _troopAction(type, troop)],
          ),
        })),
        heal ? ArmyTab.heal : ArmyTab.train,
      );
      final pay = find.text(ar.finishGold(60));
      await tester.ensureVisible(pay);
      await tester.pump();
      await tester.tap(pay);
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining(ar.get(key)), findsOneWidget);
    });
  }

  testWidgets('the guide arrow keeps off the training time', (tester) async {
    await _pumpArmy(
      tester,
      _mock(_city({
        'tutorial': {
          'active': true,
          'current_step': {
            'key': 'x',
            'target_hint': 'army',
            'reward': {'wheat': 1},
            'ready': false,
          },
        },
      })),
      ArmyTab.train,
    );
    final arrow = tester.getRect(find.byType(GuideArrow));
    final list = tester.getRect(find.byType(SingleChildScrollView).last);
    expect(arrow.top, greaterThanOrEqualTo(list.bottom - 1));
  });

  testWidgets('loadout buttons are easy to hit', (tester) async {
    phone(tester, const Size(360, 1400));
    final cubit = _mock(_city({
      'emir': {
        'level': 20,
        'loadout_slots': 2,
        'loadout_max_slots': 4,
        'loadout_unlock_gold': 500,
        'loadouts': [
          {'slot_index': 1, 'name': 'الهجوم', 'slots': <String, dynamic>{}},
        ],
      },
    }));
    when(() => cubit.fetchEvents())
        .thenAnswer((_) async => {'titles': <Object>[]});
    await tester.pumpWidget(arabicApp(
      const EmirForgeScreen(initialTab: EmirForgeTab.emir),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    for (final label in [ar.applyLoadout, ar.saveLoadout]) {
      final button = find
          .ancestor(
              of: find.text(label).first, matching: find.byType(GestureDetector))
          .first;
      // The harness halves the text, a phone adds some 9 more.
      expect(tester.getSize(button).height, greaterThanOrEqualTo(28));
      expect(tester.getSize(button).width, greaterThanOrEqualTo(40));
    }
  });

  testWidgets('a research effect points from now to next', (tester) async {
    phone(tester, const Size(400, 900));
    final cubit = _mock(_city({
      'research': {
        'house_level': 12,
        'techs': [
          {
            'key': 'agriculture',
            'branch': 'economy',
            'level': 0,
            'max_level': 10,
            'house_level': 1,
            'effects': {'wheat_production': 0.05},
            'next': {
              'level': 1,
              'requires_house': 1,
              'cost': {'wheat': 100},
              'seconds': 60,
              'power_gain': 1,
              'missing_prereqs': <String, dynamic>{},
            },
          },
        ],
      },
    }));
    await tester
        .pumpWidget(arabicApp(const ResearchTreeScreen(), cubit: cubit));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(ar.tech('agriculture')).first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.textContaining(
          '${AppStrings.ltr('+0%')} ${ar.arrow} ${AppStrings.ltr('+5%')}'),
      findsOneWidget,
    );
  });

  group('events', () {
    setUpAll(_loadCairo);

    for (final locale in const [Locale('ar'), Locale('en')]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('no tab word is cut in two: $locale at $scale',
            (tester) async {
          phone(tester, const Size(360, 640));
          final s = AppStrings(locale);
          final labels = [
            s.tabDaily,
            s.tabStarter,
            s.tabSignIn,
            s.tabTitles,
            s.tabCalendar,
          ];
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(fontFamily: AppTheme.fontFamily),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Directionality(
                textDirection: locale.languageCode == 'ar'
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                child: Scaffold(
                  body: DefaultTabController(
                    length: 5,
                    child: GameTabBar(
                      items: [for (final l in labels) (l, Icons.flag)],
                    ),
                  ),
                ),
              ),
            ),
          ));
          await tester.pump();
          for (final label in labels) {
            final text = tester.renderObject<RenderBox>(find.text(label));
            final painter = TextPainter(
              text: tester
                  .widget<RichText>(find.descendant(
                      of: find.text(label), matching: find.byType(RichText)))
                  .text,
              textDirection: TextDirection.rtl,
              textScaler: TextScaler.linear(scale),
            )..layout();
            // Never narrower than its longest word.
            expect(text.size.width + .5,
                greaterThanOrEqualTo(painter.minIntrinsicWidth),
                reason: label);
            painter.dispose();
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('quest progress reads 0 of 1, not 1 of 0', (tester) async {
      phone(tester, const Size(400, 1200));
      final cubit = _mock(_city());
      when(() => cubit.fetchEvents()).thenAnswer((_) async => {
            'day': '2026-12-23',
            'kingdom_timezone': 'Asia/Riyadh',
            'daily': {
              'points': 0,
              'chests': <Object>[],
              'quests': [
                {
                  'key': 'login',
                  'current': 0,
                  'target': 1,
                  'points': 20,
                  'done': false,
                },
              ],
            },
            'sign_in': {
              'streak_day': 0,
              'claimed_today': false,
              'days': <Object>[],
            },
            'achievements': <Object>[],
            'titles': <Object>[],
            'weekly_race': {
              'day_name': 'اليوم',
              'points': 0,
              'milestones': <Object>[],
            },
            'seasonal': <Object>[],
          });
      await tester.pumpWidget(arabicApp(const EventsScreen(), cubit: cubit));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.ltr('0 / 1')), findsOneWidget);
    });
  });

  test('counted nouns follow their number', () {
    expect(ar.pullSeals(1), 'استدعاء · ختم واحد');
    expect(ar.pullSeals(5), 'استدعاء · 5 أختام');
    expect(ar.piecesCount(1), 'قطعة واحدة');
    expect(ar.piecesCount(2), 'قطعتين');
    expect(ar.piecesCount(4), '4 قطع');
    expect(ar.piecesCount(12), '12 قطعة');
    expect(_en.pullSeals(5), 'Recruit · 5 seals');
    expect(_en.piecesCount(1), '1 pc');
  });

  test('the hero hall has one Arabic name', () {
    for (final key in ['tut_build_hero_hall', 'sq_d1_heroes_2']) {
      expect(ar.get(key), contains(ar.building('hero_hall')));
    }
  });
}
