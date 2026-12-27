import 'package:equatable/equatable.dart';

class RallyParticipantInfo extends Equatable {
  const RallyParticipantInfo({
    required this.id,
    this.cityId,
    required this.cityName,
    required this.isLeader,
    required this.status,
    required this.troopsCount,
    required this.arrivesAtLeader,
    required this.canKick,
  });

  factory RallyParticipantInfo.fromJson(Map<String, dynamic> json) =>
      RallyParticipantInfo(
        id: (json['id'] as num).toInt(),
        cityId: (json['city_id'] as num?)?.toInt(),
        cityName: (json['city_name'] as String?) ?? '',
        isLeader: json['is_leader'] == true,
        status: (json['status'] as String?) ?? '',
        troopsCount: (json['troops_count'] as num?)?.toInt() ?? 0,
        arrivesAtLeader: DateTime.parse(json['arrives_at_leader'] as String).toUtc(),
        canKick: json['can_kick'] == true,
      );

  final int id;
  final int? cityId;
  final String cityName;
  final bool isLeader;
  final String status;
  final int troopsCount;
  final DateTime arrivesAtLeader;
  final bool canKick;

  @override
  List<Object?> get props => [
        id,
        cityId,
        cityName,
        isLeader,
        status,
        troopsCount,
        arrivesAtLeader,
        canKick,
      ];
}

class RallyInfo extends Equatable {
  const RallyInfo({
    required this.id,
    this.allianceId,
    this.leaderCityId,
    required this.leaderName,
    required this.leaderX,
    required this.leaderY,
    required this.targetType,
    this.targetCityId,
    required this.targetX,
    required this.targetY,
    required this.targetLabel,
    this.targetLevel,
    required this.formation,
    this.heroKey,
    required this.durationMinutes,
    required this.status,
    this.cancelReason,
    this.winner,
    this.hasReportMail = false,
    required this.maxTroops,
    required this.currentTroops,
    required this.participantsCount,
    required this.maxParticipants,
    this.minParticipants = 0,
    required this.launchesAt,
    this.launchedAt,
    this.arrivesAt,
    this.resolvedAt,
    this.battleReportId,
    required this.isLeader,
    required this.isParticipant,
    required this.canJoin,
    required this.canWithdraw,
    required this.canCancel,
    required this.participants,
  });

