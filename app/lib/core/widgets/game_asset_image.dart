import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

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

  /// Tier-specific troop portrait (`assets/troops/<type>_t<1..5>.webp`).
  static String troopTier(String troopType, int tier) {
    final normalized = troopType == 'archers' ? 'archer' : troopType;
    final clamped = tier.clamp(1, 5);
    return 'assets/troops/${normalized}_t$clamped.webp';
  }

  static String formation(String formationKey) =>
      'assets/battle/formation_$formationKey.webp';

  static String battleReport(String outcome) =>
      'assets/battle/report_$outcome.webp';

  /// Detailed report banner (`assets/reports/report_<key>.webp`).
  static String reportBanner(String key) => 'assets/reports/report_$key.webp';

  /// Chooses the best report banner from outcome and battle context.
  static String reportBannerFor({
    required String outcome,
    bool isScout = false,
    bool isGather = false,
    bool isRally = false,
    bool hasSiege = false,
    bool isDefender = false,
  }) {
    if (isScout) return reportBanner('scout');
    if (isGather) return reportBanner('gather');
    if (isRally) return reportBanner('rally');
    if (hasSiege && !isDefender) return reportBanner('siege');
    if (isDefender && outcome != 'victory') return reportBanner('defense');
    return switch (outcome) {
      'victory' => reportBanner('victory'),
      'defeat' => reportBanner('defeat'),
      'draw' => reportBanner('draw'),
      _ => reportBanner('victory'),
    };
  }

  static const Set<String> _interiorsAvailable = {
    'archery_camp',
    'cavalry_camp',
    'embassy',
    'forge',
    'hero_hall',
    'hospital',
    'house_of_wisdom',
    'infantry_camp',
    'market',
    'mews',
    'palace',
    'prison',
    'siege_workshop',
    'wall',
    'warehouse',
    'wish_house',
  };

  /// Interior header banner (`assets/interiors/inside_<building>.webp`), or null if none.
  static String? buildingInterior(String buildingType) {
    final mapped = buildingType == 'barracks' ? 'infantry_camp' : buildingType;
    if (!_interiorsAvailable.contains(mapped)) return null;
    return 'assets/interiors/inside_$mapped.webp';
  }

  /// Item artwork (`assets/items/*.webp`) for chests, speedups, shields, and resources.
  static String? item(String itemKey) {
    // Resource chests
    if (itemKey.startsWith('chest_')) {
      final isBig = itemKey.endsWith('_500k') || itemKey.endsWith('_5m');
      final prefix = isBig ? 'chest_big_' : 'chest_small_';
      final res = itemKey.contains('_wheat_')
          ? 'wheat'
          : itemKey.contains('_wood_')
              ? 'wood'
              : itemKey.contains('_stone_')
                  ? 'stone'
                  : itemKey.contains('_dinar_')
                      ? 'dinar'
                      : itemKey.contains('_iron_')
                          ? 'iron'
                          : 'mixed';
      return 'assets/items/$prefix$res.webp';
    }
    // Speedups
    return switch (itemKey) {
      'speedup_5m' || 'speedup_15m' || 'speedup_beginner' =>
        'assets/items/speedup_bronze.webp',
      'speedup_60m' => 'assets/items/speedup_silver.webp',
      'speedup_bundle_small' => 'assets/items/speedup_bundle.webp',
      'speedup_building' => 'assets/items/speedup_building.webp',
      'speedup_research' => 'assets/items/speedup_research.webp',
      'speedup_training' => 'assets/items/speedup_training.webp',
      'speedup_healing' => 'assets/items/speedup_healing.webp',
      'speedup_march' => 'assets/items/speedup_march.webp',
      // Shields
      'shield_8h' => 'assets/items/shield_bronze.webp',
      'shield_24h' => 'assets/items/shield_silver.webp',
      'shield_3d' => 'assets/items/shield_gold.webp',
      _ => null,
    };
  }

  /// 5M resource chests reuse `chest_big_*` with a gold frame overlay.
  static bool isGoldFramedItem(String itemKey) =>
      itemKey.startsWith('chest_') && itemKey.endsWith('_5m');

  /// Short label overlaid onto item art (duration/size), computed by app from key.
  static String? itemBadge(String itemKey) => switch (itemKey) {
        'speedup_5m' => '5m',
        'speedup_15m' || 'speedup_beginner' || 'speedup_bundle_small' => '15m',
        'speedup_60m' => '60m',
        'shield_8h' => '8h',
        'shield_24h' => '24h',
        'shield_3d' => '3d',
        _ when itemKey.endsWith('_50k') => '50K',
        _ when itemKey.endsWith('_500k') => '500K',
        _ when itemKey.endsWith('_5m') => '5M',
        _ => null,
      };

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

/// Renders an item icon from `assets/items/` with optional gold frame (for 5M chests)
/// and duration/size badge. Below 24px it stays a simple monochrome icon.
class ItemArtIcon extends StatelessWidget {
  const ItemArtIcon({
    super.key,
    required this.itemKey,
    this.size = 44,
    this.quantity,
    this.fallbackIcon = Icons.inventory_2_outlined,
  });

  final String itemKey;
  final double size;
  final int? quantity;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    if (size < 24) {
      return Icon(fallbackIcon, size: size, color: const Color(0xFFF3CF7A));
    }

    final asset = GameAssetImage.item(itemKey);
    final goldFrame = GameAssetImage.isGoldFramedItem(itemKey);
    final sizeMark = GameAssetImage.itemBadge(itemKey);
    final badge = quantity != null && quantity! > 1
        ? '×$quantity'
        : (sizeMark == null ? null : AppStrings.of(context).itemBadge(sizeMark));

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF0E1824),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: goldFrame
              ? const Color(0xFFFFD54F)
              : const Color(0x66D9A441),
          width: goldFrame ? 2.2 : 1.0,
        ),
        boxShadow: goldFrame
            ? const [BoxShadow(color: Color(0x66FFD54F), blurRadius: 6)]
            : null,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: const EdgeInsets.all(3),
            child: asset != null
                ? GameAssetImage(
                    assetPath: asset,
                    fit: BoxFit.contain,
                    fallback: Icon(fallbackIcon,
                        size: size * 0.55, color: const Color(0xFFF3CF7A)),
                  )
                : Icon(fallbackIcon,
                    size: size * 0.55, color: const Color(0xFFF3CF7A)),
          ),
          if (badge != null)
            Positioned(
              right: 2,
              bottom: 1,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
                decoration: BoxDecoration(
                  color: const Color(0xE60A111A),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badge,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
