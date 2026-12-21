import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:flutter_test/flutter_test.dart';

/// Must agree with the server's Formulas::accrue (server/tests/Unit/FormulasTest.php).
void main() {
  ResourceStock stock(double amount, double rate, int capacity) => ResourceStock(
        type: 'wheat',
        amount: amount,
        ratePerHour: rate,
        capacity: capacity,
      );

  test('grows by rate over time', () {
    expect(stock(1000, 100, 5000).amountAfter(const Duration(hours: 1)), closeTo(1100, 0.001));
    expect(stock(1000, 100, 5000).amountAfter(const Duration(minutes: 30)), closeTo(1050, 0.001));
  });

  test('stops at capacity', () {
    expect(stock(4990, 100, 5000).amountAfter(const Duration(hours: 1)), 5000);
  });

  test('never cuts a stock already above capacity', () {
    expect(stock(9000, 100, 5000).amountAfter(const Duration(hours: 1)), 9000);
  });

  test('negative rate goes down but never below zero', () {
    expect(stock(1000, -100, 5000).amountAfter(const Duration(minutes: 30)), closeTo(950, 0.001));
    expect(stock(50, -100, 5000).amountAfter(const Duration(hours: 1)), 0);
  });

  test('negative elapsed time changes nothing', () {
    expect(stock(1000, 100, 5000).amountAfter(const Duration(seconds: -30)), 1000);
  });

  test('parses the server JSON', () {
    final city = City.fromJson({
      'id': 1,
      'name': 'قلعة الفجر',
      'x': 120,
      'y': 300,
      'palace_level': 1,
      'power': 120,
      'kingdom': {'id': 1, 'name': 'قرطبة', 'timezone': 'Asia/Riyadh'},
      'resources': [
        {'type': 'wheat', 'amount': 5000, 'rate_per_hour': 100, 'capacity': 100000},
      ],
      'buildings': [
        {'id': 1, 'type': 'palace', 'plot': null, 'level': 1, 'production_per_hour': 0},
        {'id': 3, 'type': 'farm', 'plot': 1, 'level': 1, 'production_per_hour': 100},
      ],
      'server_time': '2026-12-13T10:00:00+00:00',
    });

    expect(city.kingdomName, 'قرطبة');
    expect(city.resources.single.ratePerHour, 100);
    expect(city.buildings.first.plot, isNull);
    expect(city.buildings.last.plot, 1);
    expect(city.serverTime.toUtc(), DateTime.utc(2026, 12, 13, 10));
  });
}
