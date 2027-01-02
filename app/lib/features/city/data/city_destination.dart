import 'package:equatable/equatable.dart';

import 'city.dart';

enum CityPlace {
  building,
  builder,
  upgradeAny,
  army,
  train,
  heal,
  research,
  heroes,
  forge,
  inventory,
  map,
  alliance,
  quests,
  tutorial,
}

/// Where a "Go" button leads. The city page knows how to open each one.
class CityDestination extends Equatable {
  const CityDestination(this.place, {this.key = ''});

  /// The sheet of one building (or the place where it can be built).
  const CityDestination.building(String type)
      : this(CityPlace.building, key: type);

  final CityPlace place;

  /// Building type for [CityPlace.building].
  final String key;

  static const builder = CityDestination(CityPlace.builder);
  static const upgradeAny = CityDestination(CityPlace.upgradeAny);
  static const army = CityDestination(CityPlace.army);
  static const train = CityDestination(CityPlace.train);
  static const heal = CityDestination(CityPlace.heal);
  static const research = CityDestination(CityPlace.research);
  static const heroes = CityDestination(CityPlace.heroes);
  static const forge = CityDestination(CityPlace.forge);
  static const inventory = CityDestination(CityPlace.inventory);
  static const map = CityDestination(CityPlace.map);
  static const alliance = CityDestination(CityPlace.alliance);
  static const quests = CityDestination(CityPlace.quests);

  /// Claims the current step of the opening guide.
  const CityDestination.tutorial(String stepKey)
      : this(CityPlace.tutorial, key: stepKey);

  /// Where a daily quest is done, or null when there is nothing to open.
  static CityDestination? forQuest(String quest) => switch (quest) {
        'upgrade_building' => upgradeAny,
        'train_troops' => train,
        'start_research' => research,
        'alliance_action' => alliance,
        'map_march' => map,
        _ => null,
      };

  @override
  List<Object?> get props => [place, key];
}

/// A spot of the city drawing: a building type inside the wall, or a resource plot.
typedef CitySpot = ({String type, int? plot});

/// Finds the spot for [type]: an existing building, else an empty open plot for farms and the like.
CitySpot spotFor(City city, String type) {
  final onPlot = const ['farm', 'sawmill', 'quarry', 'iron_mine'].contains(type);
  if (!onPlot) return (type: type, plot: null);

  final standing =
      city.buildings.where((b) => b.type == type && b.plot != null).toList()
        ..sort((a, b) => a.level.compareTo(b.level));
  if (standing.isNotEmpty) return (type: type, plot: standing.first.plot);

  for (final plot in city.plots) {
    final allowed = type == 'iron_mine'
        ? plot.onlyType == 'iron_mine'
        : plot.onlyType == null;
    if (allowed &&
        plot.buildingId == null &&
        plot.opensAtPalace <= city.palaceLevel) {
      return (type: type, plot: plot.plot);
    }
  }
  // Every plot is taken or locked: the palace is what opens new ones.
  return (type: 'palace', plot: null);
}

/// First building that can be upgraded right now, else the palace.
CitySpot upgradeSpot(City city, bool Function(Map<String, int>) canAfford) {
  if (!city.builderBusy) {
    for (final b in city.buildings) {
      final next = b.next;
      if (b.level > 0 &&
          next != null &&
          next.requiresPalace == null &&
          city.actionFor(b.id) == null &&
          canAfford(next.cost)) {
        return (type: b.type, plot: b.plot);
      }
    }
  }
  return (type: 'palace', plot: null);
}
