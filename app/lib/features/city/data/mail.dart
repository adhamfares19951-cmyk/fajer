import 'package:equatable/equatable.dart';

import 'reward.dart';

enum MailCategory {
  battle('battle'),
  scout('scout'),
  system('system'),
  // Night 3 / stage 2: the favourites section.
  starred('starred');

  const MailCategory(this.key);
  final String key;

  static MailCategory fromKey(String key) => switch (key) {
        'scout' => MailCategory.scout,
        'system' => MailCategory.system,
        'starred' => MailCategory.starred,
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
        // Favourites are not a server-side unread bucket of their own.
        MailCategory.starred => 0,
      };

  @override
  List<Object?> get props => [total, battle, scout, system];
}

class MailItem extends Equatable {
  /// Set when the player marked this mail as a favourite (night 3, stage 2).
  final DateTime? starredAt;
  const MailItem({
    this.starredAt,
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
      starredAt: _parseDate(json['starred_at']),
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
  bool isExpired(DateTime now) => !expiresAt.isAfter(now);

  /// A favourite outlives its expiry date, but its gift does not.
  bool isClaimable(DateTime now) =>
      hasAttachments && !isClaimed && !isExpired(now);

  MailItem copyWith({DateTime? readAt, DateTime? claimedAt}) => MailItem(
        starredAt: starredAt,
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
        starredAt,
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

/// One card on the mail home screen (night 3, stage 2).
class MailSection extends Equatable {
  const MailSection({
    required this.category,
    required this.unread,
    this.lastLine,
    this.lastAt,
  });

  factory MailSection.fromJson(Map<String, dynamic> json) => MailSection(
        category: json['category'] as String,
        unread: (json['unread'] as num?)?.toInt() ?? 0,
        lastLine: json['last_line'] as String?,
        lastAt: json['last_at'] == null
            ? null
            : DateTime.parse(json['last_at'] as String).toUtc(),
      );

  final String category;
  final int unread;
  final String? lastLine;
  final DateTime? lastAt;

  @override
  List<Object?> get props => [category, unread, lastLine, lastAt];
}

class MailboxData extends Equatable {
  const MailboxData({
    required this.mails,
    required this.unread,
    required this.unclaimedCount,
    this.sections = const [],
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
      sections: ((json['sections'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => MailSection.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  final List<MailItem> mails;
  final MailUnreadCounts unread;
  final int unclaimedCount;

  /// Cards for the home screen; empty when the server did not send them.
  final List<MailSection> sections;

  @override
  List<Object?> get props => [mails, unread, unclaimedCount, sections];
}
