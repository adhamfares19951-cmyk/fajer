import 'package:fajr_andalus/features/city/data/gear_compare.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

void main() {
  Map<String, dynamic> item(int id, String slot, String quality,
          {String? on, Map<String, num> stats = const {}}) =>
      {
        'id': id,
        'set_key': 'murabitun',
        'slot_type': slot,
        'quality': quality,
        'equipped_slot': on,
        'stats': stats,
      };
  Map<String, dynamic> quality(String key, int rank, int level) => {
        'key': key,
        'rank': rank,
        'emir_level': level,
        'craft_seconds': 1,
        'stone': 1,
        'dinar': 1,
      };

  final city = testCity({
    'emir': {
      'level': 20,
      'items': [
        item(1, 'head', 'grey',
            on: 'head', stats: {'infantry_attack': 0.02, 'archer_hp': 0.01}),
        item(2, 'head', 'green', stats: {'infantry_attack': 0.05}),
        item(3, 'boots', 'blue'),
        item(4, 'accessory', 'grey', on: 'accessory_1'),
        item(5, 'accessory', 'grey'),
      ],
    },
    'forge': {
      'qualities': [
        quality('grey', 1, 1),
        quality('green', 2, 15),
        quality('blue', 3, 30),
      ],
    },
  });
  final items = {for (final i in city.emir.items) i.id: i};
  final advisor = GearAdvisor(city);

  test('stat by stat against the worn piece', () {
    final change = statChange(items[2]!, items[1]);
    expect(change['infantry_attack'], closeTo(0.03, 1e-9));
    expect(change['archer_hp'], closeTo(-0.01, 1e-9));
    expect(statChange(items[1]!, items[1]), isEmpty);
  });

  test('better means a higher quality the Emir can already wear', () {
    expect(advisor.hasBetterFor('head'), isTrue);
    expect(advisor.isUpgrade(items[2]!), isTrue);
    // Blue needs level 30.
    expect(advisor.hasBetterFor('boots'), isFalse);
    // Same quality is not better, but it fills an empty place.
    expect(advisor.hasBetterFor('accessory_1'), isFalse);
    expect(advisor.hasBetterFor('accessory_2'), isTrue);
    expect(advisor.isUpgrade(items[1]!), isFalse);
  });

  testWidgets('the Emir tab says "you have better" on the right places',
      (tester) async {
    phone(tester, const Size(400, 1600));
    await tester.pumpWidget(arabicApp(
      const EmirForgeScreen(initialTab: EmirForgeTab.emir),
      cubit: mockCity(city),
    ));
    await tester.pump(const Duration(seconds: 1));
    // The head and the two empty accessory places.
    expect(find.text('▲ ${ar.betterGear}'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bag compares a spare piece with the worn one',
      (tester) async {
    phone(tester, const Size(400, 2600));
    await tester.pumpWidget(arabicApp(
      const EmirForgeScreen(initialTab: EmirForgeTab.inventory),
      cubit: mockCity(city),
    ));
    await tester.pump(const Duration(seconds: 1));
    // Materials, gems, then gear.
    await tester.tap(find.textContaining(ar.gearTab));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('▲ ${ar.upgradeMark}'), findsWidgets);
    expect(find.textContaining('+3.0%'), findsOneWidget);
    expect(find.textContaining('−1.0%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
