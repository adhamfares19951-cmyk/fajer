import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'HeroPortrait falls back to troop-type icon + hero name when asset is missing',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: HeroPortrait(
              heroKey: 'abd_al_mumin_ibn_ali',
              heroName: 'عبد المؤمن بن علي',
              rarity: 'legendary',
              specialty: 'siege_attack',
              size: 86,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.precision_manufacturing), findsOneWidget);
    expect(find.text('عبد المؤمن بن علي'), findsOneWidget);
  });
}
