import 'package:equatable/equatable.dart';

/// What everyone in the kingdom may know about a player. No troops, resources or shield.
class PlayerProfile extends Equatable {
  const PlayerProfile({
    required this.cityId,
    required this.name,
    required this.x,
    required this.y,
    required this.palaceLevel,
    required this.power,
    required this.emirLevel,
    this.titleKey,
    this.allianceName,
    this.allianceTag,
    this.allianceRank,
    this.isMine = false,
    this.isBlocked = false,
  });

  factory PlayerProfile.fromJson(Map<String, dynamic> json) {
    int number(String key, [int fallback = 0]) =>
        (json[key] as num?)?.toInt() ?? fallback;
    final alliance = json['alliance'] as Map<String, dynamic>?;
    return PlayerProfile(
      cityId: number('city_id'),
      name: (json['name'] as String?) ?? '',
      x: number('x'),
      y: number('y'),
      palaceLevel: number('palace_level', 1),
      power: number('power'),
      emirLevel: number('emir_level', 1),
      titleKey: json['title_key'] as String?,
      allianceName: alliance?['name'] as String?,
      allianceTag: alliance?['tag'] as String?,
      allianceRank: (alliance?['rank'] as num?)?.toInt(),
      isMine: json['is_mine'] == true,
      isBlocked: json['is_blocked'] == true,
    );
  }

  final int cityId;
  final String name;
  final int x;
  final int y;
  final int palaceLevel;
  final int power;
  final int emirLevel;
  final String? titleKey;
  final String? allianceName;
  final String? allianceTag;
  final int? allianceRank;
  final bool isMine;
  final bool isBlocked;

  @override
  List<Object?> get props => [
        cityId,
        name,
        x,
        y,
        palaceLevel,
        power,
        emirLevel,
        titleKey,
        allianceName,
        allianceTag,
        allianceRank,
        isMine,
        isBlocked,
      ];
}
