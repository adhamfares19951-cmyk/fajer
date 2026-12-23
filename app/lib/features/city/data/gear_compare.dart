import 'city.dart';

/// "accessory_2" is a place on the body; the piece itself is just an "accessory".
String slotTypeOf(String slot) =>
    slot.startsWith('accessory') ? 'accessory' : slot;

const equipmentSlots = [
  'head',
  'chest',
  'weapon',
  'gloves',
  'boots',
  'accessory_1',
  'accessory_2',
  'accessory_3',
];

/// Stat by stat, what changes when [item] replaces [worn] (null = empty place).
/// Gems are left out: taking them off is free, so they follow the player and not the piece.
Map<String, double> statChange(EmirItemInfo item, EmirItemInfo? worn) {
  final change = <String, double>{};
  for (final key in {...item.stats.keys, ...?worn?.stats.keys}) {
    final diff = (item.stats[key] ?? 0) - (worn?.stats[key] ?? 0);
    if (diff.abs() > 0.00005) change[key] = diff;
  }
  return change;
}

/// Finds pieces in the bag that are a clear step up: higher quality than what is worn.
/// Two pieces of the same quality only trade one stat for another, so neither is "better".
class GearAdvisor {
  const GearAdvisor(this.city);

  final City city;

  int _rank(EmirItemInfo? item) =>
      item == null ? 0 : (city.forge.qualityInfo(item.quality)?.rank ?? 0);

  bool canWear(EmirItemInfo item) {
    if (item.equippedSlot != null || item.craftingLocked) return false;
    final quality = city.forge.qualityInfo(item.quality);
    return quality != null && quality.emirLevel <= city.emir.level;
  }

  bool isBetterThan(EmirItemInfo item, EmirItemInfo? worn) =>
      canWear(item) && _rank(item) > _rank(worn);

  /// The bag holds something better for this place.
  bool hasBetterFor(String slot) {
    final worn = city.emir.equippedIn(slot);
    return city.emir.items.any(
        (i) => i.slotType == slotTypeOf(slot) && isBetterThan(i, worn));
  }

  /// The worn piece [item] would replace: an empty place first, else the weakest one.
  EmirItemInfo? wornCounterpart(EmirItemInfo item) {
    EmirItemInfo? weakest;
    for (final slot in equipmentSlots) {
      if (slotTypeOf(slot) != item.slotType) continue;
      final worn = city.emir.equippedIn(slot);
      if (worn == null) return null;
      if (weakest == null || _rank(worn) < _rank(weakest)) weakest = worn;
    }
    return weakest;
  }

  bool isUpgrade(EmirItemInfo item) =>
      isBetterThan(item, wornCounterpart(item));

  /// How many places could be filled with something better right now.
  int get betterCount => equipmentSlots.where(hasBetterFor).length;
}
