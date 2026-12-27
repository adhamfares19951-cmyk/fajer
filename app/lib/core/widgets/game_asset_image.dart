import 'package:flutter/material.dart';

/// Displays a bundled `.webp` (or any) game asset when present, and falls back
/// cleanly to [fallback] with zero exceptions when the art file has not been
/// dropped into `app/assets/` yet.
class GameAssetImage extends StatelessWidget {
  const GameAssetImage({
    super.key,
    required this.assetPath,
    required this.fallback,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.borderRadius,
  });

  final String assetPath;
  final Widget fallback;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final BorderRadius? borderRadius;

  /// Canonical asset path helpers matching the game's `.webp` art layout.
  static String hero(String heroKey) => 'assets/heroes/$heroKey.webp';

  static String troop(String troopType) {
    final normalized = troopType == 'archer' ? 'archers' : troopType;
    return 'assets/battle/troop_$normalized.webp';
  }

  static String formation(String formationKey) =>
      'assets/battle/formation_$formationKey.webp';

  static String battleReport(String outcome) =>
      'assets/battle/report_$outcome.webp';

  static String mapRegion(String regionKey) =>
      'assets/map/region_$regionKey.webp';

  static String mapTile(String tileKey) => 'assets/map/tile_$tileKey.webp';

  /// The server names a map enemy by `enemy_key`; its picture is named after
  /// the gear set it drops. Plain bandits (and unknown keys) use the camp.
  static String mapEnemy(String enemyKey) => switch (enemyKey) {
        'mountain_raiders' => 'assets/map/enemy_murabitun.webp',
        'border_riders' => 'assets/map/enemy_muwahhidun.webp',
        'forest_bandits' => 'assets/map/enemy_thughur_archers.webp',
        'coastal_pirates' => 'assets/map/enemy_fleet.webp',
        'rebel_fortresses' => 'assets/map/enemy_caliphs_guard.webp',
        'ruins_exploration' => 'assets/map/enemy_zahra_builders.webp',
        'caravan_events' => 'assets/map/enemy_cordoba_scholars.webp',
        _ => mapTile('bandit_camp'),
      };

  static String pet(String petKey) => 'assets/pets/$petKey.webp';

  static String hunt(String key) => 'assets/hunt/$key.webp';

  static String material(String materialKey) =>
      'assets/icons/materials/$materialKey.webp';

  static String gem(String gemKey) => 'assets/icons/gems/$gemKey.webp';

  static String gear(String slotType) => 'assets/icons/gear/$slotType.webp';

  static String setBadge(String setKey) => 'assets/icons/sets/$setKey.webp';

  static String emirSkill(String skillKey) =>
      'assets/icons/emir_skills/$skillKey.webp';

  static String researchBranch(String branchKey) =>
      'assets/icons/research/branch_$branchKey.webp';

  static String researchTech(String techKey) =>
      'assets/icons/research/$techKey.webp';

  static String uiBg(String screenKey) => 'assets/ui/bg/$screenKey.webp';

  static String uiKit(String pieceKey) => 'assets/ui/kit/$pieceKey.webp';

  static const String goldCoin = 'assets/icons/gold_coin.webp';
  static const String dinar = 'assets/icons/dinar.webp';
  static const String iron = 'assets/icons/iron.webp';

  static const String emir = 'assets/city/emir_avatar.webp';

  static const String summonSeal = 'assets/icons/summon_seal.webp';

  @override
  Widget build(BuildContext context) {
    Widget child = Image.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => fallback,
    );

    if (borderRadius != null) {
      child = ClipRRect(borderRadius: borderRadius!, child: child);
    }

    return child;
  }
}
