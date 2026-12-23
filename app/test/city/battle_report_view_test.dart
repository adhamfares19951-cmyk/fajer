import 'package:fajr_andalus/features/city/data/battle_report_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> report(String? side, String winner, {String? outcome}) =>
      {
        'side': side,
        'winner': winner,
        'outcome': outcome,
        'opponent': 'إشبيلية',
        'xp_gained': 40,
        'loot': {'wheat': 120, 'wood': 0},
        'attacker': {
          'initial_power': 500,
          'remaining_power': 100,
          'wounded_total': 30,
          'dead_total': 12,
        },
        'defender': {
          'initial_power': 800,
          'remaining_power': 700,
          'wounded_total': 9,
          'dead_total': 0,
        },
      };

  test('a defender who held the city reads a victory with his own numbers', () {
    final view = BattleReportView(report('defender', 'defender'));
    expect(view.outcome, 'victory');
    expect(view.myStartPower, 800);
    expect(view.theirEndPower, 100);
    expect(view.myWounded, 9);
    expect(view.xpGained, 0);
    expect(view.myPowerIn({'attacker_power': 1, 'defender_power': 2}), 2);
  });

  test('a defender who lost reads a defeat', () {
    expect(BattleReportView(report('defender', 'attacker')).outcome, 'defeat');
  });

  test('the attacker reads the opposite', () {
    expect(BattleReportView(report('attacker', 'defender')).outcome, 'defeat');
    final won = BattleReportView(report('attacker', 'attacker'));
    expect(won.won, isTrue);
    expect(won.xpGained, 40);
    expect(won.loot, {'wheat': 120});
  });

  test('the result from the server wins, and a draw is a draw for both', () {
    expect(
      BattleReportView(report('defender', 'attacker', outcome: 'draw')).draw,
      isTrue,
    );
    expect(BattleReportView(report('defender', 'draw')).draw, isTrue);
  });

  test('a free simulation has no side: the player attacks', () {
    expect(BattleReportView(report(null, 'attacker')).won, isTrue);
  });
}
