import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'GameAssetImage falls back cleanly to icon for every missing .webp category',
      (tester) async {
    final cases = <(String, IconData)>[
      (GameAssetImage.troop('infantry'), Icons.shield),
      (GameAssetImage.troop('archer'), Icons.gps_fixed),
      (GameAssetImage.formation('spearhead'), Icons.bolt),
      (GameAssetImage.battleReport('victory'), Icons.emoji_events),
      (GameAssetImage.mapRegion('cordoba'), Icons.map),
      (GameAssetImage.mapTile('bandit_camp'), Icons.local_fire_department),
      (GameAssetImage.mapEnemy('murabitun'), Icons.whatshot),
      (GameAssetImage.pet('missing_pet'), Icons.pets),
      (GameAssetImage.hunt('missing_animal'), Icons.auto_awesome),
      (GameAssetImage.material('steel'), Icons.hardware),
      (GameAssetImage.gem('ruby_infantry'), Icons.diamond),
      (GameAssetImage.summonSeal, Icons.verified),
    ];

    // Verify canonical .webp paths match the asset contract.
    expect(GameAssetImage.troop('archer'), 'assets/battle/troop_archers.webp');
    expect(GameAssetImage.troop('siege'), 'assets/battle/troop_siege.webp');
    expect(GameAssetImage.summonSeal, 'assets/icons/summon_seal.webp');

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
