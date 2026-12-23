import 'package:equatable/equatable.dart';

import 'reward.dart';

enum MailCategory {
  battle('battle'),
  scout('scout'),
  system('system');

  const MailCategory(this.key);
  final String key;

  static MailCategory fromKey(String key) => switch (key) {
        'scout' => MailCategory.scout,
        'system' => MailCategory.system,
        _ => MailCategory.battle,
      };
}

class MailUnreadCounts extends Equatable {
  const MailUnreadCounts({
    this.total = 0,
    this.battle = 0,
    this.scout = 0,
    this.system = 0,
  });

  factory MailUnreadCounts.fromJson(Object? json) {
    if (json is! Map) return const MailUnreadCounts();
    return MailUnreadCounts(
      total: (json['total'] as num?)?.toInt() ?? 0,
      battle: (json['battle'] as num?)?.toInt() ?? 0,
      scout: (json['scout'] as num?)?.toInt() ?? 0,
      system: (json['system'] as num?)?.toInt() ?? 0,
    );
  }

  final int total;
  final int battle;
  final int scout;
  final int system;

  int forCategory(MailCategory category) => switch (category) {
        MailCategory.battle => battle,
        MailCategory.scout => scout,
        MailCategory.system => system,
      };

  @override
  List<Object?> get props => [total, battle, scout, system];
}

class MailItem extends Equatable {
  const MailItem({
    required this.id,
    required this.category,
    required this.title,
    this.titleKey,
    this.body,
    this.bodyKey,
    this.battleReportId,
    required this.data,
    required this.attachments,
    required this.hasAttachments,
    this.claimedAt,
    this.readAt,
    required this.expiresAt,
    this.createdAt,
  });

  factory MailItem.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return MailItem(
      id: (json['id'] as num).toInt(),
      category: MailCategory.fromKey((json['category'] as String?) ?? 'system'),
      title: (json['title'] as String?) ?? '',
      titleKey: json['title_key'] as String?,
      body: json['body'] as String?,
      bodyKey: json['body_key'] as String?,
      battleReportId: (json['battle_report_id'] as num?)?.toInt(),
      data: rawData is Map
          ? Map<String, dynamic>.from(rawData)
          : const <String, dynamic>{},
      attachments: Reward.fromJson(json['attachments']),
      hasAttachments: (json['has_attachments'] as bool?) ?? false,
      claimedAt: _parseDate(json['claimed_at']),
      readAt: _parseDate(json['read_at']),
      expiresAt: _parseDate(json['expires_at']) ??
          DateTime.now().toUtc().add(const Duration(days: 7)),
      createdAt: _parseDate(json['created_at']),
    );
  }

  final int id;
  final MailCategory category;
  final String title;
  final String? titleKey;
  final String? body;
  final String? bodyKey;
  final int? battleReportId;
  final Map<String, dynamic> data;
  final Reward attachments;
  final bool hasAttachments;
  final DateTime? claimedAt;
  final DateTime? readAt;
  final DateTime expiresAt;
  final DateTime? createdAt;

  bool get isRead => readAt != null;
  bool get isClaimed => claimedAt != null;
  bool get isClaimable => hasAttachments && !isClaimed;

  MailItem copyWith({DateTime? readAt, DateTime? claimedAt}) => MailItem(
        id: id,
        category: category,
        title: title,
        titleKey: titleKey,
        body: body,
        bodyKey: bodyKey,
        battleReportId: battleReportId,
        data: data,
        attachments: attachments,
        hasAttachments: hasAttachments,
        claimedAt: claimedAt ?? this.claimedAt,
        readAt: readAt ?? this.readAt,
        expiresAt: expiresAt,
        createdAt: createdAt,
      );

  static DateTime? _parseDate(Object? v) =>
      v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

  @override
  List<Object?> get props => [
        id,
        category,
        title,
        titleKey,
        body,
        bodyKey,
        battleReportId,
        hasAttachments,
        claimedAt,
        readAt,
        expiresAt,
        createdAt,
      ];
}

class MailboxData extends Equatable {
  const MailboxData({
    required this.mails,
    required this.unread,
    required this.unclaimedCount,
  });

  factory MailboxData.fromJson(Map<String, dynamic> json) {
    final list = ((json['mails'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => MailItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return MailboxData(
      mails: list,
      unread: MailUnreadCounts.fromJson(json['unread']),
      unclaimedCount: (json['unclaimed_count'] as num?)?.toInt() ?? 0,
    );
  }

  final List<MailItem> mails;
  final MailUnreadCounts unread;
  final int unclaimedCount;

  @override
  List<Object?> get props => [mails, unread, unclaimedCount];
}
