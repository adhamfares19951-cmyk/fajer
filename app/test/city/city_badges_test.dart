import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_badges.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/guide_spotlight.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

void main() {
  CityBadges badges(City city, {bool rich = true}) =>
      CityBadges.of(city, testNow, (_) => rich);

  Map<String, dynamic> army({List actions = const []}) => {
        'barracks_level': 1,
        'hospital_level': 1,
        'types': [
          {
            'type': 'infantry',
            'base_cost': {'wheat': 50}
          },
        ],
        'tiers': [
          {
            'tier': 1,
            'barracks': 1,
            'cost_mult': 1,
            'seconds': 12,
            'power': 1,
            'upkeep': 0.2,
          },
        ],
        'actions': actions,
      };

  test('claims from the server land on their own buttons', () {
    final b = badges(testCity({
      'badges': {
        'sign_in': 1,
        'daily_chests': 2,
        'achievements': 1,
        'race': 1,
        'seasonal': 1,
        'alliance_helps': 3,
        'alliance_requests': 2,
      },
    }));
    expect((b.gifts, b.tasks, b.events, b.alliance), (1, 3, 2, 5));
    expect(b.side, 6);
    expect(b.titlesOnly, isFalse);
  });

  test('only achievements waiting: the tasks button leads to the titles', () {
    expect(
      badges(testCity({
        'badges': {'achievements': 1},
      })).titlesOnly,
      isTrue,
    );
  });

  test('an idle camp is ready, a poor or hungry city is not', () {
    expect(badges(testCity({'army': army()})).readyBuildings, {'infantry_camp'});
    expect(
      badges(testCity({'army': army()}), rich: false).readyBuildings,
      isEmpty,
    );
    expect(
      badges(testCity({'army': army(), 'hungry': true})).readyBuildings,
      isEmpty,
    );
  });

  test('wounded and a free hospital count', () {
    final b = badges(testCity({
      'army': army(),
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 5, 'wounded': 2},
      ],
    }));
    expect(b.army, 2);
    expect(b.readyBuildings, containsAll(['infantry_camp', 'hospital']));
  });

  test('chests in the emir store: one until the daily one is taken', () {
    Map<String, dynamic> emir(String? at) => {
          'emir': {'daily_chest_at': at, 'starter_chest_claimed': true},
        };
    expect(badges(testCity(emir(null))).chests, 1);
    expect(badges(testCity(emir(null))).emir, 1);
    expect(badges(testCity(emir('2026-12-23T20:00:00Z'))).emir, 0);
  });

  testWidgets('the guide arrow at a side button is not hidden by the next one',
      (tester) async {
    await tester.pumpWidget(arabicApp(Scaffold(
      body: Center(
        child: SideMenu(
          open: true,
          onToggle: () {},
          onEventsTap: (_) {},
          badges: const CityBadges(),
          spotlightHint: 'tasks',
        ),
      ),
    )));
    await tester.pump(const Duration(milliseconds: 300));
    final arrow = tester.getRect(find.byType(GuideArrow));
    for (final key in ['gifts', 'tasks', 'events']) {
      expect(arrow.overlaps(tester.getRect(find.text(ar.menu(key)))), isFalse);
    }
    // Beside the button, on the city side.
    expect(
        arrow.left,
        greaterThan(tester
            .getRect(find.byWidgetPredicate((w) =>
                w is GameAssetImage && w.assetPath == GameArt.menu('quests')))
            .right));
  });

  testWidgets('side buttons carry their numbers; folded, the arrow has the sum',
      (tester) async {
    var open = true;
    final opened = <EventsTab>[];
    await tester.pumpWidget(arabicApp(Scaffold(
      body: StatefulBuilder(
        builder: (_, setState) => SideMenu(
          open: open,
          onToggle: () => setState(() => open = !open),
          onEventsTap: opened.add,
          badges:
              const CityBadges(gifts: 1, tasks: 2, events: 4, titlesOnly: true),
        ),
      ),
    )));
    await tester.pumpAndSettle();
    for (final n in ['1', '2', '4']) {
      expect(find.text(n), findsOneWidget);
    }
    await tester.tap(find.text(ar.menu('tasks')));
    expect(opened, [EventsTab.titles]);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(find.text('7'), findsOneWidget);
  });
}
