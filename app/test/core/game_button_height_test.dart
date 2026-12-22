import 'dart:io';
import 'dart:ui' as ui;

import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Gold, green and red buttons are painted equally tall',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            child: SizedBox(
              width: 220,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final v in GameButtonVariant.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: GameButton(label: '', variant: v, onTap: () {}),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();

    final boundary = tester.renderObject<RenderRepaintBoundary>(find
        .descendant(
            of: find.byType(Center), matching: find.byType(RepaintBoundary))
        .first);
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final out = Platform.environment['KIT_PREVIEW'];
      if (out != null) {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      }
      return image.toByteData();
    });

    // Painted rows of each 60dp band (120 px), sampled at the middle column.
    int paintedRows(int band) => [
          for (var y = band * 120; y < (band + 1) * 120; y++)
            if (bytes!.getUint8((y * 440 + 220) * 4 + 3) > 128) y,
        ].length;

    final heights = [for (var i = 0; i < 3; i++) paintedRows(i)];
    for (final h in heights) {
      expect(h, closeTo(92, 2)); // 46dp at 2x
    }
  });
}
