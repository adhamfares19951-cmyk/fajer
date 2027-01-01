/// Rarity of an item, a reward or a hero: picks the colour of its tile.
enum GameRarity { common, uncommon, rare, epic, legendary }

/// Every picture of the game by name. The one place that ties a server key to a file, so
/// a picture is replaced here (or by dropping a file with the same name) and nowhere else.
abstract final class GameArt {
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
    // A city that held; a lost one has the picture of defeat.
    if (isDefender && outcome == 'victory') return reportBanner('defense');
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
    final mapped = switch (buildingType) {
      'barracks' => 'infantry_camp',
      'quarry' => 'warehouse',
      _ => buildingType,
    };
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
      // Hero training books. The art is not drawn yet; callers pass a
      // `fallback` icon, so the path is wired now and picks up the file later.
      'hero_book_small' => 'assets/items/hero_book_small.webp',
      'hero_book_medium' => 'assets/items/hero_book_medium.webp',
      'hero_book_large' => 'assets/items/hero_book_large.webp',
      'hero_book_royal' => 'assets/items/hero_book_royal.webp',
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

  /// A city of the map, for a player without a hero picture.
  static const castle = 'assets/map/castle_2.webp';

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

  // --- World map (art pack 3): 640px pictures standing on an oval of ground ---

  static String mapIso(String name) => 'assets/map_iso/$name.webp';

  static String mapResource(String resourceKey) => mapIso('map_$resourceKey');

  static const String bigRaiderCamp = 'assets/map_iso/map_raider_big.webp';

  /// Target of a map enemy. Raiders without a picture in the new pack keep their own old
  /// one, so no two kinds look the same.
  static String mapFoe(String enemyKey) => switch (enemyKey) {
        'coastal_pirates' => mapIso('map_corsair_cove'),
        'rebel_fortresses' => mapIso('map_mountain_fort'),
        'ruins_exploration' => mapIso('map_ruins'),
        'caravan_events' => mapIso('map_caravan'),
        'mountain_raiders' ||
        'border_riders' ||
        'forest_bandits' =>
          mapEnemy(enemyKey),
        _ => mapIso('map_bandit_camp'),
      };

  /// Player castle by palace level.
  static String mapCastle(int palaceLevel) => mapIso(palaceLevel >= 16
      ? 'map_castle_3'
      : palaceLevel >= 8
          ? 'map_castle_2'
          : 'map_castle_1');

  /// Walking army: a strip of four frames. `front` walks down-left, `back` up-left.
  static String march(String kind, {required bool back}) =>
      'assets/march/march_${kind}_${back ? 'back' : 'front'}.webp';

  static String pet(String petKey) => 'assets/pets/$petKey.webp';

  static String hunt(String key) => 'assets/hunt/$key.webp';

  static String material(String materialKey) =>
      'assets/icons/materials/$materialKey.webp';

  static String gem(String gemKey) => 'assets/icons/gems/$gemKey.webp';

  static String gear(String slotType) => slotType == 'accessory'
      ? 'assets/icons/gear/accessory_1.webp'
      : 'assets/icons/gear/$slotType.webp';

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

  /// Stable avatar for any player city: the current player always gets [emir],
  /// while other players map deterministically by [cityId] to `avatars/avatar_1..4.webp`
  /// (`avatar_5..8` are reserved for the future avatar-picker batch).
  static String playerAvatar(int? cityId, {bool isMe = false}) {
    if (isMe) return emir;
    final idx = ((cityId ?? 0).abs() % 4) + 1;
    return 'assets/avatars/avatar_$idx.webp';
  }

  static const String summonSeal = 'assets/icons/summon_seal.webp';
  static const String summonBackground = 'assets/screens/summon_background.webp';
  static const String loadingScreen = 'assets/screens/loading_screen.webp';

  /// Opening story illustrations (`1..4`).
  static String story(int step) =>
      'assets/screens/story_${step.clamp(1, 4)}.webp';

  /// Wide event banners (`weekly_race`, `ramadan`, `eid_al_fitr`, `eid_al_adha`, `big_raider`).
  static String eventBanner(String eventKey) => switch (eventKey) {
        'weekly_race' => 'assets/events/event_weekly_race.webp',
        'ramadan' => 'assets/events/event_ramadan.webp',
        'eid_al_fitr' || 'eid_fitr' => 'assets/events/event_eid_fitr.webp',
        'eid_al_adha' || 'eid_adha' => 'assets/events/event_eid_adha.webp',
        'big_raider' || 'big_raider_camp' =>
          'assets/events/event_big_raider.webp',
        _ => 'assets/events/event_weekly_race.webp',
      };

