import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final rarity in ['common', 'rare', 'legendary']) {
    testWidgets('$rarity hero card uses its own frame art', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RarityFrame.card(
              rarity: rarity,
              width: 160,
              height: 228,
              foreground: const Text('طارق'),
              child: const ColoredBox(color: Colors.black),
            ),
          ),
        ),
      );

      final frame = tester.widget<Image>(find.byType(Image)).image as AssetImage;
      expect(frame.assetName, 'assets/ui/kit/card_frame_$rarity.webp');
      expect(find.text('طارق'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
