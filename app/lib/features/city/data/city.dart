import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import '../../rally/data/rally_models.dart';
import 'reward.dart';

Map<String, int> _costFrom(dynamic json) => json is Map
    ? json.map((key, value) => MapEntry(key.toString(), (value as num).toInt()))
    : const {};

Map<String, double> _doubleMapFrom(dynamic json) => json is Map
    ? json.map(
        (key, value) => MapEntry(key.toString(), (value as num).toDouble()),
      )
    : const {};

class ResourceStock extends Equatable {
  const ResourceStock({
    required this.type,
    required this.amount,
    required this.ratePerHour,
    required this.capacity,
  });

  factory ResourceStock.fromJson(Map<String, dynamic> json) => ResourceStock(
        type: json['type'] as String,
        amount: (json['amount'] as num).toDouble(),
        ratePerHour: (json['rate_per_hour'] as num).toDouble(),
        capacity: (json['capacity'] as num).toInt(),
      );

  final String type;

  /// Amount at the moment the server answered.
  final double amount;
  final double ratePerHour;
  final int capacity;

  /// Same rule as the server (Formulas::accrue): grows with time, stops at capacity,
  /// never cuts a stock that is already above it, never below zero.
  ///
  /// [floor] is the Warehouse's protected amount (wheat only): a falling stock stops there,
  /// and a stock already below it stays where it is.
  double amountAfter(Duration elapsed, {double floor = 0}) {
    final seconds = math.max(0, elapsed.inMilliseconds) / 1000;
    var next = amount + ratePerHour * seconds / 3600;
    if (ratePerHour > 0) {
      next = amount >= capacity ? amount : math.min(capacity.toDouble(), next);
    }
    if (floor > 0 && ratePerHour < 0) {
      if (amount <= floor) return amount;
      next = math.max(floor, next);
    }
    return math.max(0.0, next);
  }

  @override
  List<Object?> get props => [type, amount, ratePerHour, capacity];
}

/// What the next level of a building costs and gives (decided by the server).
class NextLevel extends Equatable {
  const NextLevel({
    required this.level,
    required this.cost,
    required this.seconds,
    this.baseSeconds,
    required this.powerGain,
    required this.requiresPalace,
    this.requiresBuildings = const {},
  });

  factory NextLevel.fromJson(Map<String, dynamic> json) => NextLevel(
        level: json['level'] as int,
        cost: _costFrom(json['cost']),
        seconds: (json['seconds'] as num).toInt(),
        baseSeconds: (json['base_seconds'] as num?)?.toInt(),
        powerGain: (json['power_gain'] as num).toInt(),
        requiresPalace: json['requires_palace'] as int?,
        requiresBuildings: _costFrom(json['requires_buildings']),
      );

  final int level;
  final Map<String, int> cost;
  final int seconds;
  final int? baseSeconds;
  final int powerGain;

  /// Palace level needed first, or null.
  final int? requiresPalace;

  /// Other buildings required before upgrading (e.g. palace 8 -> wall 7, barracks 7).
  final Map<String, int> requiresBuildings;

  @override
  List<Object?> get props => [
        level,
        cost,
        seconds,
        baseSeconds,
        powerGain,
        requiresPalace,
        requiresBuildings,
      ];
}

/// Server-computed Warehouse storage capacity and loot protection (current & after upgrade).
class WarehouseInfo extends Equatable {
  const WarehouseInfo({
    required this.level,
    required this.capacity,
    required this.protectedPerResource,
    required this.protectedRatio,
    this.nextLevel,
    this.nextCapacity,
    this.nextProtectedPerResource,
    this.nextProtectedRatio,
  });

  factory WarehouseInfo.fromJson(Map<String, dynamic> json) => WarehouseInfo(
        level: (json['level'] as num).toInt(),
        capacity: (json['capacity'] as num).toInt(),
        protectedPerResource: (json['protected_per_resource'] as num).toInt(),
        protectedRatio: (json['protected_ratio'] as num).toDouble(),
        nextLevel: (json['next_level'] as num?)?.toInt(),
        nextCapacity: (json['next_capacity'] as num?)?.toInt(),
        nextProtectedPerResource:
            (json['next_protected_per_resource'] as num?)?.toInt(),
        nextProtectedRatio: (json['next_protected_ratio'] as num?)?.toDouble(),
      );

  final int level;
  final int capacity;
  final int protectedPerResource;
  final double protectedRatio;
  final int? nextLevel;
  final int? nextCapacity;
  final int? nextProtectedPerResource;
  final double? nextProtectedRatio;

  @override
  List<Object?> get props => [
        level,
        capacity,
        protectedPerResource,
        protectedRatio,
        nextLevel,
        nextCapacity,
        nextProtectedPerResource,
        nextProtectedRatio,
      ];
}

/// Server-computed demolish eligibility, duration, and refund for one level of a building.
class DemolishInfo extends Equatable {
  const DemolishInfo({
    required this.canDemolish,
    this.reason,
    required this.toLevel,
    required this.seconds,
    this.refund = const {},
  });

  factory DemolishInfo.fromJson(Map<String, dynamic> json) => DemolishInfo(
        canDemolish: json['can_demolish'] == true,
        reason: json['reason'] as String?,
        toLevel: (json['to_level'] as num?)?.toInt() ?? 0,
        seconds: (json['seconds'] as num?)?.toInt() ?? 0,
        refund: _costFrom(json['refund']),
      );

  final bool canDemolish;
  final String? reason;
  final int toLevel;
  final int seconds;
  final Map<String, int> refund;

  @override
  List<Object?> get props => [canDemolish, reason, toLevel, seconds, refund];
}

class BuildingInfo extends Equatable {
  const BuildingInfo({
    required this.id,
    required this.type,
    required this.plot,
    required this.level,
    required this.productionPerHour,
    this.maxLevel = 25,
    this.next,
    this.demolish,
  });

  factory BuildingInfo.fromJson(Map<String, dynamic> json) => BuildingInfo(
        id: json['id'] as int,
        type: json['type'] as String,
        plot: json['plot'] as int?,
        level: json['level'] as int,
        productionPerHour: (json['production_per_hour'] as num).toDouble(),
        maxLevel: (json['max_level'] as int?) ?? 25,
        next: json['next'] == null
            ? null
            : NextLevel.fromJson(json['next'] as Map<String, dynamic>),
        demolish: json['demolish'] is Map<String, dynamic>
            ? DemolishInfo.fromJson(json['demolish'] as Map<String, dynamic>)
            : null,
      );

  final int id;
  final String type;

  /// Resource plot number, or null inside the wall.
  final int? plot;

  /// 0 while the first construction is still running.
  final int level;
  final double productionPerHour;
  final int maxLevel;

  /// Null at max level.
  final NextLevel? next;
  final DemolishInfo? demolish;

  @override
  List<Object?> get props =>
      [id, type, plot, level, productionPerHour, maxLevel, next, demolish];
}

/// A running timer (building, upgrading, or demolishing).
class BuildAction extends Equatable {
  const BuildAction({
    required this.id,
    this.type = 'building_upgrade',
    required this.buildingId,
    required this.buildingType,
    required this.toLevel,
    required this.startedAt,
    required this.finishesAt,
  });

  factory BuildAction.fromJson(Map<String, dynamic> json) => BuildAction(
        id: json['id'] as int,
        type: (json['type'] as String?) ?? 'building_upgrade',
        buildingId: json['building_id'] as int,
        buildingType: json['building_type'] as String,
        toLevel: json['to_level'] as int,
        startedAt: DateTime.parse(json['started_at'] as String).toUtc(),
        finishesAt: DateTime.parse(json['finishes_at'] as String).toUtc(),
      );

  final int id;
  final String type;
  final int buildingId;
  final String buildingType;
  final int toLevel;
  final DateTime startedAt;
  final DateTime finishesAt;

  bool get isDemolish => type == 'building_demolish';

