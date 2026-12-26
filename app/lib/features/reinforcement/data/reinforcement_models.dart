import 'package:equatable/equatable.dart';

/// A single troop stack carried by an ally reinforcement march.
class ReinforcementTroopStack extends Equatable {
  const ReinforcementTroopStack({
    required this.type,
    required this.tier,
    required this.count,
    this.wounded = 0,
  });

  factory ReinforcementTroopStack.fromJson(Map<String, dynamic> json) =>
      ReinforcementTroopStack(
        type: (json['type'] as String?) ?? 'infantry',
        tier: (json['tier'] as num?)?.toInt() ?? 1,
        count: (json['count'] as num?)?.toInt() ?? 0,
        wounded: (json['wounded'] as num?)?.toInt() ?? 0,
      );

  final String type;
  final int tier;
  final int count;
  final int wounded;

  @override
  List<Object?> get props => [type, tier, count, wounded];
}

/// One incoming, garrisoned, or outgoing ally reinforcement march.
class ReinforcementMarch extends Equatable {
  const ReinforcementMarch({
    required this.id,
    required this.direction,
    required this.status,
    required this.fromCityId,
    this.fromCityName,
    this.targetCityId,
    this.targetCityName,
    required this.fromX,
    required this.fromY,
    required this.toX,
    required this.toY,
    required this.troopsCount,
    required this.woundedCount,
    required this.troops,
    required this.departsAt,
    required this.arrivesAt,
    this.returnsAt,
  });

