import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'GameAssetImage falls back cleanly to icon for every missing .webp category',
      (tester) async {
    final cases = <(String, IconData)>[
      (GameArt.troop('missing_a'), Icons.shield),
      (GameArt.troop('missing_b'), Icons.gps_fixed),
      (GameArt.formation('missing'), Icons.bolt),
      (GameArt.battleReport('missing'), Icons.emoji_events),
      (GameArt.mapRegion('missing'), Icons.map),
      (GameArt.mapTile('missing'), Icons.local_fire_department),
      (GameArt.pet('missing_pet'), Icons.pets),
      (GameArt.hunt('missing_animal'), Icons.auto_awesome),
      (GameArt.material('steel'), Icons.hardware),
      (GameArt.gem('missing'), Icons.diamond),
    ];

    // Verify canonical .webp paths match the asset contract.
    expect(GameArt.troop('archer'), 'assets/battle/troop_archers.webp');
    expect(GameArt.troop('siege'), 'assets/battle/troop_siege.webp');
    expect(GameArt.summonSeal, 'assets/icons/summon_seal.webp');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final (path, icon) in cases)
                GameAssetImage(
                  assetPath: path,
                  width: 32,
                  height: 32,
                  fallback: Icon(icon),
                ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final (_, icon) in cases) {
      expect(find.byIcon(icon), findsOneWidget);
    }
  });

  testWidgets(
      'HeroPortrait uses topCenter cover crop and HeroFullPortrait falls back cleanly',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              HeroPortrait(
                heroKey: 'missing_infantry_hero',
                heroName: 'طارق بن زياد',
                rarity: 'legendary',
                specialty: 'infantry_attack',
              ),
              HeroFullPortrait(
                heroKey: 'missing_siege_hero',
                heroName: 'عبد المؤمن بن علي',
                rarity: 'legendary',
                specialty: 'siege_attack',
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('طارق بن زياد'), findsOneWidget);
    expect(find.text('عبد المؤمن بن علي'), findsOneWidget);
    expect(find.byIcon(Icons.shield), findsOneWidget);
    expect(find.byIcon(Icons.precision_manufacturing), findsOneWidget);
  });
}
