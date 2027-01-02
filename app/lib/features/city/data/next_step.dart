import 'package:equatable/equatable.dart';

/// One "what do I do now?" line from GET /city/next-steps (night 3, stage 5).
///
/// The server sends the kind and its numbers; the app writes the sentence in the
/// player's language and opens the matching [CityDestination].
class NextStep extends Equatable {
  const NextStep({
    required this.kind,
    required this.place,
    this.key,
    this.params = const {},
  });

  factory NextStep.fromJson(Map<String, dynamic> json) {
    final go = (json['go'] as Map?) ?? const {};
    return NextStep(
      kind: (json['kind'] as String?) ?? '',
      place: (go['place'] as String?) ?? 'upgradeAny',
      key: go['key'] as String?,
      params: Map<String, dynamic>.from((json['params'] as Map?) ?? const {}),
    );
  }

  final String kind;

  /// A CityPlace name: building, builder, research, train, heal, heroes, quests, tutorial...
  final String place;

  /// Building type for [place] == 'building', or the tutorial step for 'tutorial'.
  final String? key;

  final Map<String, dynamic> params;

  int get count => (params['count'] as num?)?.toInt() ?? 0;

  int get level =>
      (params['to_level'] as num?)?.toInt() ??
      (params['need_level'] as num?)?.toInt() ??
      0;

  String? get buildingType => params['building_type'] as String?;

  bool get forPalace => (params['for_palace'] as bool?) ?? false;

  @override
  List<Object?> get props => [kind, place, key, params];
}
