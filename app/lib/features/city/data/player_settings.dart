import 'package:equatable/equatable.dart';

class BlockedPlayer extends Equatable {
  const BlockedPlayer({required this.cityId, required this.cityName});

  final int cityId;
  final String cityName;

  @override
  List<Object?> get props => [cityId, cityName];
}

/// What the player chose in the settings screen (kept on the server).
class PlayerSettings extends Equatable {
  const PlayerSettings({this.notifications = const {}, this.blocked = const []});

  factory PlayerSettings.fromJson(Map<String, dynamic> json) {
    final settings = (json['settings'] as Map?) ?? const {};
    final notifications = settings['notifications'];
    return PlayerSettings(
      notifications: {
        if (notifications is Map)
          for (final e in notifications.entries) '${e.key}': e.value == true,
      },
      blocked: [
        for (final b in (settings['blocked'] as List?) ?? const [])
          BlockedPlayer(
            cityId: ((b as Map)['city_id'] as num).toInt(),
            cityName: '${b['city_name']}',
          ),
      ],
    );
  }

  /// Notification type → wanted or not, in the order the server lists them.
  final Map<String, bool> notifications;
  final List<BlockedPlayer> blocked;

  @override
  List<Object?> get props => [notifications, blocked];
}
