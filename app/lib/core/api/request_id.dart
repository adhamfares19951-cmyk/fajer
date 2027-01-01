import 'dart:math';

/// One number per send, kept for a retry of the same send after a lost answer.
///
/// The server gives back the first army for a number it already knows, so a retry
/// never sends a second one. The number is forgotten after [keepFor]: a later send to
/// the same place is a new army, not a retry.
class RetryRequestId {
  RetryRequestId({
    this.keepFor = const Duration(minutes: 2),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration keepFor;
  final DateTime Function() _clock;
  static final Random _random = Random.secure();

  ({String target, String id, DateTime at})? _kept;

  /// The kept number when [target] is the same and recent, otherwise a new one.
  String forTarget(String target) {
    final kept = _kept;
    final now = _clock();
    if (kept != null &&
        kept.target == target &&
        now.difference(kept.at) < keepFor) {
      return kept.id;
    }
    final id = '${now.microsecondsSinceEpoch.toRadixString(36)}-'
        '${_random.nextInt(0x7fffffff).toRadixString(36)}';
    _kept = (target: target, id: id, at: now);
    return id;
  }

  /// The server answered: the next send is a new one.
  void clear() => _kept = null;
}
