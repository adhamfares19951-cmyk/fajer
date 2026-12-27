import '../../city/data/city.dart';

/// Lowers every chosen count (`type:tier` keys) to what the city really has.
/// Returns whether anything changed.
bool clampTroopSelection(Map<String, int> selected, City city) {
  final available = {
    for (final t in city.troops) '${t.type}:${t.tier}': t.count,
  };
  var changed = false;
  for (final key in selected.keys.toList()) {
    final max = available[key] ?? 0;
    if (selected[key]! > max) {
      selected[key] = max;
      changed = true;
    }
  }
  return changed;
}
