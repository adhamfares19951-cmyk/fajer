import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _Repository extends Mock implements CityRepository {}

Map<String, dynamic> _march(int id) => {
      'id': id,
      'purpose': 'gather',
      'status': 'outbound',
      'from_x': 1,
      'from_y': 1,
      'to_x': 5,
      'to_y': 6,
      'departs_at': '2026-12-23T10:00:00+00:00',
      'arrives_at': '2099-12-23T10:05:00+00:00',
    };

void main() {
  const lost = ApiException(message: 'network');
  late _Repository repository;
  late CityCubit cubit;

  Future<bool> send() =>
      cubit.dispatchMarch(toX: 5, toY: 6, purpose: 'gather', troops: const []);

  void answer(Future<City> Function() reply) =>
      when(() => repository.dispatchMarch(
            toX: any(named: 'toX'),
            toY: any(named: 'toY'),
            purpose: any(named: 'purpose'),
            troops: any(named: 'troops'),
            formation: any(named: 'formation'),
            heroId: any(named: 'heroId'),
          )).thenAnswer((_) => reply());

  VerificationResult sent() => verify(() => repository.dispatchMarch(
        toX: any(named: 'toX'),
        toY: any(named: 'toY'),
        purpose: any(named: 'purpose'),
        troops: any(named: 'troops'),
        formation: any(named: 'formation'),
        heroId: any(named: 'heroId'),
      ));

  setUp(() async {
    repository = _Repository();
    cubit = CityCubit(repository: repository, clock: ServerClock());
    when(repository.fetch).thenAnswer((_) async => testCity());
    await cubit.load();
  });

  tearDown(() => cubit.close());

  test('an army whose answer was lost is shown, and is not sent twice',
      () async {
    answer(() async => throw lost);
    when(repository.fetch).thenAnswer((_) async => testCity({
          'marches': [_march(9)]
        }));
    expect(await send(), isFalse);
    await pumpEventQueue();
    expect(cubit.state.city!.marches.single.id, 9);
    expect(cubit.state.actionError?.isNetwork, isTrue);

    expect(await send(), isTrue);
    sent().called(1);
  });

  test('an army that never left can be sent again', () async {
    answer(() async => throw lost);
    expect(await send(), isFalse);
    await pumpEventQueue();
    answer(() async => testCity({
          'marches': [_march(9)]
        }));
    expect(await send(), isTrue);
    sent().called(2);
  });

  test('nothing is sent until the true city is known again', () async {
    answer(() async => throw lost);
    when(repository.fetch).thenAnswer((_) async => throw lost);
    await send();
    await pumpEventQueue();
    await send();
    await cubit.claimDailyChest();
    sent().called(1);
    verifyNever(() => repository.claimEmirChest(any()));
    expect(cubit.state.actionError?.isNetwork, isTrue);
  });
}
