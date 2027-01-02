import 'package:equatable/equatable.dart';

import 'city.dart';
import 'gear_compare.dart';

/// What is waiting for the player, counted once for the menus and the buildings.
/// Server-side claims come in [City.badges]; the rest is read from the city itself.
class CityBadges extends Equatable {
  const CityBadges({
    this.heroes = 0,
    this.army = 0,
    this.alliance = 0,
    this.warAttacks = 0,
    this.chests = 0,
    this.emir = 0,
    this.gifts = 0,
    this.tasks = 0,
    this.events = 0,
    this.mail = 0,
    this.social = 0,
    this.titlesOnly = false,
    this.readyBuildings = const {},
  });

  factory CityBadges.of(
    City city,
    DateTime now,
    bool Function(Map<String, int>) canAfford,
  ) {
    int server(String key) => city.badges[key] ?? 0;
    int one(bool ready) => ready ? 1 : 0;

    final heroes = _heroes(city, now);
    final army = city.army;
    final readyCamps = <String>{};
    if (!city.hungry) {
      for (final t in army.types) {
        if (t.requiresResearch.isNotEmpty) continue;
        final campLvl = army.campLevelFor(t.type);
        if (campLvl > 0 &&
            army.activeActionFor(t.type) == null &&
            canAfford(army.trainingCost(t.type, 1, 1))) {
          readyCamps.add(t.camp);
        }
      }
    }
    final canTrain = readyCamps.isNotEmpty;
    final canHeal = army.hospitalLevel > 0 &&
        army.healActions.isEmpty &&
        city.totalWounded > 0;
    final emir = city.emir;
    final chests = one(emir.dailyChestAt == null ||
            !emir.dailyChestAt!.isAfter(now)) +
        one(!emir.starterChestClaimed);

    return CityBadges(
      heroes: heroes,
      army: one(canTrain) + one(canHeal),
      alliance: server('alliance_helps') +
          server('alliance_requests') +
          server('alliance_incoming_attacks'),
      warAttacks: server('alliance_incoming_attacks'),
      chests: chests,
      emir: emir.skills.availablePoints +
          GearAdvisor(city).betterCount +
          chests,
      gifts: server('sign_in'),
      tasks: server('daily_chests') +
          server('achievements') +
          server('starter_quests'),
      events: server('race') + server('seasonal'),
      mail: server('mail_unread'),
      social: server('social_unread'),
      titlesOnly: server('daily_chests') == 0 &&
          server('starter_quests') == 0 &&
          server('achievements') > 0,
      readyBuildings: {
        if (_canResearch(city, canAfford)) 'house_of_wisdom',
        ...readyCamps,
        if (canHeal) 'hospital',
        if (heroes > 0) 'hero_hall',
        if (_canCraft(city, canAfford)) 'forge',
      },
    );
  }

  final int heroes;
  final int army;
  final int alliance;
  final int warAttacks;

  /// Free chests, opened from the emir's store and counted in [emir] too.
  final int chests;
  final int emir;
  final int gifts;
  final int tasks;
  final int events;
  final int mail;

  /// Private messages not read yet.
  final int social;

  /// The tasks badge is only about achievements, which live in their own tab.
  final bool titlesOnly;

  /// Building types with a free queue and something to put in it, or something to collect.
  final Set<String> readyBuildings;

  int get side => gifts + tasks + events;

  static int _heroes(City city, DateTime now) {
    final heroes = city.heroes;
    if (heroes.hallLevel < 1) return 0;

    var count = 0;
    for (final banner in heroes.recruit.banners) {
      final readyAt = heroes.recruit.freeReadyAt(banner.key);
      if (readyAt == null || !readyAt.isAfter(now)) count++;
    }
    for (final hero in heroes.roster) {
      final needed = hero.recruited ? hero.nextStarShards : hero.recruitShards;
      if (needed != null && needed > 0 && hero.shards >= needed) count++;
    }
    return count;
  }

  static bool _canResearch(
    City city,
    bool Function(Map<String, int>) canAfford,
  ) {
    final research = city.research;
    if (research.houseLevel < 1 || research.busy) return false;
    return research.techs.any((t) {
      final next = t.next;
      return next != null &&
          next.missingPrereqs.isEmpty &&
          next.requiresHouse <= research.houseLevel &&
          canAfford(next.cost);
    });
  }

  static bool _canCraft(
    City city,
    bool Function(Map<String, int>) canAfford,
  ) {
    final forge = city.forge;
    if (forge.level < 1 || forge.busy) return false;

    for (final quality in forge.qualities) {
      if (!quality.enabled ||
          quality.emirLevel > city.emir.level ||
          !canAfford({'stone': quality.stone, 'dinar': quality.dinar})) {
        continue;
      }
      for (final set in forge.sets) {
        final enough = set.recipeMaterials.entries
            .every((m) => city.emir.materialQty(m.key, quality.key) >= m.value);
        if (!enough) continue;
        // Above the first quality, a piece of the quality below is needed.
        final hasBase = quality.rank <= 1 ||
            city.emir.items.any((i) =>
                i.setKey == set.key &&
                i.equippedSlot == null &&
                !i.craftingLocked &&
                (forge.qualityInfo(i.quality)?.rank ?? 0) == quality.rank - 1);
        if (hasBase) return true;
      }
    }
    return false;
  }

  @override
  List<Object?> get props => [
        heroes,
        army,
        alliance,
        warAttacks,
        chests,
        emir,
        gifts,
        tasks,
        events,
        mail,
        social,
        titlesOnly,
        readyBuildings,
      ];
}
