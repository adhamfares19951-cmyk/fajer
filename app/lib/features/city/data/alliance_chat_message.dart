import 'package:equatable/equatable.dart';

/// Counts Unicode characters (code points), matching PHP's `mb_strlen(trim($s), 'UTF-8')`.
int chatCharLength(String text) => text.trim().runes.length;

enum AllianceChatDeliveryStatus { sent, sending, failed }

class AllianceChatMessage extends Equatable {
  const AllianceChatMessage({
    required this.id,
    required this.allianceId,
    required this.clientMessageId,
    required this.senderCityId,
    required this.senderName,
    required this.senderRank,
    this.type = 'text',
    required this.body,
    this.meta,
    required this.isMine,
    required this.createdAt,
    this.status = AllianceChatDeliveryStatus.sent,
    this.errorCode,
    this.isNetworkError = false,
  });

  factory AllianceChatMessage.fromJson(Map<String, dynamic> json) {
    final rawCreated = json['created_at'] as String?;
    return AllianceChatMessage(
      id: (json['id'] as num?)?.toInt() ?? 0,
      allianceId: (json['alliance_id'] as num?)?.toInt() ?? 0,
      clientMessageId: (json['client_message_id'] as String?) ?? '',
      senderCityId: (json['sender_city_id'] as num?)?.toInt() ?? 0,
      senderName: (json['sender_name'] as String?) ?? '',
      senderRank: (json['sender_rank'] as num?)?.toInt() ?? 1,
      type: (json['type'] as String?) ?? 'text',
      body: (json['body'] as String?) ?? '',
      meta: json['meta'] is Map
          ? Map<String, dynamic>.from(json['meta'] as Map)
          : null,
      isMine: json['is_mine'] == true,
      createdAt: rawCreated != null ? DateTime.tryParse(rawCreated) : null,
      status: AllianceChatDeliveryStatus.sent,
    );
  }

  final int id;
  final int allianceId;
  final String clientMessageId;
  final int senderCityId;
  final String senderName;
  final int senderRank;
  final String type;
  final String body;
  final Map<String, dynamic>? meta;
  final bool isMine;

  bool get isRallyNotice => type == 'rally_open' && meta != null;

  /// A battle report shared to the alliance (night 3, stage 2).
  bool get isBattleShare => type == 'battle_report_share' && meta != null;
  final DateTime? createdAt;
  final AllianceChatDeliveryStatus status;
  final String? errorCode;
  final bool isNetworkError;

  static const _permanentErrorCodes = <String>{
    'inappropriate_content',
    'message_too_long',
    'empty_message',
    'invalid_client_message_id',
    'duplicate_client_message_id',
  };

  /// Only known permanent validation/moderation rejections require editing with a new ID.
  /// Any transient/server/unknown error (500, 503, uncoded 429 throttle, network) retries with the same clientMessageId.
  bool get isRetryable =>
      isNetworkError ||
      errorCode == null ||
      !_permanentErrorCodes.contains(errorCode);

  AllianceChatMessage copyWith({
    int? id,
    AllianceChatDeliveryStatus? status,
    String? errorCode,
    bool? isNetworkError,
  }) =>
      AllianceChatMessage(
        id: id ?? this.id,
        allianceId: allianceId,
        clientMessageId: clientMessageId,
        senderCityId: senderCityId,
        senderName: senderName,
        senderRank: senderRank,
        type: type,
        body: body,
        meta: meta,
        isMine: isMine,
        createdAt: createdAt,
        status: status ?? this.status,
        errorCode: errorCode,
        isNetworkError: isNetworkError ?? this.isNetworkError,
      );

  @override
  List<Object?> get props => [
        id,
        allianceId,
        clientMessageId,
        senderCityId,
        senderName,
        senderRank,
        type,
        body,
        meta,
        isMine,
        createdAt,
        status,
        errorCode,
        isNetworkError,
      ];
}

/// The newest message the player may see; null when the chat is empty.
typedef LatestAllianceMessage = ({
  AllianceChatMessage? message,
  int pollIntervalSeconds,
});

class AllianceChatPage {
  const AllianceChatPage({
    required this.messages,
    required this.hasMore,
    required this.lastScannedId,
    required this.nextBeforeId,
    required this.pollIntervalSeconds,
    required this.maxLength,
  });

  factory AllianceChatPage.fromJson(Map<String, dynamic> json) {
    final list = ((json['messages'] as List?) ?? const [])
        .map((e) => AllianceChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
    return AllianceChatPage(
      messages: list,
      hasMore: json['has_more'] == true,
      lastScannedId: (json['last_scanned_id'] as num?)?.toInt() ?? 0,
      nextBeforeId: (json['next_before_id'] as num?)?.toInt(),
      pollIntervalSeconds: (json['poll_interval_seconds'] as num?)?.toInt() ?? 5,
      maxLength: (json['max_length'] as num?)?.toInt() ?? 300,
    );
  }

  final List<AllianceChatMessage> messages;
  final bool hasMore;
  final int lastScannedId;
  final int? nextBeforeId;
  final int pollIntervalSeconds;
  final int maxLength;
}
