import 'package:equatable/equatable.dart';

enum RewardKind {
  resource,
  gold,
  material,
  gem,

  /// A number of random materials / gems (previews, before they are rolled).
  anyMaterial,
  anyGem,
  universalShards,
  summonSeals,
  vipPoints,

  /// A usable item in the bag, e.g. a shield (`shield_8h`).
  item,
  title,
}

/// One line of a reward: "500 wheat", "3 blue hilts"…
class RewardLine extends Equatable {
  const RewardLine(this.kind, this.amount, {this.key = '', this.tier = ''});

  final RewardKind kind;
  final int amount;

  /// Resource, material, gem or title key.
  final String key;

  /// Material quality, or gem grade.
  final String tier;

  @override
  List<Object?> get props => [kind, amount, key, tier];
}

/// What a claim gave, or what a chest holds.
class Reward extends Equatable {
  const Reward(this.lines);

  static const empty = Reward([]);

  /// Reads every shape the server uses: granted lists, preview counts, and the tutorial's flat map.
  factory Reward.fromJson(Object? json) {
    if (json is! Map) return empty;
    final lines = <RewardLine>[];

    void addResources(Map map) {
      for (final type in const ['wheat', 'wood', 'stone', 'dinar', 'iron']) {
        final amount = _int(map[type]);
        if (amount > 0) {
          lines.add(RewardLine(RewardKind.resource, amount, key: type));
        }
      }
    }

    final resources = json['resources'];
    if (resources is Map) addResources(resources);
    addResources(json);

    void count(Object? value, RewardKind kind) {
      final amount = _int(value);
      if (amount > 0) lines.add(RewardLine(kind, amount));
    }

    count(json['gold'] ?? json['gold_granted'], RewardKind.gold);

    final materials = json['materials'];
    if (materials is List) {
      _merge(lines, materials, RewardKind.material, 'material_key', 'quality');
    } else {
      count(materials, RewardKind.anyMaterial);
    }

    final gems = json['gems'];
    if (gems is List) {
      _merge(lines, gems, RewardKind.gem, 'gem_key', 'grade');
    } else {
      count(gems, RewardKind.anyGem);
    }

    count(json['universal_shards'], RewardKind.universalShards);
    count(json['summon_seals'], RewardKind.summonSeals);
    count(json['points_gained'] ?? json['vip_points_granted'],
        RewardKind.vipPoints);

    final items = json['items'];
    if (items is Map) {
      for (final e in items.entries) {
        final amount = _int(e.value);
        if (amount > 0) {
          lines.add(RewardLine(RewardKind.item, amount, key: '${e.key}'));
        }
      }
    }

    final title = json['title_unlocked'];
    if (title is String && title.isNotEmpty) {
      lines.add(RewardLine(RewardKind.title, 1, key: title));
    }

    return Reward(lines);
  }

  final List<RewardLine> lines;

  bool get isEmpty => lines.isEmpty;
  bool get isNotEmpty => lines.isNotEmpty;

  /// Both rewards in one window, same things added up.
  Reward operator +(Reward other) {
    final merged = [...lines];
    for (final line in other.lines) {
      final at = merged.indexWhere((l) =>
          l.kind == line.kind && l.key == line.key && l.tier == line.tier);
      if (at < 0) {
        merged.add(line);
      } else {
        merged[at] = RewardLine(line.kind, merged[at].amount + line.amount,
            key: line.key, tier: line.tier);
      }
    }
    return Reward(merged);
  }

  static void _merge(List<RewardLine> lines, List items, RewardKind kind,
      String keyField, String tierField) {
    final totals = <(String, String), int>{};
    for (final item in items) {
      if (item is! Map) continue;
      final id = ('${item[keyField]}', '${item[tierField]}');
      final quantity = _int(item['quantity'] ?? 1);
      totals[id] = (totals[id] ?? 0) + quantity;
    }
    for (final e in totals.entries) {
      if (e.value > 0) {
        lines.add(RewardLine(kind, e.value, key: e.key.$1, tier: e.key.$2));
      }
    }
  }

  static int _int(Object? value) => value is num ? value.toInt() : 0;

  @override
  List<Object?> get props => [lines];
}
