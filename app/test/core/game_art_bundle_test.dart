import 'package:fajr_andalus/core/widgets/emir_portrait.dart';
import 'package:fajr_andalus/core/widgets/game_asset_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Keys as they are in server/config/game/*.php. `obsidian_siege` has no
  // picture yet, so it is left out on purpose.
  final paths = [
    for (final k in ['infantry', 'cavalry', 'archer', 'siege'])
      GameAssetImage.troop(k),
    for (final k in ['balanced', 'shield_wall', 'spearhead', 'skirmish'])
      GameAssetImage.formation(k),
    for (final k in ['victory', 'defeat', 'draw'])
      GameAssetImage.battleReport(k),
    for (final k in ['cordoba', 'mountains', 'coasts', 'plains'])
      GameAssetImage.mapRegion(k),
    for (final k in ['wheat', 'wood', 'stone', 'dinar', 'city_castle'])
      GameAssetImage.mapTile(k),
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
      GameAssetImage.mapEnemy(k),
    for (final k in [
      'map_scroll',
      'hilt',
      'fang',
      'lantern',
      'manuscript',
      'bone',
    ])
      GameAssetImage.material(k),
    for (final k in [
      'ruby_infantry',
      'amber_cavalry',
      'emerald_archer',
      'onyx_defense',
      'topaz_builder',
      'sapphire_scholar',
      'garnet_trainer',
    ])
      GameAssetImage.gem(k),
    GameAssetImage.summonSeal,
    GameAssetImage.emir,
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
    expect(GameAssetImage.mapEnemy('bandits'),
        GameAssetImage.mapTile('bandit_camp'));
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
