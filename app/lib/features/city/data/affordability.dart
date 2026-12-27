import 'package:equatable/equatable.dart';

import 'city.dart';

enum ShortageKind {
  /// Income fills the gap in [Shortage.wait].
  waiting,

  /// The price is above what the warehouse can hold.
  storageTooSmall,

  /// Nothing comes in, so the amount is never reached.
  noIncome,
}

/// One resource the city is short of, and what it takes to get there.
class Shortage extends Equatable {
  const Shortage({
    required this.resource,
    required this.missing,
    required this.kind,
    this.wait = Duration.zero,
  });

  final String resource;
  final int missing;
  final ShortageKind kind;
  final Duration wait;

  /// Building that fixes it.
  String get building => kind == ShortageKind.storageTooSmall
      ? 'warehouse'
      : producerOf(resource);

  static String producerOf(String resource) => switch (resource) {
        'wheat' => 'farm',
        'wood' => 'sawmill',
        'stone' => 'quarry',
        'iron' => 'iron_mine',
        _ => 'market',
      };

  @override
  List<Object?> get props => [resource, missing, kind, wait];
}

/// What is missing to pay [cost], from the live amounts and the current income.
List<Shortage> shortagesFor(
  Map<String, int> cost,
  Iterable<ResourceStock> stocks,
  double Function(ResourceStock) amountOf,
) {
  final result = <Shortage>[];
  for (final stock in stocks) {
    final price = cost[stock.type] ?? 0;
    final missing = price - amountOf(stock);
    if (price <= 0 || missing <= 0) continue;

    final kind = price > stock.capacity
        ? ShortageKind.storageTooSmall
        : stock.ratePerHour <= 0
            ? ShortageKind.noIncome
            : ShortageKind.waiting;
    result.add(Shortage(
      resource: stock.type,
      missing: missing.ceil(),
      kind: kind,
      wait: kind == ShortageKind.waiting
          ? Duration(seconds: (missing / stock.ratePerHour * 3600).ceil())
          : Duration.zero,
    ));
  }
  return result;
}