  factory ReinforcementMarch.fromJson(Map<String, dynamic> json) =>
      ReinforcementMarch(
        id: (json['id'] as num).toInt(),
        direction: (json['direction'] as String?) ?? 'garrisoned',
        status: (json['status'] as String?) ?? 'garrisoned',
        fromCityId: (json['from_city_id'] as num?)?.toInt() ?? 0,
        fromCityName: json['from_city_name'] as String?,
        targetCityId: (json['target_city_id'] as num?)?.toInt(),
        targetCityName: json['target_city_name'] as String?,
        fromX: (json['from_x'] as num?)?.toInt() ?? 0,
        fromY: (json['from_y'] as num?)?.toInt() ?? 0,
        toX: (json['to_x'] as num?)?.toInt() ?? 0,
        toY: (json['to_y'] as num?)?.toInt() ?? 0,
        troopsCount: (json['troops_count'] as num?)?.toInt() ?? 0,
        woundedCount: (json['wounded_count'] as num?)?.toInt() ?? 0,
        troops: ((json['troops'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ReinforcementTroopStack.fromJson)
            .toList(),
        departsAt: DateTime.parse(json['departs_at'] as String).toUtc(),
        arrivesAt: DateTime.parse(json['arrives_at'] as String).toUtc(),
        returnsAt: json['returns_at'] == null
            ? null
            : DateTime.parse(json['returns_at'] as String).toUtc(),
      );

  final int id;
  final String direction; // incoming | garrisoned | outgoing
  final String status; // marching | garrisoned | returning
  final int fromCityId;
  final String? fromCityName;
  final int? targetCityId;
  final String? targetCityName;
  final int fromX;
  final int fromY;
  final int toX;
  final int toY;
  final int troopsCount;
  final int woundedCount;
  final List<ReinforcementTroopStack> troops;
  final DateTime departsAt;
  final DateTime arrivesAt;
  final DateTime? returnsAt;

  bool get isGarrisoned => status == 'garrisoned';
  bool get isReturning => status == 'returning';
  bool get isMarching => status == 'marching';

  @override
  List<Object?> get props => [
        id,
        direction,
        status,
        fromCityId,
        fromCityName,
        targetCityId,
        targetCityName,
        fromX,
        fromY,
        toX,
        toY,
        troopsCount,
        woundedCount,
        troops,
        departsAt,
        arrivesAt,
        returnsAt,
      ];
}

/// Overview payload returned by `GET /api/v1/alliance/reinforcements`.
class ReinforcementOverview extends Equatable {
  const ReinforcementOverview({
    required this.embassyLevel,
    required this.capacity,
    required this.incomingCount,
    required this.garrisonedCount,
    required this.usedCapacity,
    required this.incoming,
    required this.garrisoned,
    required this.outgoing,
  });

  factory ReinforcementOverview.fromJson(Map<String, dynamic> json) {
    List<ReinforcementMarch> parseList(String key) =>
        ((json[key] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ReinforcementMarch.fromJson)
            .toList();

    return ReinforcementOverview(
      embassyLevel: (json['embassy_level'] as num?)?.toInt() ?? 0,
      capacity: (json['capacity'] as num?)?.toInt() ?? 0,
      incomingCount: (json['incoming_count'] as num?)?.toInt() ?? 0,
      garrisonedCount: (json['garrisoned_count'] as num?)?.toInt() ?? 0,
      usedCapacity: (json['used_capacity'] as num?)?.toInt() ?? 0,
      incoming: parseList('incoming'),
      garrisoned: parseList('garrisoned'),
      outgoing: parseList('outgoing'),
    );
  }

  final int embassyLevel;
  final int capacity;
  final int incomingCount;
  final int garrisonedCount;
  final int usedCapacity;
  final List<ReinforcementMarch> incoming;
  final List<ReinforcementMarch> garrisoned;
  final List<ReinforcementMarch> outgoing;

  int get remainingCapacity =>
      capacity > usedCapacity ? capacity - usedCapacity : 0;

  @override
  List<Object?> get props => [
        embassyLevel,
        capacity,
        incomingCount,
        garrisonedCount,
        usedCapacity,
        incoming,
        garrisoned,
        outgoing,
      ];
}

/// Target ally Embassy capacity before sending reinforcements.
class ReinforcementTargetInfo extends Equatable {
  const ReinforcementTargetInfo({
    required this.cityId,
    required this.cityName,
    required this.x,
    required this.y,
    required this.embassyLevel,
    required this.capacity,
    required this.used,
    required this.remaining,
  });

  factory ReinforcementTargetInfo.fromJson(Map<String, dynamic> json) =>
      ReinforcementTargetInfo(
        cityId: (json['city_id'] as num).toInt(),
        cityName: (json['city_name'] as String?) ?? '',
        x: (json['x'] as num?)?.toInt() ?? 0,
        y: (json['y'] as num?)?.toInt() ?? 0,
        embassyLevel: (json['embassy_level'] as num?)?.toInt() ?? 0,
        capacity: (json['capacity'] as num?)?.toInt() ?? 0,
        used: (json['used'] as num?)?.toInt() ?? 0,
        remaining: (json['remaining'] as num?)?.toInt() ?? 0,
      );

  final int cityId;
  final String cityName;
  final int x;
  final int y;
  final int embassyLevel;
  final int capacity;
  final int used;
  final int remaining;

  @override
  List<Object?> get props =>
      [cityId, cityName, x, y, embassyLevel, capacity, used, remaining];
}

/// Public member entry inside an alliance profile card.
class AlliancePublicMember extends Equatable {
  const AlliancePublicMember({
    required this.cityId,
    required this.cityName,
    required this.power,
    required this.palaceLevel,
    required this.rank,
  });

  factory AlliancePublicMember.fromJson(Map<String, dynamic> json) =>
      AlliancePublicMember(
        cityId: (json['city_id'] as num).toInt(),
        cityName: (json['city_name'] as String?) ?? '',
        power: (json['power'] as num?)?.toInt() ?? 0,
        palaceLevel: (json['palace_level'] as num?)?.toInt() ?? 1,
        rank: (json['rank'] as num?)?.toInt() ?? 1,
      );

  final int cityId;
  final String cityName;
  final int power;
  final int palaceLevel;
  final int rank;

  @override
  List<Object?> get props => [cityId, cityName, power, palaceLevel, rank];
}

/// Read-only public profile card for an alliance (opened from Rankings).
class AlliancePublicProfile extends Equatable {
  const AlliancePublicProfile({
    required this.id,
    required this.name,
    required this.tag,
    required this.emblem,
    required this.joinMode,
    this.description,
    required this.power,
    required this.membersCount,
    required this.maxMembers,
    this.leaderCityId,
    required this.leaderName,
    required this.isMine,
    required this.viewerInAlliance,
    required this.requested,
    required this.canJoin,
    required this.members,
  });

  factory AlliancePublicProfile.fromJson(Map<String, dynamic> json) =>
      AlliancePublicProfile(
        id: (json['id'] as num).toInt(),
        name: (json['name'] as String?) ?? '',
        tag: (json['tag'] as String?) ?? '',
        emblem: (json['emblem'] as String?) ?? 'crescent',
        joinMode: (json['join_mode'] as String?) ?? 'open',
        description: json['description'] as String?,
        power: (json['power'] as num?)?.toInt() ?? 0,
        membersCount: (json['members_count'] as num?)?.toInt() ?? 0,
        maxMembers: (json['max_members'] as num?)?.toInt() ?? 50,
        leaderCityId: (json['leader_city_id'] as num?)?.toInt(),
        leaderName: (json['leader_name'] as String?) ?? '',
        isMine: (json['is_mine'] as bool?) ?? false,
        viewerInAlliance: (json['viewer_in_alliance'] as bool?) ?? false,
        requested: (json['requested'] as bool?) ?? false,
        canJoin: (json['can_join'] as bool?) ?? false,
        members: ((json['members'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(AlliancePublicMember.fromJson)
            .toList(),
      );

  final int id;
  final String name;
  final String tag;
  final String emblem;
  final String joinMode;
  final String? description;
  final int power;
  final int membersCount;
  final int maxMembers;
  final int? leaderCityId;
  final String leaderName;
  final bool isMine;
  final bool viewerInAlliance;
  final bool requested;
  final bool canJoin;
  final List<AlliancePublicMember> members;

  bool get isOpen => joinMode == 'open';

  @override
  List<Object?> get props => [
        id,
        name,
        tag,
        emblem,
        joinMode,
        description,
        power,
        membersCount,
        maxMembers,
        leaderCityId,
        leaderName,
        isMine,
        viewerInAlliance,
        requested,
        canJoin,
        members,
      ];
}
