import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/reward_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

void main() {
  final granted = Reward.fromJson(const {
    'resources': {'wheat': 1500, 'dinar': 0},
    'gold': 30,
    'materials': [
      {'material_key': 'fang', 'quality': 'blue', 'quantity': 1},
      {'material_key': 'fang', 'quality': 'blue', 'quantity': 2},
    ],
    'gems': 2,
    'summon_seals': 1,
  });

  test('reads granted lists and preview counts, same things added up', () {
    expect(granted.lines, const [
      RewardLine(RewardKind.resource, 1500, key: 'wheat'),
      RewardLine(RewardKind.gold, 30),
      RewardLine(RewardKind.material, 3, key: 'fang', tier: 'blue'),
      RewardLine(RewardKind.anyGem, 2),
      RewardLine(RewardKind.summonSeals, 1),
    ]);
    expect(Reward.fromJson(null).isEmpty, isTrue);
    expect(
      (granted + const Reward([RewardLine(RewardKind.gold, 20)])).lines[1],
      const RewardLine(RewardKind.gold, 50),
    );
  });

  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext, Reward) show,
  ) async {
    phone(tester);
    await tester.pumpWidget(arabicApp(Builder(
      builder: (context) => TextButton(
        onPressed: () => show(context, granted),
        child: const Text('open'),
      ),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the congratulations window lists everything received',
      (tester) async {
    await open(tester, showRewardDialog);
    expect(find.text(ar.congrats), findsOneWidget);
    final tiles = tester.widgetList<ItemTile>(find.byType(ItemTile)).toList();
    expect(tiles, hasLength(5));
    expect(tiles.any((t) => t.name == ar.resource('wheat') && t.top == '1,500'),
        isTrue);
    expect(tiles.any((t) => t.name == ar.gold && t.bottom == '30'), isTrue);
    expect(tiles.any((t) => t.bottom == '3'), isTrue);

    // Tapping a tile reveals its full localized name under the grid.
    await tester.tap(find.byWidgetPredicate(
        (w) => w is ItemTile && w.name == ar.resource('wheat')));
    await tester.pumpAndSettle();
    expect(find.text(ar.resource('wheat')), findsOneWidget);

    await tester.tap(find.text(ar.ok));
    await tester.pumpAndSettle();
    expect(find.text(ar.congrats), findsNothing);
  });

  testWidgets('a preview shows the contents without congratulating',
      (tester) async {
    await open(tester, showRewardPreview);
    expect(find.text(ar.chestContents), findsOneWidget);
    expect(find.text(ar.congrats), findsNothing);
    final gemsTile = find.byWidgetPredicate(
        (w) => w is ItemTile && w.name == ar.randomGems);
    expect(gemsTile, findsOneWidget);
    await tester.tap(gemsTile);
    await tester.pumpAndSettle();
    expect(find.text(ar.randomGems), findsOneWidget);
  });

  testWidgets('reward amounts stay well clear of tile and screen edges',
      (tester) async {
    await open(tester, showRewardDialog);
    final tileFinder = find.byWidgetPredicate(
        (w) => w is ItemTile && w.name == ar.resource('wheat'));
    final tileRect = tester.getRect(tileFinder);
    final amountRect = tester.getRect(find.text('1,500'));

    // Amount sits cleanly inside its tile's ornate border, and tiles have screen breathing room.
    expect(tileRect.left, greaterThanOrEqualTo(24));
    expect(400 - tileRect.right, greaterThanOrEqualTo(24));
    expect(amountRect.left, greaterThanOrEqualTo(tileRect.left));
    expect(amountRect.right, lessThanOrEqualTo(tileRect.right));
    expect(amountRect.top, greaterThanOrEqualTo(tileRect.top));
    expect(amountRect.bottom, lessThanOrEqualTo(tileRect.bottom));
  });
}
