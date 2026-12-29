import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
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
    expect(find.text(ar.resource('wheat')), findsOneWidget);
    expect(find.text('\u2066×1,500\u2069'), findsOneWidget);
    expect(find.text('\u2066×3\u2069'), findsOneWidget);

    await tester.tap(find.text(ar.ok));
    await tester.pumpAndSettle();
    expect(find.text(ar.congrats), findsNothing);
  });

  testWidgets('a preview shows the contents without congratulating',
      (tester) async {
    await open(tester, showRewardPreview);
    expect(find.text(ar.chestContents), findsOneWidget);
    expect(find.text(ar.congrats), findsNothing);
    expect(find.text(ar.randomGems), findsOneWidget);
  });

  testWidgets('reward amounts stay well clear of the carved dialog frame',
      (tester) async {
    await open(tester, showRewardDialog);
    final panelRect = tester.getRect(find.byType(GamePanel));
    final amountRect = tester.getRect(find.text('\u2066×1,500\u2069'));

    // Carved border is ~24dp on each side; amounts must have clear breathing room inside it.
    expect(amountRect.left - panelRect.left, greaterThanOrEqualTo(36));
    expect(panelRect.right - amountRect.right, greaterThanOrEqualTo(36));
  });
}
