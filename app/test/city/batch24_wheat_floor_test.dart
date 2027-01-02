import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

void main() {
  ResourceStock wheat(num amount, {num rate = -1000}) => ResourceStock(
        type: 'wheat',
        amount: amount.toDouble(),
        ratePerHour: rate.toDouble(),
        capacity: 10000,
      );

  test('a falling wheat stock stops at the protected amount', () {
    final stock = wheat(5000);
    expect(stock.amountAfter(const Duration(hours: 24), floor: 300), 300);
  });

  test('a stock already under the protected amount stays where it is', () {
    final stock = wheat(200);
    expect(stock.amountAfter(const Duration(hours: 24), floor: 300), 200);
  });

  test('a rising stock ignores the floor', () {
    final stock = wheat(1000, rate: 100);
    expect(stock.amountAfter(const Duration(hours: 1), floor: 300), 1100);
  });

  test('one long jump equals many short ones', () {
    final stock = wheat(5000);
    final once = stock.amountAfter(const Duration(hours: 5), floor: 300);

    var amount = 5000.0;
    for (var hour = 0; hour < 5; hour++) {
      amount = ResourceStock(
        type: 'wheat',
        amount: amount,
        ratePerHour: -1000,
        capacity: 10000,
      ).amountAfter(const Duration(hours: 1), floor: 300);
    }

    // 5000 - 1000/h × 5h = 0, so the protected amount (300) is where it stops.
    expect(once, 300);
    expect(amount, once);
  });

  test('other resources still fall to zero', () {
    const stock = ResourceStock(
      type: 'wood',
      amount: 500,
      ratePerHour: -100,
      capacity: 10000,
    );
    expect(stock.amountAfter(const Duration(hours: 24)), 0);
  });

  test('the city state feeds the warehouse amount into wheat', () {
    final city = testCity({
      'resources': [
        stock('wheat', 5000, rate: -1000),
      ],
      'warehouse': {
        'level': 5,
        'capacity': 10000,
        'protected_per_resource': 700,
        'protected_ratio': 0.07,
      },
    });
    final state = CityState(city: city, now: testNow.add(const Duration(hours: 24)));

    expect(state.amountOfType('wheat'), 700);
  });
}
