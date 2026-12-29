import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/view/city_hud.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _menuArt(String key) => find.byWidgetPredicate(
      (w) => w is GameAssetImage && w.assetPath == GameArt.menu(key),
    );

void main() {
  testWidgets('Side buttons fold behind the arrow and open again',
      (tester) async {
    var open = true;
    final opened = <EventsTab>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (_, setState) => SideMenu(
            open: open,
            onToggle: () => setState(() => open = !open),
            onEventsTap: opened.add,
          ),
        ),
      ),
    ));

    await tester.tap(_menuArt('gifts'));
    expect(opened, [EventsTab.signIn]);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(_menuArt('gifts'), findsNothing);
    expect(tester.getSize(find.byType(SideMenu)).height, lessThan(40));

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(_menuArt('events'), findsOneWidget);
  });
}
