import 'dart:async';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/city_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  late StreamController<Reward> rewards;
  late StreamController<CityDestination> destinations;

  Future<void> pump(WidgetTester tester, {Locale? locale}) async {
    phone(tester);
    rewards = StreamController.broadcast();
    destinations = StreamController.broadcast();
    addTearDown(rewards.close);
    addTearDown(destinations.close);
    final cubit = mockCity(testCity({
      'buildings': [
        building(1, 'palace', 5),
        building(2, 'infantry_camp', 3),
      ],
      'army': {
        'barracks_level': 3,
        'types': [
          {
            'type': 'infantry',
            'base_cost': {'wheat': 0}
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
      },
      'badges': {'sign_in': 1, 'alliance_helps': 8},
    }));
    when(() => cubit.rewards).thenAnswer((_) => rewards.stream);
    when(() => cubit.destinations).thenAnswer((_) => destinations.stream);
    await tester
        .pumpWidget(arabicApp(const CityPage(), cubit: cubit, locale: locale));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  for (final code in ['ar', 'en']) {
    testWidgets('badges and the ready mark are drawn ($code)', (tester) async {
      await pump(tester, locale: Locale(code));
      expect(find.text('8'), findsOneWidget);
      expect(
          find.byWidgetPredicate((w) =>
              w is GameAssetImage && w.assetPath == GameArt.menu('settings')),
          findsOneWidget);
      // Pan slightly toward the barracks on the west terrace.
      await tester.drag(find.byType(InteractiveViewer), const Offset(220, 0));
      await tester.pump();
      expect(find.text(code == 'ar' ? 'جاهز' : 'Ready'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a claim shows the congratulations window', (tester) async {
    await pump(tester);
    rewards.add(const Reward([RewardLine(RewardKind.gold, 30)]));
    await settle(tester);
    expect(find.text(ar.congrats), findsOneWidget);
  });

  testWidgets('Go closes what is open and opens the place', (tester) async {
    await pump(tester);
    destinations.add(CityDestination.train);
    await settle(tester);
    expect(find.byType(ArmySheet), findsOneWidget);

    destinations.add(const CityDestination.building('palace'));
    await settle(tester);
    expect(find.byType(ArmySheet), findsNothing);
    expect(find.text(ar.building('palace')), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