  Duration leftAt(DateTime now) {
    final left = finishesAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// 0.0 → 1.0
  double progressAt(DateTime now) {
    final total = finishesAt.difference(startedAt).inMilliseconds;
    if (total <= 0) return 1;
    return (now.difference(startedAt).inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  List<Object?> get props =>
      [id, type, buildingId, buildingType, toLevel, startedAt, finishesAt];
}

class PlotInfo extends Equatable {
  const PlotInfo({
    required this.plot,
    required this.opensAtPalace,
    this.onlyType,
    this.buildingId,
  });

  factory PlotInfo.fromJson(Map<String, dynamic> json) => PlotInfo(
        plot: json['plot'] as int,
        opensAtPalace: json['opens_at_palace'] as int,
        onlyType: json['only_type'] as String?,
        buildingId: json['building_id'] as int?,
      );

  final int plot;
  final int opensAtPalace;
  final String? onlyType;
  final int? buildingId;

  @override
  List<Object?> get props => [plot, opensAtPalace, onlyType, buildingId];
}

/// One building type and what it takes to build it.
class CatalogEntry extends Equatable {
  const CatalogEntry({
    required this.type,
    required this.maxLevel,
    required this.unlockPalace,
    required this.onPlot,
    required this.buildCost,
    required this.buildSeconds,
    this.buildBaseSeconds,
  });

  factory CatalogEntry.fromJson(Map<String, dynamic> json) => CatalogEntry(
        type: json['type'] as String,
        maxLevel: json['max_level'] as int,
        unlockPalace: json['unlock_palace'] as int,
        onPlot: json['on_plot'] as bool,
        buildCost: _costFrom(json['build_cost']),
        buildSeconds: (json['build_seconds'] as num).toInt(),
        buildBaseSeconds: (json['build_base_seconds'] as num?)?.toInt(),
      );

  final String type;
  final int maxLevel;
  final int unlockPalace;
  final bool onPlot;
  final Map<String, int> buildCost;
  final int buildSeconds;
  final int? buildBaseSeconds;

  @override
  List<Object?> get props => [
        type,
        maxLevel,
        unlockPalace,
        onPlot,
        buildCost,
        buildSeconds,
        buildBaseSeconds,
      ];
}

class GameRules extends Equatable {
  const GameRules({
    this.builderQueues = 1,
    this.secondBuilderPalaceLevel = 10,
    this.freeFinishSeconds = 180,
    this.speedupGoldPerMinute = 1,
    this.pveEnergyCost = 10,
    this.rallyDurationsMinutes = const [5, 10, 15],
    this.rallyMaxParticipants = 10,
    this.rallyCampEnergyCost = 10,
    this.rallyMinParticipants = 0,
    this.pvpMaxPalaceGap = 5,
  });

  factory GameRules.fromJson(Map<String, dynamic>? json) => json == null
      ? const GameRules()
      : GameRules(
          builderQueues: json['builder_queues'] as int,
          secondBuilderPalaceLevel:
              (json['second_builder_palace_level'] as num?)?.toInt() ?? 10,
          freeFinishSeconds: json['free_finish_seconds'] as int,
          speedupGoldPerMinute: json['speedup_gold_per_minute'] as int,
          pveEnergyCost: (json['pve_energy_cost'] as num?)?.toInt() ?? 10,
          rallyDurationsMinutes: ((json['rally_durations_minutes'] as List?) ??
                  const [5, 10, 15])
              .map((e) => (e as num).toInt())
              .toList(),
          rallyMaxParticipants:
              (json['rally_max_participants'] as num?)?.toInt() ?? 10,
          rallyCampEnergyCost:
              (json['rally_camp_energy_cost'] as num?)?.toInt() ?? 10,
          rallyMinParticipants:
              (json['rally_min_participants'] as num?)?.toInt() ?? 0,
          pvpMaxPalaceGap:
              (json['pvp_max_palace_gap'] as num?)?.toInt() ?? 5,
        );

  final int builderQueues;
  final int secondBuilderPalaceLevel;
  final int freeFinishSeconds;
  final int speedupGoldPerMinute;
  final int pveEnergyCost;
  final List<int> rallyDurationsMinutes;
  final int rallyMaxParticipants;
  final int rallyCampEnergyCost;
  final int rallyMinParticipants;
  final int pvpMaxPalaceGap;

  /// Same rule as the server (BuildingService::speedupPrice).
  int speedupPrice(Duration left) {
    final seconds = (left.inMilliseconds / 1000).ceil();
    if (seconds <= freeFinishSeconds) return 0;
    return (seconds / 60).ceil() * speedupGoldPerMinute;
  }

  @override
  List<Object?> get props => [
        builderQueues,
        secondBuilderPalaceLevel,
        freeFinishSeconds,
        speedupGoldPerMinute,
        pveEnergyCost,
        rallyDurationsMinutes,
        rallyMaxParticipants,
        rallyCampEnergyCost,
        rallyMinParticipants,
        pvpMaxPalaceGap,
      ];
}

/// Living and wounded soldiers of one (type, tier) pair.
class TroopStack extends Equatable {
  const TroopStack({
    required this.type,
    required this.tier,
    required this.count,
    required this.wounded,
  });

  factory TroopStack.fromJson(Map<String, dynamic> json) => TroopStack(
        type: json['type'] as String,
        tier: (json['tier'] as num).toInt(),
        count: (json['count'] as num).toInt(),
        wounded: (json['wounded'] as num).toInt(),
      );

  final String type;
  final int tier;
  final int count;
  final int wounded;

  @override
  List<Object?> get props => [type, tier, count, wounded];
}

/// A running troop training, troop promotion, or hospital healing timer.
class TroopAction extends Equatable {
  const TroopAction({
    required this.id,
    required this.type,
    required this.troopType,
    required this.tier,
    required this.count,
    required this.startedAt,
    required this.finishesAt,
    this.fromTier,
    this.toTier,
  });

  factory TroopAction.fromJson(Map<String, dynamic> json) => TroopAction(
        id: json['id'] as int,
        type: json['type'] as String,
        troopType: json['troop_type'] as String,
        tier: ((json['tier'] ?? json['to_tier']) as num).toInt(),
        fromTier: (json['from_tier'] as num?)?.toInt(),
        toTier: (json['to_tier'] as num?)?.toInt(),
        count: (json['count'] as num).toInt(),
        startedAt: DateTime.parse(json['started_at'] as String).toUtc(),
        finishesAt: DateTime.parse(json['finishes_at'] as String).toUtc(),
      );

  final int id;
  final String type;
  final String troopType;
  final int tier;
  final int? fromTier;
  final int? toTier;
  final int count;
  final DateTime startedAt;
  final DateTime finishesAt;

  bool get isUpgrade => type == 'troop_upgrade';

  Duration leftAt(DateTime now) {
    final left = finishesAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// 0.0 → 1.0
  double progressAt(DateTime now) {
    final total = finishesAt.difference(startedAt).inMilliseconds;
    if (total <= 0) return 1;
    return (now.difference(startedAt).inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  List<Object?> get props => [
        id,
        type,
        troopType,
        tier,
        fromTier,
        toTier,
        count,
        startedAt,
        finishesAt,
      ];
}

class TroopTypeInfo extends Equatable {
  const TroopTypeInfo({
    required this.type,
    required this.baseCost,
    this.camp = 'infantry_camp',
    this.beats,
    this.weakTo,
    this.isMachine = false,
    this.upkeepMult = 1.0,
    this.loadMult = 1.0,
    this.baseStats = const {},
    this.repairCostBase = const {},
    this.requiresResearch = const {},
    this.tierNames = const {},
  });

  factory TroopTypeInfo.fromJson(Map<String, dynamic> json) {
    final rawTierNames = json['tier_names'];
    final tierNames = <int, String>{};
    if (rawTierNames is Map) {
      rawTierNames.forEach((k, v) {
        final parsed = int.tryParse('$k');
        if (parsed != null && v != null) {
          tierNames[parsed] = '$v';
        }
      });
    }

    final type = json['type'] as String;
    return TroopTypeInfo(
      type: type,
      camp: (json['camp'] as String?) ?? City.campTypeForTroop(type),
      beats: json['beats'] as String?,
      weakTo: json['weak_to'] as String?,
      isMachine: (json['is_machine'] as bool?) ?? false,
      upkeepMult: (json['upkeep_mult'] as num?)?.toDouble() ?? 1.0,
      loadMult: (json['load_mult'] as num?)?.toDouble() ?? 1.0,
      baseStats: _doubleMapFrom(json['base_stats']),
      baseCost: _doubleMapFrom(json['base_cost']),
      repairCostBase: _doubleMapFrom(json['repair_cost_base']),
      requiresResearch: _costFrom(json['requires_research']),
      tierNames: tierNames,
    );
  }

  final String type;
  final String camp;
  final String? beats;
  final String? weakTo;
  final bool isMachine;
  final double upkeepMult;
  final double loadMult;
  final Map<String, double> baseStats;

  /// Cost of one tier-1 soldier; may be a fraction (3.5 wood).
  final Map<String, double> baseCost;
  final Map<String, double> repairCostBase;
  final Map<String, int> requiresResearch;
  final Map<int, String> tierNames;

  @override
  List<Object?> get props => [
        type,
        camp,
        beats,
        weakTo,
        isMachine,
        upkeepMult,
        loadMult,
        baseStats,
        baseCost,
        repairCostBase,
        requiresResearch,
        tierNames,
      ];
}

class TroopTierInfo extends Equatable {
  const TroopTierInfo({
    required this.tier,
    required this.barracks,
    required this.costMult,
    required this.seconds,
    required this.power,
    required this.upkeep,
    this.statMult = 1.0,
    this.load = 2.5,
  });

  factory TroopTierInfo.fromJson(Map<String, dynamic> json) => TroopTierInfo(
        tier: (json['tier'] as num).toInt(),
        barracks: ((json['camp_level'] ?? json['barracks']) as num).toInt(),
        costMult: (json['cost_mult'] as num).toDouble(),
        seconds: (json['seconds'] as num).toDouble(),
        power: (json['power'] as num).toDouble(),
        upkeep: (json['upkeep'] as num).toDouble(),
        statMult: (json['stat_mult'] as num?)?.toDouble() ?? 1.0,
        load: (json['load'] as num?)?.toDouble() ?? 2.5,
      );

  final int tier;
  final int barracks;
  int get campLevel => barracks;
  final double costMult;

  /// Per soldier; fractions are allowed (2.6 s, 0.1 power).
  final double seconds;
  final double power;
  final double upkeep;
  final double statMult;
  final double load;

  @override
  List<Object?> get props =>
      [tier, barracks, costMult, seconds, power, upkeep, statMult, load];
}

/// Same rounding as server TroopService::ceilTotal: float noise first, then up.
int _ceilTotal(double total) => double.parse(total.toStringAsFixed(6)).ceil();

class ArmyInfo extends Equatable {
  const ArmyInfo({
    this.upkeepPerHour = 0,
    this.batchCap = 1000,
    this.campLevels = const {},
    this.batchCaps = const {},
    this.campSpeedBonuses = const {},
    this.trainingSpeedByType = const {},
    this.hospitalCap = 0,
    this.hospitalLevel = 0,
    this.barracksLevel = 0,
    this.drillGroundLevel = 0,
    this.marchCap = 5000,
    this.defenseLineCap = 150000,
    this.trainActions = const [],
    this.upgradeActions = const [],
    this.healActions = const [],
    this.types = const [],
    this.tiers = const [],
    this.healCostFactor = 0.3,
    this.healTimeFactor = 0.2,
    this.upgradeTimeFactor = 1.0,
  });

  factory ArmyInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ArmyInfo();

    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) =>
        ((json[key] as List?) ?? const [])
            .map((e) => parse(e as Map<String, dynamic>))
            .toList();

    return ArmyInfo(
      upkeepPerHour: (json['upkeep_per_hour'] as num?)?.toDouble() ?? 0,
      batchCap: (json['batch_cap'] as num?)?.toInt() ?? 1000,
      campLevels: _costFrom(json['camp_levels']),
      batchCaps: _costFrom(json['batch_caps']),
      campSpeedBonuses: _doubleMapFrom(json['camp_speed_bonuses']),
      trainingSpeedByType: _doubleMapFrom(json['training_speed_by_type']),
      hospitalCap: (json['hospital_cap'] as num?)?.toInt() ?? 0,
      hospitalLevel: (json['hospital_level'] as num?)?.toInt() ?? 0,
      barracksLevel: (json['barracks_level'] as num?)?.toInt() ?? 0,
      drillGroundLevel: (json['drill_ground_level'] as num?)?.toInt() ?? 0,
      marchCap: (json['march_cap'] as num?)?.toInt() ?? 5000,
      defenseLineCap: (json['defense_line_cap'] as num?)?.toInt() ?? 150000,
      trainActions: list('train_actions', TroopAction.fromJson),
      upgradeActions: list('upgrade_actions', TroopAction.fromJson),
      healActions: list('heal_actions', TroopAction.fromJson),
      types: list('types', TroopTypeInfo.fromJson),
      tiers: list('tiers', TroopTierInfo.fromJson),
      healCostFactor: (json['heal_cost_factor'] as num?)?.toDouble() ?? 0.3,
      healTimeFactor: (json['heal_time_factor'] as num?)?.toDouble() ?? 0.2,
      upgradeTimeFactor:
          (json['upgrade_time_factor'] as num?)?.toDouble() ?? 1.0,
    );
  }

  final double upkeepPerHour;
  final int batchCap;
  final Map<String, int> campLevels;
  final Map<String, int> batchCaps;
  final Map<String, double> campSpeedBonuses;
  final Map<String, double> trainingSpeedByType;
  final int hospitalCap;
  final int hospitalLevel;
  final int barracksLevel;
  final int drillGroundLevel;
  final int marchCap;
  final int defenseLineCap;
  final List<TroopAction> trainActions;
  final List<TroopAction> upgradeActions;
  final List<TroopAction> healActions;
  final List<TroopTypeInfo> types;
  final List<TroopTierInfo> tiers;
  final double healCostFactor;
  final double healTimeFactor;
  final double upgradeTimeFactor;

  List<TroopAction> get allCampActions => [...trainActions, ...upgradeActions];

  int campLevelFor(String troopType) =>
      campLevels.containsKey(troopType) ? campLevels[troopType]! : barracksLevel;

  int batchCapFor(String troopType) =>
      batchCaps.containsKey(troopType) ? batchCaps[troopType]! : batchCap;

  double campSpeedBonusFor(String troopType) =>
      campSpeedBonuses[troopType] ?? 0.0;

  double trainingSpeedFor(String troopType, double fallbackCityBonus) =>
      trainingSpeedByType[troopType] ??
      (fallbackCityBonus + campSpeedBonusFor(troopType));

  TroopAction? activeActionFor(String troopType) {
    for (final a in trainActions) {
      if (a.troopType == troopType) return a;
    }
    for (final a in upgradeActions) {
      if (a.troopType == troopType) return a;
    }
    return null;
  }

  TroopTypeInfo? typeInfo(String type) {
    for (final t in types) {
      if (t.type == type) return t;
    }
    return null;
  }

  TroopTierInfo? tierInfo(int tier) {
    for (final t in tiers) {
      if (t.tier == tier) return t;
    }
    return null;
  }

  /// Display-only unit stats derived strictly from server unit_stats * tier_stat_mult.
  ({
    double attack,
    double defense,
    double hp,
    double load,
    double upkeep,
    double power,
  }) unitStats(String type, int tier) {
    final typeDef = typeInfo(type);
    final tierDef = tierInfo(tier);
    final mult = tierDef?.statMult ?? 1.0;
    final atk = (typeDef?.baseStats['attack'] ?? 0) * mult;
    final def = (typeDef?.baseStats['defense'] ?? 0) * mult;
    final hp = (typeDef?.baseStats['hp'] ?? 0) * mult;
    final load = (tierDef?.load ?? 2.5) * (typeDef?.loadMult ?? 1.0);
    final upkeep = (tierDef?.upkeep ?? 0) * (typeDef?.upkeepMult ?? 1.0);
    final power = tierDef?.power ?? 0;
    return (
      attack: atk,
      defense: def,
      hp: hp,
      load: load,
      upkeep: upkeep,
      power: power,
    );
  }

  /// Same formula as server TroopService::trainingCost.
  Map<String, int> trainingCost(String type, int tier, int count) {
    final typeDef = typeInfo(type);
    final tierDef = tierInfo(tier);
    if (typeDef == null || tierDef == null || count <= 0) return const {};
    return typeDef.baseCost.map(
      (res, unit) =>
          MapEntry(
        res,
        unit > 0 ? _ceilTotal(unit * tierDef.costMult * count) : 0,
      ),
    );
  }

  /// Same formula as server TroopService::upgradeCost (strictly difference between tiers).
  Map<String, int> upgradeCost(
    String type,
    int fromTier,
    int toTier,
    int count,
  ) {
    if (toTier <= fromTier || count <= 0) return const {};
    final toCost = trainingCost(type, toTier, count);
    final fromCost = trainingCost(type, fromTier, count);
    return toCost.map(
      (res, amt) => MapEntry(res, math.max(0, amt - (fromCost[res] ?? 0))),
    );
  }

  /// Same formula as server TroopService::trainingSeconds.
  int trainingSeconds(int tier, int count) {
    final tierDef = tierInfo(tier);
    if (tierDef == null || count <= 0) return 0;
    return math.max(1, _ceilTotal(tierDef.seconds * count));
  }

  /// Same formula as server TroopService::upgradeSeconds.
  int upgradeSeconds(int fromTier, int toTier, int count) {
    final fromDef = tierInfo(fromTier);
    final toDef = tierInfo(toTier);
    if (fromDef == null || toDef == null || toTier <= fromTier || count <= 0) {
      return 0;
    }
    final rawDiff = math.max(0.0, (toDef.seconds - fromDef.seconds) * count);
    return math.max(1, _ceilTotal(rawDiff * upgradeTimeFactor));
  }

  /// Same formula as server TroopService::stacksPower, for one stack.
  int troopPower(int tier, int count) {
    final tierDef = tierInfo(tier);
    if (tierDef == null || count <= 0) return 0;
    return double.parse((tierDef.power * count).toStringAsFixed(6)).floor();
  }

  /// Same formula as server TroopService::healingCost (siege uses repairCostBase: wood & stone only).
  Map<String, int> healingCost(String type, int tier, int count) {
    final typeDef = typeInfo(type);
    final tierDef = tierInfo(tier);
    if (typeDef == null || tierDef == null || count <= 0) return const {};
    final base =
        typeDef.repairCostBase.isNotEmpty ? typeDef.repairCostBase : typeDef.baseCost;
    return base.map(
      (res, unit) => MapEntry(
        res,
        unit > 0
            ? _ceilTotal(
                _ceilTotal(unit * tierDef.costMult * count) * healCostFactor,
              )
            : 0,
      ),
    );
  }

  /// Same formula as server TroopService::healingSeconds.
  int healingSeconds(int tier, int count) {
    if (count <= 0) return 0;
    return math.max(1, _ceilTotal(trainingSeconds(tier, count) * healTimeFactor));
  }

  @override
  List<Object?> get props => [
        upkeepPerHour,
        batchCap,
        campLevels,
        batchCaps,
        campSpeedBonuses,
        trainingSpeedByType,
        hospitalCap,
        hospitalLevel,
        barracksLevel,
        drillGroundLevel,
        marchCap,
        defenseLineCap,
        trainActions,
        upgradeActions,
        healActions,
        types,
        tiers,
        healCostFactor,
        healTimeFactor,
        upgradeTimeFactor,
      ];
}

/// A running House of Wisdom research timer.
class ResearchAction extends Equatable {
  const ResearchAction({
    required this.id,
    required this.techKey,
    required this.toLevel,
    required this.startedAt,
    required this.finishesAt,
  });

  factory ResearchAction.fromJson(Map<String, dynamic> json) => ResearchAction(
        id: json['id'] as int,
        techKey: json['tech_key'] as String,
        toLevel: (json['to_level'] as num).toInt(),
        startedAt: DateTime.parse(json['started_at'] as String).toUtc(),
        finishesAt: DateTime.parse(json['finishes_at'] as String).toUtc(),
      );

  final int id;
  final String techKey;
  final int toLevel;
  final DateTime startedAt;
  final DateTime finishesAt;

  Duration leftAt(DateTime now) {
    final left = finishesAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  double progressAt(DateTime now) {
    final total = finishesAt.difference(startedAt).inMilliseconds;
    if (total <= 0) return 1;
    return (now.difference(startedAt).inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  List<Object?> get props => [id, techKey, toLevel, startedAt, finishesAt];
}

class NextResearchLevel extends Equatable {
  const NextResearchLevel({
    required this.level,
    required this.cost,
    required this.seconds,
    this.baseSeconds,
    required this.powerGain,
    required this.requiresHouse,
    this.missingPrereqs = const {},
  });

  factory NextResearchLevel.fromJson(Map<String, dynamic> json) =>
      NextResearchLevel(
        level: (json['level'] as num).toInt(),
        cost: _costFrom(json['cost']),
        seconds: (json['seconds'] as num).toInt(),
        baseSeconds: (json['base_seconds'] as num?)?.toInt(),
        powerGain: (json['power_gain'] as num).toInt(),
        requiresHouse: (json['requires_house'] as num).toInt(),
        missingPrereqs: _costFrom(json['missing_prereqs']),
      );

  final int level;
  final Map<String, int> cost;
  final int seconds;
  final int? baseSeconds;
  final int powerGain;
  final int requiresHouse;
  final Map<String, int> missingPrereqs;

  @override
  List<Object?> get props => [
        level,
        cost,
        seconds,
        baseSeconds,
        powerGain,
        requiresHouse,
        missingPrereqs,
      ];
}

class ResearchTech extends Equatable {
  const ResearchTech({
    required this.key,
    required this.branch,
    required this.level,
    required this.maxLevel,
    required this.houseLevel,
    required this.requires,
    required this.effects,
    required this.x,
    required this.y,
    this.next,
  });

  factory ResearchTech.fromJson(Map<String, dynamic> json) => ResearchTech(
        key: json['key'] as String,
        branch: json['branch'] as String,
        level: (json['level'] as num).toInt(),
        maxLevel: (json['max_level'] as num).toInt(),
        houseLevel: (json['house_level'] as num).toInt(),
        requires: _costFrom(json['requires']),
        effects: _doubleMapFrom(json['effects']),
        x: (json['x'] as num?)?.toInt() ?? 0,
        y: (json['y'] as num?)?.toInt() ?? 0,
        next: json['next'] == null
            ? null
            : NextResearchLevel.fromJson(json['next'] as Map<String, dynamic>),
      );

  final String key;
  final String branch;
  final int level;
  final int maxLevel;
  final int houseLevel;
  final Map<String, int> requires;
  final Map<String, double> effects;
  final int x;
  final int y;
  final NextResearchLevel? next;

  @override
  List<Object?> get props => [
        key,
        branch,
        level,
        maxLevel,
        houseLevel,
        requires,
        effects,
        x,
        y,
        next,
      ];
}

class ResearchInfo extends Equatable {
  const ResearchInfo({
    this.houseLevel = 0,
    this.queues = 1,
    this.actions = const [],
    this.techs = const [],
  });

  factory ResearchInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ResearchInfo();

    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) =>
        ((json[key] as List?) ?? const [])
            .map((e) => parse(e as Map<String, dynamic>))
            .toList();

    return ResearchInfo(
      houseLevel: (json['house_level'] as num?)?.toInt() ?? 0,
      queues: (json['queues'] as num?)?.toInt() ?? 1,
      actions: list('actions', ResearchAction.fromJson),
      techs: list('techs', ResearchTech.fromJson),
    );
  }

  final int houseLevel;
  final int queues;
  final List<ResearchAction> actions;
  final List<ResearchTech> techs;

  bool get busy => actions.length >= queues;

  List<ResearchTech> techsInBranch(String branch) =>
      techs.where((t) => t.branch == branch).toList()
        ..sort((a, b) => a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x));

  @override
  List<Object?> get props => [houseLevel, queues, actions, techs];
}

class HeroSkill extends Equatable {
  const HeroSkill({
    required this.unlockStar,
    required this.key,
    required this.stat,
    required this.value,
    required this.unlocked,
  });

  factory HeroSkill.fromJson(Map<String, dynamic> json) => HeroSkill(
        unlockStar: (json['unlock_star'] as num).toInt(),
        key: json['key'] as String,
        stat: json['stat'] as String,
        value: (json['value'] as num).toDouble(),
        unlocked: (json['unlocked'] as bool?) ?? false,
      );

  final int unlockStar;
  final String key;
  final String stat;
  final double value;
  final bool unlocked;

  @override
  List<Object?> get props => [unlockStar, key, stat, value, unlocked];
}

class HeroStats extends Equatable {
  const HeroStats({
    required this.attack,
    required this.defense,
    required this.leadership,
    required this.power,
  });

  factory HeroStats.fromJson(Map<String, dynamic> json) => HeroStats(
        attack: (json['attack'] as num).toInt(),
        defense: (json['defense'] as num).toInt(),
        leadership: (json['leadership'] as num).toInt(),
        power: (json['power'] as num).toInt(),
      );

  final int attack;
  final int defense;
  final int leadership;
  final int power;

  @override
  List<Object?> get props => [attack, defense, leadership, power];
}

class HeroInfo extends Equatable {
  const HeroInfo({
    required this.key,
    required this.rarity,
    required this.troopType,
    required this.specialty,
    required this.scope,
    required this.recruited,
    required this.level,
    required this.stars,
    required this.shards,
    required this.recruitShards,
    required this.stats,
    required this.skills,
    this.id,
    this.nextStarShards,
    this.levelUpDinar,
    this.xp = 0,
    this.xpNeeded,
  });

  factory HeroInfo.fromJson(Map<String, dynamic> json) {
    final scope = (json['scope'] as String?) ?? 'march';
    return HeroInfo(
      id: (json['id'] as num?)?.toInt(),
      key: json['key'] as String,
      rarity: json['rarity'] as String,
      troopType: (json['troop_type'] as String?) ??
          (scope == 'city' ? 'city' : 'infantry'),
      specialty: json['specialty'] as String,
      scope: scope,
      recruited: (json['recruited'] as bool?) ?? false,
      level: (json['level'] as num?)?.toInt() ?? 1,
      stars: (json['stars'] as num?)?.toInt() ?? 1,
      shards: (json['shards'] as num?)?.toInt() ?? 0,
      recruitShards: (json['recruit_shards'] as num?)?.toInt() ?? 10,
      nextStarShards: (json['next_star_shards'] as num?)?.toInt(),
      levelUpDinar: (json['level_up_dinar'] as num?)?.toInt(),
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      xpNeeded: (json['xp_needed'] as num?)?.toInt(),
      stats: HeroStats.fromJson(json['stats'] as Map<String, dynamic>),
      skills: ((json['skills'] as List?) ?? const [])
          .map((e) => HeroSkill.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final int? id;
  final String key;
  final String rarity;
  final String troopType;
  final String specialty;
  final String scope;
  final bool recruited;
  final int level;
  final int stars;
  final int shards;
  final int recruitShards;
  final int? nextStarShards;
  final int? levelUpDinar;

  /// Training xp stored on the hero (1 dinar = 1 xp) and what the next level needs.
  final int xp;
  final int? xpNeeded;
  final HeroStats stats;
  final List<HeroSkill> skills;

  @override
  List<Object?> get props => [
        key,
        rarity,
        troopType,
        specialty,
        scope,
        recruited,
        level,
        stars,
        shards,
        recruitShards,
        nextStarShards,
        levelUpDinar,
        stats,
        skills,
      ];
}

class HeroBannerInfo extends Equatable {
  const HeroBannerInfo({
    required this.key,
    required this.sealCost,
    required this.freeCooldownHours,
    required this.odds,
  });

  factory HeroBannerInfo.fromJson(Map<String, dynamic> json) => HeroBannerInfo(
        key: json['key'] as String,
        sealCost: (json['seal_cost'] as num?)?.toInt() ?? 1,
        freeCooldownHours: (json['free_cooldown_hours'] as num).toInt(),
        odds: _costFrom(json['odds']),
      );

  final String key;
  final int sealCost;
  final int freeCooldownHours;
  final Map<String, int> odds;

  @override
  List<Object?> get props => [key, sealCost, freeCooldownHours, odds];
}

class HeroRecruitInfo extends Equatable {
  const HeroRecruitInfo({
    this.advancedPity = 0,
    this.pityThreshold = 40,
    this.summonSeals = 0,
    this.universalShards = 0,
    this.legendaryUniversalWeeklyCap = 10,
    this.legendaryUniversalWeeklyUsed = 0,
    this.heroOfTheMonth = '',
    this.freeBasicAt,
    this.freeAdvancedAt,
    this.banners = const [],
  });

  factory HeroRecruitInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const HeroRecruitInfo();
    return HeroRecruitInfo(
      advancedPity: (json['advanced_pity'] as num?)?.toInt() ?? 0,
      pityThreshold: (json['pity_threshold'] as num?)?.toInt() ?? 40,
      summonSeals: (json['summon_seals'] as num?)?.toInt() ?? 0,
      universalShards: (json['universal_shards'] as num?)?.toInt() ?? 0,
      legendaryUniversalWeeklyCap:
          (json['legendary_universal_weekly_cap'] as num?)?.toInt() ?? 10,
      legendaryUniversalWeeklyUsed:
          (json['legendary_universal_weekly_used'] as num?)?.toInt() ?? 0,
      heroOfTheMonth: (json['hero_of_the_month'] as String?) ?? '',
      freeBasicAt: json['free_basic_at'] == null
          ? null
          : DateTime.parse(json['free_basic_at'] as String).toUtc(),
      freeAdvancedAt: json['free_advanced_at'] == null
          ? null
          : DateTime.parse(json['free_advanced_at'] as String).toUtc(),
      banners: ((json['banners'] as List?) ?? const [])
          .map((e) => HeroBannerInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final int advancedPity;
  final int pityThreshold;
  final int summonSeals;
  final int universalShards;
  final int legendaryUniversalWeeklyCap;
  final int legendaryUniversalWeeklyUsed;
  final String heroOfTheMonth;
  final DateTime? freeBasicAt;
  final DateTime? freeAdvancedAt;
  final List<HeroBannerInfo> banners;

  int get legendaryUniversalWeeklyRemaining =>
      (legendaryUniversalWeeklyCap - legendaryUniversalWeeklyUsed)
          .clamp(0, legendaryUniversalWeeklyCap);

  DateTime? freeReadyAt(String banner) =>
      banner == 'advanced' ? freeAdvancedAt : freeBasicAt;

  @override
  List<Object?> get props => [
        advancedPity,
        pityThreshold,
        summonSeals,
        universalShards,
        legendaryUniversalWeeklyCap,
        legendaryUniversalWeeklyUsed,
        heroOfTheMonth,
        freeBasicAt,
        freeAdvancedAt,
        banners,
      ];
}

class HeroesInfo extends Equatable {
  const HeroesInfo({
    this.hallLevel = 0,
    this.levelCap = 1,
    this.recruit = const HeroRecruitInfo(),
    this.roster = const [],
  });

  factory HeroesInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const HeroesInfo();
    return HeroesInfo(
      hallLevel: (json['hall_level'] as num?)?.toInt() ?? 0,
      levelCap: (json['level_cap'] as num?)?.toInt() ?? 1,
      recruit:
          HeroRecruitInfo.fromJson(json['recruit'] as Map<String, dynamic>?),
      roster: ((json['roster'] as List?) ?? const [])
          .map((e) => HeroInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final int hallLevel;
  final int levelCap;
  final HeroRecruitInfo recruit;
  final List<HeroInfo> roster;

  HeroInfo? byKey(String key) {
    for (final h in roster) {
      if (h.key == key) return h;
    }
    return null;
  }

  @override
  List<Object?> get props => [hallLevel, levelCap, recruit, roster];
}

class HeroPullResult extends Equatable {
  const HeroPullResult({
    required this.banner,
    required this.heroKey,
    required this.rarity,
    required this.isDuplicate,
    required this.shardsGained,
    required this.advancedPity,
  });

  factory HeroPullResult.fromJson(Map<String, dynamic> json) => HeroPullResult(
        banner: json['banner'] as String,
        heroKey: json['hero_key'] as String,
        rarity: json['rarity'] as String,
        isDuplicate: (json['is_duplicate'] as bool?) ?? false,
        shardsGained: (json['shards_gained'] as num?)?.toInt() ?? 0,
        advancedPity: (json['advanced_pity'] as num?)?.toInt() ?? 0,
      );

  final String banner;
  final String heroKey;
  final String rarity;
  final bool isDuplicate;
  final int shardsGained;
  final int advancedPity;

  @override
  List<Object?> get props =>
      [banner, heroKey, rarity, isDuplicate, shardsGained, advancedPity];
}

class SocketedGem extends Equatable {
  const SocketedGem({
    required this.socket,
    required this.gemKey,
    required this.grade,
    required this.stat,
    required this.bonus,
  });

  factory SocketedGem.fromJson(Map<String, dynamic> json) => SocketedGem(
        socket: (json['socket'] as num).toInt(),
        gemKey: json['gem_key'] as String,
        grade: (json['grade'] as num).toInt(),
        stat: (json['stat'] as String?) ?? '',
        bonus: (json['bonus'] as num?)?.toDouble() ?? 0,
      );

  final int socket;
  final String gemKey;
  final int grade;
  final String stat;
  final double bonus;

  @override
  List<Object?> get props => [socket, gemKey, grade, stat, bonus];
}

class GemStack extends Equatable {
  const GemStack({
    required this.gemKey,
    required this.grade,
    required this.quantity,
    required this.stat,
    required this.bonus,
  });

  factory GemStack.fromJson(Map<String, dynamic> json) => GemStack(
        gemKey: json['gem_key'] as String,
        grade: (json['grade'] as num).toInt(),
        quantity: (json['quantity'] as num).toInt(),
        stat: (json['stat'] as String?) ?? '',
        bonus: (json['bonus'] as num?)?.toDouble() ?? 0,
      );

  final String gemKey;
  final int grade;
  final int quantity;
  final String stat;
  final double bonus;

  @override
  List<Object?> get props => [gemKey, grade, quantity, stat, bonus];
}

class EmirLoadoutInfo extends Equatable {
  const EmirLoadoutInfo({
    required this.slotIndex,
    required this.name,
    required this.slots,
  });

  factory EmirLoadoutInfo.fromJson(Map<String, dynamic> json) =>
      EmirLoadoutInfo(
        slotIndex: (json['slot_index'] as num).toInt(),
        name: json['name'] as String,
        slots: _costFrom(json['slots']),
      );

  final int slotIndex;
  final String name;
  final Map<String, int> slots;

  @override
  List<Object?> get props => [slotIndex, name, slots];
}

class EmirSkillNode extends Equatable {
  const EmirSkillNode({
    required this.key,
    required this.stage,
    required this.level,
    required this.maxLevel,
    required this.stat,
    required this.perLevel,
  });

  factory EmirSkillNode.fromJson(Map<String, dynamic> json) => EmirSkillNode(
        key: json['key'] as String,
        stage: (json['stage'] as num).toInt(),
        level: (json['level'] as num).toInt(),
        maxLevel: (json['max_level'] as num).toInt(),
        stat: json['stat'] as String,
        perLevel: (json['per_level'] as num).toDouble(),
      );

  final String key;
  final int stage;
  final int level;
  final int maxLevel;
  final String stat;
  final double perLevel;

  @override
  List<Object?> get props => [key, stage, level, maxLevel, stat, perLevel];
}

class EmirActiveSkill extends Equatable {
  const EmirActiveSkill({
    required this.key,
    required this.stage,
    required this.cooldownHours,
    this.activeUntil,
    this.readyAt,
  });

  factory EmirActiveSkill.fromJson(Map<String, dynamic> json) =>
      EmirActiveSkill(
        key: json['key'] as String,
        stage: (json['stage'] as num).toInt(),
        cooldownHours: (json['cooldown_hours'] as num).toInt(),
        activeUntil: json['active_until'] == null
            ? null
            : DateTime.parse(json['active_until'] as String).toUtc(),
        readyAt: json['ready_at'] == null
            ? null
            : DateTime.parse(json['ready_at'] as String).toUtc(),
      );

  final String key;
  final int stage;
  final int cooldownHours;
  final DateTime? activeUntil;
  final DateTime? readyAt;

  @override
  List<Object?> get props => [key, stage, cooldownHours, activeUntil, readyAt];
}

class EmirSkillsInfo extends Equatable {
  const EmirSkillsInfo({
    this.availablePoints = 0,
    this.spentPoints = 0,
    this.resetAt,
    this.stageRequirements = const {},
    this.nodes = const [],
    this.active = const [],
  });

  factory EmirSkillsInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const EmirSkillsInfo();
    final rawReqs = json['stage_requirements'];
    final reqs = <int, int>{};
    if (rawReqs is Map) {
      rawReqs.forEach((k, v) {
        final s = int.tryParse(k.toString());
        if (s != null) reqs[s] = (v as num).toInt();
      });
    }
    return EmirSkillsInfo(
      availablePoints: (json['available_points'] as num?)?.toInt() ?? 0,
      spentPoints: (json['spent_points'] as num?)?.toInt() ?? 0,
      resetAt: json['reset_at'] == null
          ? null
          : DateTime.parse(json['reset_at'] as String).toUtc(),
      stageRequirements: reqs,
      nodes: ((json['nodes'] as List?) ?? const [])
          .map((e) => EmirSkillNode.fromJson(e as Map<String, dynamic>))
          .toList(),
      active: ((json['active'] as List?) ?? const [])
          .map((e) => EmirActiveSkill.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final int availablePoints;
  final int spentPoints;
  final DateTime? resetAt;
  final Map<int, int> stageRequirements;
  final List<EmirSkillNode> nodes;
  final List<EmirActiveSkill> active;

  int pointsBeforeStage(int stage) => nodes
      .where((n) => n.stage < stage)
      .fold(0, (sum, n) => sum + n.level);

  bool stageUnlocked(int stage) =>
      pointsBeforeStage(stage) >= (stageRequirements[stage] ?? 0);

  @override
  List<Object?> get props => [
        availablePoints,
        spentPoints,
        resetAt,
        stageRequirements,
        nodes,
        active,
      ];
}

class EmirItemInfo extends Equatable {
  const EmirItemInfo({
    required this.id,
    required this.setKey,
    required this.slotType,
    required this.quality,
    required this.stats,
    required this.power,
    this.equippedSlot,
    this.craftingLocked = false,
    this.gems = const [],
  });

  factory EmirItemInfo.fromJson(Map<String, dynamic> json) => EmirItemInfo(
        id: json['id'] as int,
        setKey: json['set_key'] as String,
        slotType: json['slot_type'] as String,
        quality: json['quality'] as String,
        equippedSlot: json['equipped_slot'] as String?,
        craftingLocked: (json['crafting_locked'] as bool?) ?? false,
        stats: _doubleMapFrom(json['stats']),
        power: (json['power'] as num?)?.toInt() ?? 0,
        gems: ((json['gems'] as List?) ?? const [])
            .map((e) => SocketedGem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int id;
  final String setKey;
  final String slotType;
  final String quality;
  final String? equippedSlot;
  final bool craftingLocked;
  final Map<String, double> stats;
  final int power;
  final List<SocketedGem> gems;

  SocketedGem? gemInSocket(int socket) {
    for (final g in gems) {
      if (g.socket == socket) return g;
    }
    return null;
  }

  @override
  List<Object?> get props => [
        id,
        setKey,
        slotType,
        quality,
        equippedSlot,
        craftingLocked,
        stats,
        power,
        gems,
      ];
}

class MaterialStack extends Equatable {
  const MaterialStack({
    required this.materialKey,
    required this.quality,
    required this.quantity,
  });

  factory MaterialStack.fromJson(Map<String, dynamic> json) => MaterialStack(
        materialKey: json['material_key'] as String,
        quality: json['quality'] as String,
        quantity: (json['quantity'] as num).toInt(),
      );

  final String materialKey;
  final String quality;
  final int quantity;

  @override
  List<Object?> get props => [materialKey, quality, quantity];
}

class EmirInfo extends Equatable {
  const EmirInfo({
    this.level = 1,
    this.maxLevel = 100,
    this.xp = 0,
    this.xpNext = 100,
    this.energy = 100,
    this.maxEnergy = 100,
    this.stamina = 100,
    this.dailyChestAt,
    this.starterChestClaimed = false,
    this.setCounts = const {},
    this.items = const [],
    this.materials = const [],
    this.gems = const [],
    this.loadoutSlots = 2,
    this.loadoutMaxSlots = 4,
    this.loadoutUnlockGold = 500,
    this.loadouts = const [],
    this.skills = const EmirSkillsInfo(),
    this.chestPreviews = const {},
  });

  factory EmirInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const EmirInfo();
    return EmirInfo(
      level: (json['level'] as num?)?.toInt() ?? 1,
      maxLevel: (json['max_level'] as num?)?.toInt() ?? 100,
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      xpNext: (json['xp_next'] as num?)?.toInt() ?? 100,
      energy: (json['energy'] as num?)?.toInt() ?? 100,
      maxEnergy: (json['max_energy'] as num?)?.toInt() ?? 100,
      stamina: (json['stamina'] as num?)?.toInt() ?? 100,
      dailyChestAt: json['daily_chest_at'] == null
          ? null
          : DateTime.parse(json['daily_chest_at'] as String).toUtc(),
      starterChestClaimed: (json['starter_chest_claimed'] as bool?) ?? false,
      setCounts: _costFrom(json['set_counts']),
      items: ((json['items'] as List?) ?? const [])
          .map((e) => EmirItemInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
      materials: ((json['materials'] as List?) ?? const [])
          .map((e) => MaterialStack.fromJson(e as Map<String, dynamic>))
          .toList(),
      gems: ((json['gems'] as List?) ?? const [])
          .map((e) => GemStack.fromJson(e as Map<String, dynamic>))
          .toList(),
      loadoutSlots: (json['loadout_slots'] as num?)?.toInt() ?? 2,
      loadoutMaxSlots: (json['loadout_max_slots'] as num?)?.toInt() ?? 4,
      loadoutUnlockGold: (json['loadout_unlock_gold'] as num?)?.toInt() ?? 500,
      loadouts: ((json['loadouts'] as List?) ?? const [])
          .map((e) => EmirLoadoutInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
      skills:
          EmirSkillsInfo.fromJson(json['skills'] as Map<String, dynamic>?),
      chestPreviews: json['chest_previews'] is Map
          ? (json['chest_previews'] as Map)
              .map((key, value) => MapEntry('$key', Reward.fromJson(value)))
          : const {},
    );
  }

  final int level;
  final int maxLevel;
  final int xp;
  final int xpNext;
  final int energy;
  final int maxEnergy;
  final int stamina;
  final DateTime? dailyChestAt;
  final bool starterChestClaimed;
  final Map<String, int> setCounts;
  final List<EmirItemInfo> items;
  final List<MaterialStack> materials;
  final List<GemStack> gems;
  final int loadoutSlots;
  final int loadoutMaxSlots;
  final int loadoutUnlockGold;
  final List<EmirLoadoutInfo> loadouts;
  final EmirSkillsInfo skills;

  /// What the `daily` and `starter` chests hold.
  final Map<String, Reward> chestPreviews;

  EmirLoadoutInfo? loadoutAt(int index) {
    for (final l in loadouts) {
      if (l.slotIndex == index) return l;
    }
    return null;
  }

  EmirItemInfo? equippedIn(String slot) {
    for (final item in items) {
      if (item.equippedSlot == slot) return item;
    }
    return null;
  }

  int materialQty(String key, String quality) {
    for (final m in materials) {
      if (m.materialKey == key && m.quality == quality) return m.quantity;
    }
    return 0;
  }

  @override
  List<Object?> get props => [
        level,
        maxLevel,
        xp,
        xpNext,
        energy,
        stamina,
        dailyChestAt,
        starterChestClaimed,
        setCounts,
        items,
        materials,
        gems,
        loadoutSlots,
        loadoutMaxSlots,
        loadoutUnlockGold,
        loadouts,
        skills,
      ];
}

class ForgeAction extends Equatable {
  const ForgeAction({
    required this.id,
    required this.setKey,
    required this.slotType,
    required this.quality,
    required this.startedAt,
    required this.finishesAt,
  });

  factory ForgeAction.fromJson(Map<String, dynamic> json) => ForgeAction(
        id: json['id'] as int,
        setKey: json['set_key'] as String,
        slotType: json['slot_type'] as String,
        quality: json['quality'] as String,
        startedAt: DateTime.parse(json['started_at'] as String).toUtc(),
        finishesAt: DateTime.parse(json['finishes_at'] as String).toUtc(),
      );

  final int id;
  final String setKey;
  final String slotType;
  final String quality;
  final DateTime startedAt;
  final DateTime finishesAt;

  Duration leftAt(DateTime now) {
    final left = finishesAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  double progressAt(DateTime now) {
    final total = finishesAt.difference(startedAt).inMilliseconds;
    if (total <= 0) return 1;
    return (now.difference(startedAt).inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  List<Object?> get props =>
      [id, setKey, slotType, quality, startedAt, finishesAt];
}

class ForgeQualityInfo extends Equatable {
  const ForgeQualityInfo({
    required this.key,
    required this.rank,
    required this.emirLevel,
    required this.enabled,
    required this.craftSeconds,
    required this.stone,
    required this.dinar,
  });

  factory ForgeQualityInfo.fromJson(Map<String, dynamic> json) =>
      ForgeQualityInfo(
        key: json['key'] as String,
        rank: (json['rank'] as num).toInt(),
        emirLevel: (json['emir_level'] as num).toInt(),
        enabled: (json['enabled'] as bool?) ?? true,
        craftSeconds: (json['craft_seconds'] as num).toInt(),
        stone: (json['stone'] as num).toInt(),
        dinar: (json['dinar'] as num).toInt(),
      );

  final String key;
  final int rank;
  final int emirLevel;
  final bool enabled;
  final int craftSeconds;
  final int stone;
  final int dinar;

  @override
  List<Object?> get props =>
      [key, rank, emirLevel, enabled, craftSeconds, stone, dinar];
}

class ForgeSetInfo extends Equatable {
  const ForgeSetInfo({
    required this.key,
    required this.enemy,
    required this.recipeMaterials,
    required this.setBonuses,
  });

  factory ForgeSetInfo.fromJson(Map<String, dynamic> json) {
    final rawBonuses = json['set_bonuses'];
    final bonuses = <int, Map<String, double>>{};
    if (rawBonuses is Map) {
      rawBonuses.forEach((k, v) {
        final threshold = int.tryParse(k.toString());
        if (threshold != null) {
          bonuses[threshold] = _doubleMapFrom(v);
        }
      });
    }

    return ForgeSetInfo(
      key: json['key'] as String,
      enemy: json['enemy'] as String,
      recipeMaterials: _costFrom(json['recipe_materials']),
      setBonuses: bonuses,
    );
  }

  final String key;
  final String enemy;
  final Map<String, int> recipeMaterials;
  final Map<int, Map<String, double>> setBonuses;

  @override
  List<Object?> get props => [key, enemy, recipeMaterials, setBonuses];
}

class ForgeInfo extends Equatable {
  const ForgeInfo({
    this.level = 0,
    this.queues = 1,
    this.mergeRatio = 4,
    this.splitRatio = 3,
    this.dismantleReturn = 0.5,
    this.gemMergeRatio = 3,
    this.actions = const [],
    this.qualities = const [],
    this.sets = const [],
  });

  factory ForgeInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ForgeInfo();
    return ForgeInfo(
      level: (json['level'] as num?)?.toInt() ?? 0,
      queues: (json['queues'] as num?)?.toInt() ?? 1,
      mergeRatio: (json['merge_ratio'] as num?)?.toInt() ?? 4,
      splitRatio: (json['split_ratio'] as num?)?.toInt() ?? 3,
      dismantleReturn: (json['dismantle_return'] as num?)?.toDouble() ?? 0.5,
      gemMergeRatio: (json['gem_merge_ratio'] as num?)?.toInt() ?? 3,
      actions: ((json['actions'] as List?) ?? const [])
          .map((e) => ForgeAction.fromJson(e as Map<String, dynamic>))
          .toList(),
      qualities: ((json['qualities'] as List?) ?? const [])
          .map((e) => ForgeQualityInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
      sets: ((json['sets'] as List?) ?? const [])
          .map((e) => ForgeSetInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final int level;
  final int queues;
  final int mergeRatio;
  final int splitRatio;

  /// Share of the materials given back when a piece is dismantled (0–1).
  final double dismantleReturn;
  final int gemMergeRatio;
  final List<ForgeAction> actions;
  final List<ForgeQualityInfo> qualities;
  final List<ForgeSetInfo> sets;

  bool get busy => actions.length >= queues;

  ForgeQualityInfo? qualityInfo(String key) {
    for (final q in qualities) {
      if (q.key == key) return q;
    }
    return null;
  }

  ForgeSetInfo? setInfo(String key) {
    for (final s in sets) {
      if (s.key == key) return s;
    }
    return null;
  }

  @override
  List<Object?> get props =>
      [level, queues, mergeRatio, splitRatio, actions, qualities, sets];
}

class MarchInfo extends Equatable {
  const MarchInfo({
    required this.id,
    required this.purpose,
    required this.status,
    this.targetCityId,
    required this.fromX,
    required this.fromY,
    required this.toX,
    required this.toY,
    this.troopsCount = 0,
    this.mainTroop,
    required this.departsAt,
    required this.arrivesAt,
    this.returnsAt,
    this.battleReportId,
    this.rallyId,
    this.rallyLaunchesAt,
    this.canRecall = false,
    this.canWithdraw = false,
  });

  factory MarchInfo.fromJson(Map<String, dynamic> json) => MarchInfo(
        id: (json['id'] as num).toInt(),
        purpose: json['purpose'] as String,
        status: json['status'] as String,
        targetCityId: (json['target_city_id'] as num?)?.toInt(),
        fromX: (json['from_x'] as num).toInt(),
        fromY: (json['from_y'] as num).toInt(),
        toX: (json['to_x'] as num).toInt(),
        toY: (json['to_y'] as num).toInt(),
        troopsCount: (json['troops_count'] as num?)?.toInt() ?? 0,
        mainTroop: _mainTroop(json['troops']),
        departsAt: DateTime.parse(json['departs_at'] as String).toUtc(),
        arrivesAt: DateTime.parse(json['arrives_at'] as String).toUtc(),
        returnsAt: json['returns_at'] == null
            ? null
            : DateTime.parse(json['returns_at'] as String).toUtc(),
        battleReportId: (json['battle_report_id'] as num?)?.toInt(),
        rallyId: (json['rally_id'] as num?)?.toInt(),
        rallyLaunchesAt: json['rally_launches_at'] == null
            ? null
            : DateTime.parse(json['rally_launches_at'] as String).toUtc(),
        canRecall: (json['can_recall'] as bool?) ?? false,
        canWithdraw: (json['can_withdraw'] as bool?) ?? false,
      );

  /// The troop type with the most soldiers, or null when the server does not list them.
  static String? _mainTroop(Object? stacks) {
    if (stacks is! List) return null;
    final byType = <String, int>{};
    for (final stack in stacks.whereType<Map>()) {
      final type = '${stack['type']}';
      byType[type] =
          (byType[type] ?? 0) + ((stack['count'] as num?)?.toInt() ?? 0);
    }
    return byType.entries.fold<MapEntry<String, int>?>(
      null,
      (best, e) => e.value > (best?.value ?? 0) ? e : best,
    )?.key;
  }

  final int id;
  final String purpose;
  final String status;
  final int? targetCityId;
  final int fromX;
  final int fromY;
  final int toX;
  final int toY;
  final int troopsCount;
  final String? mainTroop;
  final DateTime departsAt;
  final DateTime arrivesAt;
  final DateTime? returnsAt;
  final int? battleReportId;
  final int? rallyId;

  /// When the rally sets off, sent while this march waits at the leader's city.
  final DateTime? rallyLaunchesAt;
  final bool canRecall;
  final bool canWithdraw;

  bool get isGarrisoned => status == 'garrisoned';
  bool get isRallyWaiting => status == 'rally_waiting';

  DateTime get nextMilestone {
    if (status == 'returning' && returnsAt != null) return returnsAt!;
    if (isRallyWaiting && rallyLaunchesAt != null) return rallyLaunchesAt!;
    return arrivesAt;
  }

  Duration leftAt(DateTime now) {
    if (isGarrisoned) return Duration.zero;
    final left = nextMilestone.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  bool isDueAt(DateTime now) => !isGarrisoned && !nextMilestone.isAfter(now);

  @override
  List<Object?> get props => [
        id,
        purpose,
        status,
        targetCityId,
        fromX,
        fromY,
        toX,
        toY,
        troopsCount,
        mainTroop,
        departsAt,
        arrivesAt,
        returnsAt,
        battleReportId,
        canRecall,
        canWithdraw,
      ];
}

class MarchPreview extends Equatable {
  const MarchPreview({
    required this.travelSeconds,
    required this.load,
    required this.slotsUsed,
    required this.slotsMax,
    this.yourPower,
    this.recommendedPower,
    this.difficulty,
  });

  factory MarchPreview.fromJson(Map<String, dynamic> json) {
    final slots = (json['slots'] as Map<String, dynamic>?) ?? const {};
    return MarchPreview(
      travelSeconds: (json['travel_seconds'] as num?)?.toInt() ?? 0,
      load: (json['load'] as num?)?.toInt() ?? 0,
      slotsUsed: (slots['used'] as num?)?.toInt() ?? 0,
      slotsMax: (slots['max'] as num?)?.toInt() ?? 1,
      yourPower: (json['your_power'] as num?)?.toInt(),
      recommendedPower: (json['recommended_power'] as num?)?.toInt(),
      difficulty: json['difficulty'] as String?,
    );
  }

  final int travelSeconds;
  final int load;
  final int slotsUsed;
  final int slotsMax;
  final int? yourPower;
  final int? recommendedPower;
  final String? difficulty;

  @override
  List<Object?> get props => [
        travelSeconds,
        load,
        slotsUsed,
        slotsMax,
        yourPower,
        recommendedPower,
        difficulty,
      ];
}

class MapSearchResult extends Equatable {
  const MapSearchResult({
    required this.x,
    required this.y,
    required this.level,
    required this.subtype,
    this.remaining,
  });

  factory MapSearchResult.fromJson(Map<String, dynamic> json) =>
      MapSearchResult(
        x: (json['x'] as num).toInt(),
        y: (json['y'] as num).toInt(),
        level: (json['level'] as num).toInt(),
        subtype: (json['subtype'] as String?) ?? '',
        remaining: (json['remaining'] as num?)?.toInt(),
      );

  final int x;
  final int y;
  final int level;
  final String subtype;
  final int? remaining;

  @override
  List<Object?> get props => [x, y, level, subtype, remaining];
}

class MapFavoriteItem extends Equatable {
  const MapFavoriteItem({
    required this.id,
    required this.x,
    required this.y,
    this.label,
  });

  factory MapFavoriteItem.fromJson(Map<String, dynamic> json) =>
      MapFavoriteItem(
        id: (json['id'] as num).toInt(),
        x: (json['x'] as num).toInt(),
        y: (json['y'] as num).toInt(),
        label: json['label'] as String?,
      );

  final int id;
  final int x;
  final int y;
  final String? label;

  @override
  List<Object?> get props => [id, x, y, label];
}

class BagItem extends Equatable {
  const BagItem({
    required this.itemKey,
    required this.category,
    required this.nameAr,
    required this.nameEn,
    required this.quantity,
    this.minutes,
    this.resources = const {},
    this.hours,
    this.shieldTier,
  });

  factory BagItem.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] as Map?) ?? const {};
    final rawRes = (json['resources'] as Map?) ?? const {};
    return BagItem(
      itemKey: json['item_key'] as String,
      category: json['category'] as String,
      nameAr: (name['ar'] as String?) ?? (json['item_key'] as String),
      nameEn: (name['en'] as String?) ?? (json['item_key'] as String),
      quantity: (json['quantity'] as num).toInt(),
      minutes: (json['minutes'] as num?)?.toInt(),
      resources: {
        for (final e in rawRes.entries)
          e.key.toString(): (e.value as num).toInt(),
      },
      hours: (json['hours'] as num?)?.toInt(),
      shieldTier: json['shield_tier'] as String?,
    );
  }

  final String itemKey;
  final String category;
  final String nameAr;
  final String nameEn;
  final int quantity;
  final int? minutes;
  final Map<String, int> resources;
  final int? hours;
  final String? shieldTier;

  String localizedName(String languageCode) =>
      languageCode == 'en' ? nameEn : nameAr;

  @override
  List<Object?> get props => [
        itemKey,
        category,
        nameAr,
        nameEn,
        quantity,
        minutes,
        resources,
        hours,
        shieldTier,
      ];
}

class RankingEntry extends Equatable {
  const RankingEntry({
    required this.rank,
    required this.id,
    required this.name,
    required this.power,
    this.tag,
    this.palaceLevel,
    this.membersCount,
    this.isMine = false,
  });

  factory RankingEntry.fromJson(Map<String, dynamic> json) => RankingEntry(
        rank: (json['rank'] as num).toInt(),
        id: ((json['city_id'] ?? json['alliance_id']) as num).toInt(),
        name: (json['name'] as String?) ?? '',
        power: (json['power'] as num).toInt(),
        tag: json['tag'] as String?,
        palaceLevel: (json['palace_level'] as num?)?.toInt(),
        membersCount: (json['members_count'] as num?)?.toInt(),
        isMine: (json['is_me'] as bool?) ?? (json['is_mine'] as bool?) ?? false,
      );

  final int rank;
  final int id;
  final String name;
  final int power;
  final String? tag;
  final int? palaceLevel;
  final int? membersCount;
  final bool isMine;

  @override
  List<Object?> get props => [
        rank,
        id,
        name,
        power,
        tag,
        palaceLevel,
        membersCount,
        isMine,
      ];
}

class RankingBoard extends Equatable {
  const RankingBoard({
    required this.type,
    required this.limit,
    required this.entries,
    this.myEntry,
  });

  factory RankingBoard.fromJson(Map<String, dynamic> json) => RankingBoard(
        type: (json['type'] as String?) ?? 'cities',
        limit: (json['limit'] as num?)?.toInt() ?? 100,
        entries: ((json['entries'] as List?) ?? const [])
            .map((e) => RankingEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        myEntry: json['my_entry'] == null
            ? null
            : RankingEntry.fromJson(json['my_entry'] as Map<String, dynamic>),
      );

  final String type;
  final int limit;
  final List<RankingEntry> entries;
  final RankingEntry? myEntry;

  bool get myEntryInList =>
      myEntry != null && entries.any((e) => e.id == myEntry!.id);

  @override
  List<Object?> get props => [type, limit, entries, myEntry];
}

class ArmyPresetTroop extends Equatable {
  const ArmyPresetTroop({
    required this.type,
    required this.tier,
    required this.count,
  });

  factory ArmyPresetTroop.fromJson(Map<String, dynamic> json) =>
      ArmyPresetTroop(
        type: json['type'] as String,
        tier: (json['tier'] as num).toInt(),
        count: (json['count'] as num).toInt(),
      );

  final String type;
  final int tier;
  final int count;

  Map<String, dynamic> toJson() => {
        'type': type,
        'tier': tier,
        'count': count,
      };

  @override
  List<Object?> get props => [type, tier, count];
}

class ArmyPreset extends Equatable {
  const ArmyPreset({
    required this.slot,
    this.name,
    this.troops = const [],
  });

  factory ArmyPreset.fromJson(Map<String, dynamic> json) => ArmyPreset(
        slot: (json['slot'] as num).toInt(),
        name: json['name'] as String?,
        troops: ((json['troops'] as List?) ?? const [])
            .map((e) => ArmyPresetTroop.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int slot;
  final String? name;
  final List<ArmyPresetTroop> troops;

  bool get isEmpty => troops.isEmpty;

  @override
  List<Object?> get props => [slot, name, troops];
}

class AllianceSummary extends Equatable {
  const AllianceSummary({
    required this.id,
    required this.name,
    required this.tag,
    required this.emblem,
    required this.rank,
    required this.honorPoints,
  });

  factory AllianceSummary.fromJson(Map<String, dynamic> json) =>
      AllianceSummary(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        tag: json['tag'] as String,
        emblem: (json['emblem'] as String?) ?? 'crescent',
        rank: (json['rank'] as num?)?.toInt() ?? 1,
        honorPoints: (json['honor_points'] as num?)?.toInt() ?? 0,
      );

  final int id;
  final String name;
  final String tag;
  final String emblem;
  final int rank;
  final int honorPoints;

  @override
  List<Object?> get props => [id, name, tag, emblem, rank, honorPoints];
}

/// One kind of shield: how long it lasts, its gold price and how many are in the bag.
class ShieldTier extends Equatable {
  const ShieldTier({
    required this.key,
    required this.hours,
    required this.gold,
    this.owned = 0,
  });

  factory ShieldTier.fromJson(Map<String, dynamic> json) => ShieldTier(
        key: json['key'] as String,
        hours: (json['hours'] as num).toInt(),
        gold: (json['gold'] as num).toInt(),
        owned: (json['owned'] as num?)?.toInt() ?? 0,
      );

  final String key;
  final int hours;
  final int gold;
  final int owned;

  @override
  List<Object?> get props => [key, hours, gold, owned];
}

class ShieldInfo extends Equatable {
  const ShieldInfo({this.purchaseReadyAt, this.tiers = const []});

  factory ShieldInfo.fromJson(Map<String, dynamic>? json) => ShieldInfo(
        purchaseReadyAt: json?['purchase_ready_at'] == null
            ? null
            : DateTime.parse(json!['purchase_ready_at'] as String).toUtc(),
        tiers: [
          for (final t in (json?['tiers'] as List?) ?? const [])
            ShieldTier.fromJson(t as Map<String, dynamic>),
        ],
      );

  /// When gold can buy the next shield; null = now.
  final DateTime? purchaseReadyAt;
  final List<ShieldTier> tiers;

  @override
  List<Object?> get props => [purchaseReadyAt, tiers];
}

class City extends Equatable {
  const City({
    required this.id,
    required this.name,
    required this.x,
    required this.y,
    required this.palaceLevel,
    required this.power,
    required this.kingdomName,
    required this.resources,
    required this.buildings,
    required this.serverTime,
    this.hungry = false,
    this.shieldUntil,
    this.shield = const ShieldInfo(),
    this.actions = const [],
    this.plots = const [],
    this.catalog = const [],
    this.gold = 0,
    this.troops = const [],
    this.army = const ArmyInfo(),
    this.research = const ResearchInfo(),
    this.bonuses = const {},
    this.heroes = const HeroesInfo(),
    this.emir = const EmirInfo(),
    this.forge = const ForgeInfo(),
    this.marches = const [],
    this.maxMarches = 1,
    this.incomingAttacks = const [],
    this.alliance,
    this.tutorial,
    this.warehouse,
    this.badges = const {},
    this.rules = const GameRules(),
  });

  factory City.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) =>
        ((json[key] as List?) ?? const [])
            .map((e) => parse(e as Map<String, dynamic>))
            .toList();

    return City(
      id: json['id'] as int,
      name: json['name'] as String,
      x: json['x'] as int,
      y: json['y'] as int,
      palaceLevel: json['palace_level'] as int,
      power: (json['power'] as num).toInt(),
      hungry: (json['hungry'] as bool?) ?? false,
      shieldUntil: json['shield_until'] == null
          ? null
          : DateTime.parse(json['shield_until'] as String).toUtc(),
      shield: ShieldInfo.fromJson(json['shield'] as Map<String, dynamic>?),
      kingdomName: (json['kingdom'] as Map<String, dynamic>)['name'] as String,
      resources: list('resources', ResourceStock.fromJson),
      warehouse: json['warehouse'] is Map<String, dynamic>
          ? WarehouseInfo.fromJson(json['warehouse'] as Map<String, dynamic>)
          : null,
      buildings: list('buildings', BuildingInfo.fromJson),
      actions: list('actions', BuildAction.fromJson),
      plots: list('plots', PlotInfo.fromJson),
      catalog: list('catalog', CatalogEntry.fromJson),
      gold: (json['gold'] as num?)?.toInt() ?? 0,
      troops: list('troops', TroopStack.fromJson),
      army: ArmyInfo.fromJson(json['army'] as Map<String, dynamic>?),
      research: ResearchInfo.fromJson(json['research'] as Map<String, dynamic>?),
      bonuses: _doubleMapFrom(json['bonuses']),
      heroes: HeroesInfo.fromJson(json['heroes'] as Map<String, dynamic>?),
      emir: EmirInfo.fromJson(json['emir'] as Map<String, dynamic>?),
      forge: ForgeInfo.fromJson(json['forge'] as Map<String, dynamic>?),
      marches: list('marches', MarchInfo.fromJson),
      maxMarches: (json['max_marches'] as num?)?.toInt() ?? 1,
      incomingAttacks: list('incoming_attacks', IncomingAttackInfo.fromJson),
      alliance: json['alliance'] is Map<String, dynamic>
          ? AllianceSummary.fromJson(json['alliance'] as Map<String, dynamic>)
          : null,
      tutorial: json['tutorial'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['tutorial'] as Map)
          : null,
      badges: {
        ..._costFrom(json['badges']),
        // Sent beside the badges map: private messages waiting to be read.
        if (json['social_unread'] case final num unread)
          'social_unread': unread.toInt(),
      },
      rules: GameRules.fromJson(json['rules'] as Map<String, dynamic>?),
      serverTime: DateTime.parse(json['server_time'] as String),
    );
  }

  final int id;
  final String name;
  final int x;
  final int y;
  final int palaceLevel;
  final int power;
  final bool hungry;
  final DateTime? shieldUntil;
  final ShieldInfo shield;
  final String kingdomName;
  final List<ResourceStock> resources;
  final WarehouseInfo? warehouse;
  final List<BuildingInfo> buildings;
  final List<BuildAction> actions;
  final List<PlotInfo> plots;
  final List<CatalogEntry> catalog;
  final int gold;
  final List<TroopStack> troops;
  final ArmyInfo army;
  final ResearchInfo research;
  final Map<String, double> bonuses;
  final HeroesInfo heroes;
  final EmirInfo emir;
  final ForgeInfo forge;
  final List<MarchInfo> marches;
  final int maxMarches;
  final List<IncomingAttackInfo> incomingAttacks;
  final AllianceSummary? alliance;
  final Map<String, dynamic>? tutorial;

  /// Claims waiting on the server, by kind (`sign_in`, `daily_chests`, `race`…).
  final Map<String, int> badges;

  final GameRules rules;

  /// When the server computed `resources`.
  final DateTime serverTime;

  /// Free starter speed-ups that can finish a timer with [left] to go: 0 when the timer
  /// is free to finish anyway, too long, or none are left.
  int starterSpeedupsFor(Duration left) {
    final max = (tutorial?['free_speedups_max_seconds'] as num?)?.toInt() ?? 0;
    return rules.speedupPrice(left) > 0 && left <= Duration(seconds: max)
        ? (tutorial?['free_speedups_remaining'] as num?)?.toInt() ?? 0
        : 0;
  }

  bool hasShieldAt(DateTime now) =>
      shieldUntil != null && shieldUntil!.isAfter(now);

  int get totalTroops => troops.fold(0, (sum, t) => sum + t.count);

  int get totalWounded => troops.fold(0, (sum, t) => sum + t.wounded);

  int troopCount(String type, int tier) {
    for (final t in troops) {
      if (t.type == type && t.tier == tier) return t.count;
    }
    return 0;
  }

  int woundedCount(String type, int tier) {
    for (final t in troops) {
      if (t.type == type && t.tier == tier) return t.wounded;
    }
    return 0;
  }

  static const List<String> campBuildingTypes = [
    'infantry_camp',
    'archery_camp',
    'cavalry_camp',
    'siege_workshop',
  ];

  static String campTypeForTroop(String troopType) => switch (troopType) {
        'archer' => 'archery_camp',
        'cavalry' => 'cavalry_camp',
        'siege' => 'siege_workshop',
        _ => 'infantry_camp',
      };

  static String? troopTypeForCamp(String campType) => switch (campType) {
        'infantry_camp' || 'barracks' => 'infantry',
        'archery_camp' => 'archer',
        'cavalry_camp' => 'cavalry',
        'siege_workshop' => 'siege',
        _ => null,
      };

  static bool isCampBuilding(String type) => troopTypeForCamp(type) != null;

  bool hasDueTimer(DateTime now) =>
      actions.any((a) => !a.finishesAt.isAfter(now)) ||
      army.trainActions.any((a) => !a.finishesAt.isAfter(now)) ||
      army.upgradeActions.any((a) => !a.finishesAt.isAfter(now)) ||
      army.healActions.any((a) => !a.finishesAt.isAfter(now)) ||
      research.actions.any((a) => !a.finishesAt.isAfter(now)) ||
      forge.actions.any((a) => !a.finishesAt.isAfter(now)) ||
      marches.any((m) => m.isDueAt(now)) ||
      incomingAttacks.any(
        (a) => a.countdownTarget != null && !a.countdownTarget!.isAfter(now),
      );

  BuildingInfo? buildingOfType(String type) {
    for (final b in buildings) {
      if (b.type == type && b.plot == null) return b;
    }
    if (type == 'infantry_camp') {
      for (final b in buildings) {
        if (b.type == 'barracks' && b.plot == null) return b;
      }
    } else if (type == 'barracks') {
      for (final b in buildings) {
        if (b.type == 'infantry_camp' && b.plot == null) return b;
      }
    }
    return null;
  }

  BuildingInfo? buildingOnPlot(int plot) {
    for (final b in buildings) {
      if (b.plot == plot) return b;
    }
    return null;
  }

  BuildAction? actionFor(int buildingId) {
    for (final a in actions) {
      if (a.buildingId == buildingId) return a;
    }
    return null;
  }

  CatalogEntry? entry(String type) {
    for (final e in catalog) {
      if (e.type == type) return e;
    }
    return null;
  }

  bool get builderBusy => actions.length >= rules.builderQueues;

  @override
  List<Object?> get props => [
        id,
        name,
        x,
        y,
        palaceLevel,
        power,
        hungry,
        kingdomName,
        resources,
        warehouse,
        buildings,
        actions,
        plots,
        catalog,
        gold,
        troops,
        army,
        research,
        bonuses,
        heroes,
        emir,
        forge,
        marches,
        maxMarches,
        incomingAttacks,
        alliance,
        tutorial,
        badges,
        shieldUntil,
        shield,
        rules,
        serverTime,
      ];
}


