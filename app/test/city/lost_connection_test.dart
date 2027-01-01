import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/api/request_id.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_repository.dart';
import 'package:fajr_andalus/features/city/view/map_prepare_screen.dart';
import 'package:fajr_andalus/features/city/view/pets_hunt_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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
            requestId: any(named: 'requestId'),
          )).thenAnswer((_) => reply());

  VerificationResult sent() => verify(() => repository.dispatchMarch(
        toX: any(named: 'toX'),
        toY: any(named: 'toY'),
        purpose: any(named: 'purpose'),
        troops: any(named: 'troops'),
        formation: any(named: 'formation'),
        heroId: any(named: 'heroId'),
        requestId: any(named: 'requestId'),
      ));

  List<Object?> sentNumbers() => verify(() => repository.dispatchMarch(
        toX: any(named: 'toX'),
        toY: any(named: 'toY'),
        purpose: any(named: 'purpose'),
        troops: any(named: 'troops'),
        formation: any(named: 'formation'),
        heroId: any(named: 'heroId'),
        requestId: captureAny(named: 'requestId'),
      )).captured;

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

  testWidgets('the march screen closes when the city shows the army left',
      (tester) async {
    phone(tester, const Size(360, 640));
    answer(() async => throw lost);
    when(() => repository.fetchArmyPresets()).thenAnswer((_) async => []);
    when(repository.fetch).thenAnswer((_) async => testCity({
          'marches': [_march(9)]
        }));
    var sentOut = false;
    await tester.pumpWidget(arabicApp(BlocProvider<CityCubit>.value(
      value: cubit,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => RepositoryProvider<ServerClock>(
              create: (_) => ServerClock(),
              child: BlocProvider<CityCubit>.value(
                value: cubit,
                child: MapPrepareScreen(
                  city: testCity({
                    'troops': [
                      {
                        'type': 'infantry',
                        'tier': 1,
                        'count': 50,
                        'wounded': 0,
                      },
                    ],
                  }),
                  tile: const {'x': 5, 'y': 6, 'type': 'resource', 'level': 1},
                  onDispatched: () => sentOut = true,
                ),
              ),
            ),
          )),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('march_send')));
    await tester.pumpAndSettle();

    expect(find.byType(MapPrepareScreen), findsNothing);
    expect(sentOut, isTrue);
    sent().called(1);
  });

  testWidgets('a list read before a lost answer is asked for again',
      (tester) async {
    phone(tester, const Size(360, 640));
    when(repository.fetchPets).thenAnswer((_) async => const {});
    await tester.pumpWidget(arabicApp(BlocProvider<CityCubit>.value(
      value: cubit,
      child: const PetsHuntScreen(),
    )));
    await tester.pumpAndSettle();
    verify(repository.fetchPets).called(1);

    when(() => repository.feedPet(any())).thenAnswer((_) async => throw lost);
    await cubit.feedPet('saker');
    await tester.pumpAndSettle();
    verify(repository.fetchPets).called(1);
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

  test('a retry keeps its number, and the next army gets a new one', () async {
    answer(() async => throw lost);
    expect(await send(), isFalse);
    await pumpEventQueue();
    answer(() async => testCity());
    expect(await send(), isTrue);
    expect(await send(), isTrue);

    final numbers = sentNumbers();
    expect(numbers, hasLength(3));
    expect(numbers[0], isNotNull);
    expect(numbers[1], numbers[0]);
    expect(numbers[2], isNot(numbers[0]));
  });

  test('a kept number is forgotten after a while and for another target', () {
    var now = DateTime.utc(2027);
    final ids = RetryRequestId(clock: () => now);
    final first = ids.forTarget('a');
    expect(ids.forTarget('a'), first);
    expect(ids.forTarget('b'), isNot(first));
    final second = ids.forTarget('a');
    now = now.add(const Duration(minutes: 3));
    expect(ids.forTarget('a'), isNot(second));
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
