import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/widgets/emir_portrait.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Keys as they are in server/config/game/*.php.
  final paths = [
    for (final k in ['infantry', 'cavalry', 'archer', 'siege'])
      GameArt.troop(k),
    for (final k in ['balanced', 'shield_wall', 'spearhead', 'skirmish'])
      GameArt.formation(k),
    for (final k in ['victory', 'defeat', 'draw'])
      GameArt.battleReport(k),
    for (final k in ['cordoba', 'mountains', 'coasts', 'plains'])
      GameArt.mapRegion(k),
    for (final k in ['wheat', 'wood', 'stone', 'dinar', 'iron', 'city_castle'])
      GameArt.mapTile(k),
    for (final k in ['wheat', 'wood', 'stone', 'dinar', 'iron'])
      GameArt.mapResource(k),
    for (final k in [
      'bandits',
      'mountain_raiders',
      'border_riders',
      'forest_bandits',
      'coastal_pirates',
      'rebel_fortresses',
      'ruins_exploration',
      'caravan_events',
    ])
      GameArt.mapFoe(k),
    GameArt.bigRaiderCamp,
    for (final palace in [1, 8, 16]) GameArt.mapCastle(palace),
    for (final k in [
      'infantry',
      'cavalry',
      'archer',
      'siege',
      'gather',
      'rally',
      'scout',
    ]) ...[
      GameArt.march(k, back: false),
      GameArt.march(k, back: true),
    ],
    GameArt.iron,
    'assets/buildings/iron_mine.webp',
    for (final k in [
      'bandits',
      'mountain_raiders',
      'border_riders',
      'forest_bandits',
      'coastal_pirates',
      'rebel_fortresses',
      'ruins_exploration',
      'caravan_events',
    ])
      GameArt.mapEnemy(k),
    for (final k in [
      'map_scroll',
      'hilt',
      'fang',
      'lantern',
      'manuscript',
      'bone',
    ])
      GameArt.material(k),
    for (final k in [
      'ruby_infantry',
      'amber_cavalry',
      'emerald_archer',
      'onyx_defense',
      'topaz_builder',
      'sapphire_scholar',
      'garnet_trainer',
    ])
      GameArt.gem(k),
    GameArt.summonSeal,
    GameArt.emir,
  ];

  test('every picture the screens ask for is in the app', () async {
    for (final path in paths) {
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(0), reason: path);
    }
  });

  test('each themed enemy has its own picture', () {
    final enemies = paths.where((p) => p.contains('/enemy_')).toSet();
    expect(enemies, hasLength(7));
    expect(GameArt.mapEnemy('bandits'),
        GameArt.mapTile('bandit_camp'));
  });

  testWidgets('the round avatar zooms on the face and stays in its box',
      (tester) async {
    await tester.pumpWidget(const Center(
      child: SizedBox(width: 60, height: 60, child: EmirPortrait.face()),
    ));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(EmirPortrait)), const Size(60, 60));
    expect(tester.getSize(find.byType(GameAssetImage)).width, greaterThan(130));
  });
}
