import 'package:equatable/equatable.dart';

/// A player as the social screens see them (night 3, stage 3).
class SocialPlayer extends Equatable {
  const SocialPlayer({
    required this.id,
    required this.name,
    required this.power,
    required this.palaceLevel,
    this.allianceId,
    this.allianceTag,
    this.lastSeen = 'long_ago',
    this.isFriend = false,
  });

  factory SocialPlayer.fromJson(Map<String, dynamic> json) => SocialPlayer(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        power: (json['power'] as num?)?.toInt() ?? 0,
        palaceLevel: (json['palace_level'] as num?)?.toInt() ?? 0,
        allianceId: (json['alliance_id'] as num?)?.toInt(),
        allianceTag: json['alliance_tag'] as String?,
        lastSeen: (json['last_seen'] as String?) ?? 'long_ago',
        isFriend: (json['is_friend'] as bool?) ?? false,
      );

  final int id;
  final String name;
  final int power;
  final int palaceLevel;
  final int? allianceId;
  final String? allianceTag;

  /// Coarse on purpose: today, days_1_3, days_3_7, long_ago.
  final String lastSeen;
  final bool isFriend;

  @override
  List<Object?> get props => [id, name, power, palaceLevel, allianceTag, lastSeen, isFriend];
}

class FriendsData extends Equatable {
  const FriendsData({
    this.accepted = const [],
    this.incoming = const [],
    this.outgoing = const [],
  });

  factory FriendsData.fromJson(Map<String, dynamic> json) {
    List<SocialPlayer> list(String key) => ((json[key] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => SocialPlayer.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return FriendsData(
      accepted: list('accepted'),
      incoming: list('incoming'),
      outgoing: list('outgoing'),
    );
  }

  final List<SocialPlayer> accepted;
  final List<SocialPlayer> incoming;
  final List<SocialPlayer> outgoing;

  @override
  List<Object?> get props => [accepted, incoming, outgoing];
}

class Conversation extends Equatable {
  const Conversation({
    required this.player,
    required this.lastMessage,
    required this.unread,
    this.lastAt,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        player: SocialPlayer.fromJson(
          Map<String, dynamic>.from(json['city'] as Map),
        ),
        lastMessage: (json['last_message'] as String?) ?? '',
        unread: (json['unread'] as num?)?.toInt() ?? 0,
        lastAt: json['last_at'] == null
            ? null
            : DateTime.parse(json['last_at'] as String).toUtc(),
      );

  final SocialPlayer player;
  final String lastMessage;
  final int unread;
  final DateTime? lastAt;

  @override
  List<Object?> get props => [player, lastMessage, unread, lastAt];
}

class ChatMessage extends Equatable {
  const ChatMessage({
    required this.id,
    required this.mine,
    required this.body,
    this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: (json['id'] as num).toInt(),
        mine: (json['mine'] as bool?) ?? false,
        body: (json['body'] as String?) ?? '',
        createdAt: json['created_at'] == null
            ? null
            : DateTime.parse(json['created_at'] as String).toUtc(),
      );

  final int id;
  final bool mine;
  final String body;
  final DateTime? createdAt;

  @override
  List<Object?> get props => [id, mine, body, createdAt];
}

class ChatThread extends Equatable {
  const ChatThread({this.messages = const [], this.hasMore = false});

  factory ChatThread.fromJson(Map<String, dynamic> json) => ChatThread(
        messages: ((json['messages'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        hasMore: (json['has_more'] as bool?) ?? false,
      );

  final List<ChatMessage> messages;
  final bool hasMore;

  @override
  List<Object?> get props => [messages, hasMore];
}