  factory RallyInfo.fromJson(Map<String, dynamic> json) => RallyInfo(
        id: (json['id'] as num).toInt(),
        allianceId: (json['alliance_id'] as num?)?.toInt(),
        leaderCityId: (json['leader_city_id'] as num?)?.toInt(),
        leaderName: (json['leader_name'] as String?) ?? '',
        leaderX: (json['leader_x'] as num?)?.toInt() ?? 0,
        leaderY: (json['leader_y'] as num?)?.toInt() ?? 0,
        targetType: (json['target_type'] as String?) ?? 'city',
        targetCityId: (json['target_city_id'] as num?)?.toInt(),
        targetX: (json['target_x'] as num?)?.toInt() ?? 0,
        targetY: (json['target_y'] as num?)?.toInt() ?? 0,
        targetLabel: (json['target_label'] as String?) ?? '',
        targetLevel: (json['target_level'] as num?)?.toInt(),
        formation: (json['formation'] as String?) ?? 'balanced',
        heroKey: json['hero_key'] as String?,
        durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 5,
        status: (json['status'] as String?) ?? 'gathering',
        cancelReason: json['cancel_reason'] as String?,
        winner: json['winner'] as String?,
        hasReportMail: json['has_report_mail'] == true,
        maxTroops: (json['max_troops'] as num?)?.toInt() ?? 0,
        currentTroops: (json['current_troops'] as num?)?.toInt() ?? 0,
        participantsCount: (json['participants_count'] as num?)?.toInt() ?? 0,
        maxParticipants: (json['max_participants'] as num?)?.toInt() ?? 10,
        minParticipants: (json['min_participants'] as num?)?.toInt() ?? 0,
        launchesAt: DateTime.parse(json['launches_at'] as String).toUtc(),
        launchedAt: json['launched_at'] == null
            ? null
            : DateTime.parse(json['launched_at'] as String).toUtc(),
        arrivesAt: json['arrives_at'] == null
            ? null
            : DateTime.parse(json['arrives_at'] as String).toUtc(),
        resolvedAt: json['resolved_at'] == null
            ? null
            : DateTime.parse(json['resolved_at'] as String).toUtc(),
        battleReportId: (json['battle_report_id'] as num?)?.toInt(),
        isLeader: json['is_leader'] == true,
        isParticipant: json['is_participant'] == true,
        canJoin: json['can_join'] == true,
        canWithdraw: json['can_withdraw'] == true,
        canCancel: json['can_cancel'] == true,
        participants: ((json['participants'] as List?) ?? const [])
            .map((e) => RallyParticipantInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int id;
  final int? allianceId;
  final int? leaderCityId;
  final String leaderName;
  final int leaderX;
  final int leaderY;
  final String targetType;
  final int? targetCityId;
  final int targetX;
  final int targetY;
  final String targetLabel;
  final int? targetLevel;
  final String formation;
  final String? heroKey;
  final int durationMinutes;
  final String status;
  final String? cancelReason;
  final String? winner;
  final bool hasReportMail;
  final int maxTroops;
  final int currentTroops;
  final int participantsCount;
  final int maxParticipants;
  final int minParticipants;
  final DateTime launchesAt;
  final DateTime? launchedAt;
  final DateTime? arrivesAt;
  final DateTime? resolvedAt;
  final int? battleReportId;
  final bool isLeader;
  final bool isParticipant;
  final bool canJoin;
  final bool canWithdraw;
  final bool canCancel;
  final List<RallyParticipantInfo> participants;

  bool get isBigRaiderCamp => targetType == 'big_raider_camp';
  bool get isGathering => status == 'gathering';
  /// The server cancels it at launch if nobody else joins in time.
  bool get needsMorePlayers =>
      isGathering && participantsCount < minParticipants;
  bool get isMarching => status == 'marching';
  int get remainingCapacity => (maxTroops - currentTroops).clamp(0, maxTroops);

  @override
  List<Object?> get props => [
        id,
        status,
        currentTroops,
        participantsCount,
        canJoin,
        winner,
        hasReportMail,
        cancelReason,
        launchesAt,
        arrivesAt,
        participants,
      ];
}

class IncomingAttackInfo extends Equatable {
  const IncomingAttackInfo({
    required this.kind,
    this.marchId,
    this.rallyId,
    this.status,
    required this.attackerName,
    this.attackerAllianceTag,
    required this.targetCityId,
    required this.targetCityName,
    required this.targetX,
    required this.targetY,
    this.launchesAt,
    this.arrivesAt,
    required this.canReinforce,
  });

  factory IncomingAttackInfo.fromJson(Map<String, dynamic> json) =>
      IncomingAttackInfo(
        kind: (json['kind'] as String?) ?? 'solo',
        marchId: (json['march_id'] as num?)?.toInt(),
        rallyId: (json['rally_id'] as num?)?.toInt(),
        status: json['status'] as String?,
        attackerName: (json['attacker_name'] as String?) ?? '',
        attackerAllianceTag: json['attacker_alliance_tag'] as String?,
        targetCityId: (json['target_city_id'] as num?)?.toInt() ?? 0,
        targetCityName: (json['target_city_name'] as String?) ?? '',
        targetX: (json['target_x'] as num?)?.toInt() ?? 0,
        targetY: (json['target_y'] as num?)?.toInt() ?? 0,
        launchesAt: json['launches_at'] == null
            ? null
            : DateTime.parse(json['launches_at'] as String).toUtc(),
        arrivesAt: json['arrives_at'] == null
            ? null
            : DateTime.parse(json['arrives_at'] as String).toUtc(),
        canReinforce: json['can_reinforce'] == true,
      );

  final String kind;
  final int? marchId;
  final int? rallyId;
  final String? status;
  final String attackerName;
  final String? attackerAllianceTag;
  final int targetCityId;
  final String targetCityName;
  final int targetX;
  final int targetY;
  final DateTime? launchesAt;
  final DateTime? arrivesAt;
  final bool canReinforce;

  bool get isRally => kind == 'rally';
  DateTime? get countdownTarget => arrivesAt ?? launchesAt;

  @override
  List<Object?> get props => [
        kind,
        marchId,
        rallyId,
        targetCityId,
        arrivesAt,
        launchesAt,
        canReinforce,
      ];
}

class WarOverview extends Equatable {
  const WarOverview({
    required this.rallies,
    required this.incomingAttacks,
    required this.history,
  });

  factory WarOverview.fromJson(Map<String, dynamic> json) => WarOverview(
        rallies: ((json['rallies'] as List?) ?? const [])
            .map((e) => RallyInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
        incomingAttacks: ((json['incoming_attacks'] as List?) ?? const [])
            .map((e) => IncomingAttackInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
        history: ((json['history'] as List?) ?? const [])
            .map((e) => RallyInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final List<RallyInfo> rallies;
  final List<IncomingAttackInfo> incomingAttacks;
  final List<RallyInfo> history;

  @override
  List<Object?> get props => [rallies, incomingAttacks, history];
}

class RallyJoinPreview extends Equatable {
  const RallyJoinPreview({
    required this.rallyId,
    required this.travelSeconds,
    required this.arrivesAt,
    required this.launchesAt,
    required this.tooFar,
    required this.palaceGapBlocked,
    this.blockReason,
    required this.marchCap,
    required this.rallyMaxTroops,
    required this.rallyCurrentTroops,
    required this.rallyRemainingCapacity,
    required this.participantsCount,
    required this.maxParticipants,
    required this.energyCost,
  });

  factory RallyJoinPreview.fromJson(Map<String, dynamic> json) =>
      RallyJoinPreview(
        rallyId: (json['rally_id'] as num).toInt(),
        travelSeconds: (json['travel_seconds'] as num?)?.toInt() ?? 0,
        arrivesAt: DateTime.parse(json['arrives_at'] as String).toUtc(),
        launchesAt: DateTime.parse(json['launches_at'] as String).toUtc(),
        tooFar: json['too_far'] == true,
        palaceGapBlocked: json['palace_gap_blocked'] == true,
        blockReason: json['block_reason'] as String?,
        marchCap: (json['march_cap'] as num?)?.toInt() ?? 5000,
        rallyMaxTroops: (json['rally_max_troops'] as num?)?.toInt() ?? 0,
        rallyCurrentTroops: (json['rally_current_troops'] as num?)?.toInt() ?? 0,
        rallyRemainingCapacity:
            (json['rally_remaining_capacity'] as num?)?.toInt() ?? 0,
        participantsCount: (json['participants_count'] as num?)?.toInt() ?? 0,
        maxParticipants: (json['max_participants'] as num?)?.toInt() ?? 10,
        energyCost: (json['energy_cost'] as num?)?.toInt() ?? 0,
      );

  final int rallyId;
  final int travelSeconds;
  final DateTime arrivesAt;
  final DateTime launchesAt;
  final bool tooFar;
  final bool palaceGapBlocked;
  final String? blockReason;
  final int marchCap;
  final int rallyMaxTroops;
  final int rallyCurrentTroops;
  final int rallyRemainingCapacity;
  final int participantsCount;
  final int maxParticipants;
  final int energyCost;

  bool get isFull => participantsCount >= maxParticipants;

  @override
  List<Object?> get props => [
        rallyId,
        travelSeconds,
        arrivesAt,
        launchesAt,
        tooFar,
        palaceGapBlocked,
        blockReason,
        marchCap,
        rallyRemainingCapacity,
        participantsCount,
        maxParticipants,
        energyCost,
      ];
}
