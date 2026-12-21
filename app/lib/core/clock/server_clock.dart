/// Game time = server time. The phone clock can be wrong, so every countdown
/// uses [now], which is the device time corrected by the last known offset
/// (CLAUDE.md §2).
class ServerClock {
  Duration _offset = Duration.zero;

  /// Call with the `server_time` of any API response.
  void sync(DateTime serverTime) {
    _offset = serverTime.toUtc().difference(DateTime.now().toUtc());
  }

  DateTime now() => DateTime.now().toUtc().add(_offset);

  Duration get offset => _offset;
}
