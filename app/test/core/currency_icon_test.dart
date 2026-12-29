import 'dart:io';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/core/widgets/currency_icon.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String pathIn(WidgetTester tester, Finder icon) => tester
      .widget<GameAssetImage>(
          find.descendant(of: icon, matching: find.byType(GameAssetImage)))
      .assetPath;

  test('the coins and the siege gem are in the app', () {
    for (final path in [
      GameArt.goldCoin,
      GameArt.dinar,
      GameArt.gem('obsidian_siege'),
    ]) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  testWidgets('gold and dinar are two different coins', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Row(children: [
        CurrencyIcon.gold(key: Key('gold')),
        ResourceIcon('dinar', key: Key('dinar')),
        ResourceIcon('wheat'),
      ]),
    ));
    await tester.pumpAndSettle();

    expect(pathIn(tester, find.byKey(const Key('gold'))),
        'assets/icons/gold_coin.webp');
    expect(pathIn(tester, find.byKey(const Key('dinar'))),
        'assets/icons/dinar.webp');
    expect(find.byIcon(Icons.grass), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a button shows its coin, and a spinner while busy',
      (tester) async {
    Widget host({required bool busy}) => MaterialApp(
          home: Center(
            child: GameButton(
              label: 'إنهاء الآن',
              leading: const CurrencyIcon.gold(),
              busy: busy,
              onTap: () {},
            ),
          ),
        );
    await tester.pumpWidget(host(busy: false));
    expect(find.byType(CurrencyIcon), findsOneWidget);
    await tester.pumpWidget(host(busy: true));
    expect(find.byType(CurrencyIcon), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
