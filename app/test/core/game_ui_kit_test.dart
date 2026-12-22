import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'All shared UI kit widgets render cleanly and fall back without errors',
      (tester) async {
    var tapped = false;
    var tab = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: GameScreenScaffold(
          bgKey: 'nonexistent_bg_fallback',
          body: SingleChildScrollView(
            child: Column(
              children: [
                GamePanel(
                  child: Column(
                    children: [
                      GameTabs<int>(
                        current: tab,
                        items: const [
                          (0, 'الأول', Icons.shield),
                          (1, 'الثاني', Icons.star),
                        ],
                        onChanged: (v) => tab = v,
                      ),
                      const SizedBox(height: 8),
                      const GameProgressBar(value: 0.65, label: '65%'),
                      const SizedBox(height: 8),
                      GameButton(
                        label: 'تنفيذ',
                        variant: GameButtonVariant.gold,
                        onTap: () => tapped = true,
                      ),
                      const SizedBox(height: 8),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          RarityFrame.circle(
                            rarity: 'legendary',
                            child: Icon(Icons.person),
                          ),
                          RarityFrame.card(
                            rarity: 'rare',
                            child: Icon(Icons.person),
                          ),
                          GearIcon(
                            slotType: 'weapon',
                            qualityColor: Colors.amber,
                            fallbackIcon: Icons.shield,
                            setKey: 'murabitun',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('65%'), findsOneWidget);
    await tester.tap(find.text('تنفيذ'));
    expect(tapped, isTrue);
  });
}
