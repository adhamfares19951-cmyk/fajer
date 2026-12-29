/// One battle as the player sees it: his army is always "mine", whether he attacked or defended.
///
/// Saved reports say which `side` the player was on. A free simulation has no side: there the
/// player is always the attacker.
class BattleReportView {
  BattleReportView(this.data);

  final Map<String, dynamic> data;

  bool get isDefender => data['side'] == 'defender';

  /// `victory`, `defeat` or `draw`, for the player reading it.
  String get outcome {
    final fromServer = data['outcome'];
    if (fromServer is String) return fromServer;

    final winner = data['winner'];
    if (winner == 'draw') return 'draw';
    return winner == (isDefender ? 'defender' : 'attacker')
        ? 'victory'
        : 'defeat';
  }

  bool get won => outcome == 'victory';
  bool get draw => outcome == 'draw';

  /// Name of the other player's city, or null against bandits and enemies.
  String? get opponent => data['opponent'] as String?;

  String get targetLabel => (data['target_label'] as String?) ?? 'bandits_1';

  double get myStartPower => _num(_mine['initial_power'], 1);
  double get theirStartPower => _num(_theirs['initial_power'], 1);
  double get myEndPower => _num(_mine['remaining_power']);
  double get theirEndPower => _num(_theirs['remaining_power']);

  int get myWounded => _num(_mine['wounded_total']).round();
  int get myDead => _num(_mine['dead_total']).round();
  int get theirDead => _num(_theirs['dead_total']).round();

  List<Map<String, dynamic>> get rounds =>
      ((data['round_log'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  double myPowerIn(Map<String, dynamic> round) =>
      _num(round[isDefender ? 'defender_power' : 'attacker_power']);

  double theirPowerIn(Map<String, dynamic> round) =>
      _num(round[isDefender ? 'attacker_power' : 'defender_power']);

  /// Only the attacker earns experience.
  int get xpGained => isDefender ? 0 : _num(data['xp_gained']).round();

  /// Resources that changed hands: gained by the attacker, lost by the defender.
  Map<String, int> get loot => lootOf(data['loot']);

  static Map<String, int> lootOf(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries)
        if (e.value is num && (e.value as num) > 0)
          e.key.toString(): (e.value as num).round(),
    };
  }

  Map get _mine => _side(isDefender ? 'defender' : 'attacker');
  Map get _theirs => _side(isDefender ? 'attacker' : 'defender');

  Map _side(String key) => (data[key] as Map?) ?? const {};

  static double _num(Object? value, [double fallback = 0]) =>
      value is num ? value.toDouble() : fallback;
}