  // --- Interface pieces and flat icons (art packs 3 and 4) ---

  static String kit2(String piece) => 'assets/ui/kit2/$piece.webp';

  static String rarityTile(GameRarity rarity) => kit2('tile_${rarity.name}');

  static String menu(String key) => 'assets/icons/menu/$key.webp';
  static String war(String key) => 'assets/icons/war/$key.webp';
  static String shop(String key) => 'assets/icons/shop/$key.webp';
  static String rank(String key) => 'assets/icons/ranks/$key.webp';
  static String emblem(String key) => 'assets/icons/emblems/$key.webp';
  static String eventIcon(String key) => 'assets/icons/events/$key.webp';

  /// `achievements` and `titles` of the server's `events.php`, by the same key.
  static String achievement(String key) => 'assets/icons/achievements/$key.webp';
  static String title(String key) => 'assets/icons/titles/$key.webp';

  /// Adviser of the guide: `welcome`, `point` or `celebrate`.
  static String advisor(String pose) => 'assets/advisor/$pose.webp';

  /// Palace isometric sprite by level (START.md §2).
  /// `zahra_marble` skin overrides all level sprites when active.
  static String palaceByLevel(int level, {String? castleSkin}) {
    if (castleSkin == 'zahra_marble') {
      return 'assets/city_iso/palace_skin_zahra.webp';
    }
    if (level <= 5) return 'assets/city_iso/palace_1.webp';
    if (level <= 12) return 'assets/city_iso/palace_2.webp';
    if (level <= 19) return 'assets/city_iso/palace.webp';
    if (level <= 24) return 'assets/city_iso/palace_4.webp';
    return 'assets/city_iso/palace_5.webp';
  }

  /// New building under construction (`level == 0` with an active upgrade timer).
  static const String constructionSite =
      'assets/city_iso/construction_site.webp';

  /// Walking citizen sprites (`guard`, `man`, `porter`, `woman`).
  static String peopleWalk(String role, {required bool back}) =>
      'assets/people/walk_${role}_${back ? 'back' : 'front'}.webp';

  static String itemPicture(String key) => 'assets/items/$key.webp';

  static const _resources = {'wheat', 'wood', 'stone', 'dinar', 'iron'};

  /// Large picture of a resource, for tiles.
  static String resource(String key) =>
      itemPicture(_resources.contains(key) ? key : 'chest_small_mixed');

  // --- Rarity colours. Looks only: the server sends no rarity for these yet. ---

  static GameRarity resourceRarity(String key) => switch (key) {
        'dinar' => GameRarity.rare,
        'iron' => GameRarity.epic,
        _ => GameRarity.uncommon,
      };

  static GameRarity itemRarity(String itemKey) => switch (itemKey) {
        'shield_3d' => GameRarity.legendary,
        'shield_24h' => GameRarity.rare,
        'shield_8h' ||
        'speedup_60m' ||
        'speedup_bundle_small' =>
          GameRarity.uncommon,
        _ when itemKey.endsWith('_5m') && itemKey.startsWith('chest_') =>
          GameRarity.legendary,
        _ when itemKey.endsWith('_500k') => GameRarity.epic,
        _ when itemKey.endsWith('_50k') || itemKey.endsWith('_medium') =>
          GameRarity.uncommon,
        _ => GameRarity.common,
      };

  static GameRarity qualityRarity(String quality) => switch (quality) {
        'green' => GameRarity.uncommon,
        'blue' => GameRarity.rare,
        'purple' => GameRarity.epic,
        'gold' || 'red' => GameRarity.legendary,
        _ => GameRarity.common,
      };

  /// Gem grades and troop tiers, 1 to 5.
  static GameRarity gradeRarity(int grade) =>
      GameRarity.values[grade.clamp(1, 5) - 1];

  static GameRarity heroRarity(String rarity) => switch (rarity) {
        'legendary' => GameRarity.legendary,
        'rare' => GameRarity.epic,
        _ => GameRarity.rare,
      };
}
