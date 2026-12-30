import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/troop_count_field.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/reinforcement/bloc/reinforcement_cubit.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_models.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_repository.dart';
import 'package:fajr_andalus/features/reinforcement/view/send_reinforcement_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockReinforcements extends Mock implements ReinforcementRepository {}

const _refused = ApiException(
    statusCode: 422, code: 'march_cap_exceeded', message: 'refused');

void main() {
  testWidgets('a refused march shows its reason inside the sheet',
      (tester) async {
    phone(tester);
    final city = testCity({
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 90000, 'wounded': 0},
      ],
    });
    final states = StreamController<CityState>.broadcast();
    addTearDown(states.close);
    final idle = CityState(city: city, now: testNow);
    final cubit = MockCityCubit();
    whenListen(cubit, states.stream, initialState: idle);
    when(() => cubit.fetchArmyPresets()).thenAnswer((_) async => const []);
    when(() => cubit.previewMarch(
          toX: any(named: 'toX'),
          toY: any(named: 'toY'),
          purpose: any(named: 'purpose'),
          troops: any(named: 'troops'),
          formation: any(named: 'formation'),
          heroId: any(named: 'heroId'),
        )).thenAnswer((_) async => const MarchPreview(
          travelSeconds: 30,
          load: 0,
          slotsUsed: 0,
          slotsMax: 2,
        ));
    when(() => cubit.dispatchMarch(
          toX: any(named: 'toX'),
          toY: any(named: 'toY'),
          purpose: any(named: 'purpose'),
          troops: any(named: 'troops'),
          formation: any(named: 'formation'),
          heroId: any(named: 'heroId'),
        )).thenAnswer((_) async {
      states.add(CityState(city: city, now: testNow, actionError: _refused));
      return false;
    });
    when(() => cubit.clearActionError()).thenAnswer((_) => states.add(idle));
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => {
              'map_size': 500,
              'radius': 6,
              'region': 'plains',
              'tiles': [
                {
                  'id': 1,
                  'x': 200,
                  'y': 200,
                  'type': 'enemy',
                  'level': 1,
                  'data': {'enemy': 'bandits'},
                },
              ],
            });

    await tester.pumpWidget(arabicApp(
        const WorldMapScreen(initialX: 200, initialY: 200),
        cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('world_map_canvas')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(ar.get('map_attack')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    final send = find.widgetWithText(GameButton,
        '${ar.dispatchMarch} · ${ar.marchPurpose('attack_pve')}');
    await tester.ensureVisible(send);
    await tester.pump();
    await tester.tap(send);
    await tester.pump();
    await tester.pump();

    final error = find.byKey(const ValueKey('march_send_error'));
    expect(error, findsOneWidget);
    expect(tester.widget<Text>(error).data, ar.error('march_cap_exceeded'));
    expect(find.byType(SnackBar), findsNothing);
    verify(() => cubit.clearActionError()).called(1);

    // Changing the army clears the old reason.
    tester.widget<TroopCountField>(find.byType(TroopCountField)).onChanged!(10);
    await tester.pump();
    expect(error, findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a refused reinforcement shows its reason inside the sheet',
      (tester) async {
    phone(tester);
    final repo = _MockReinforcements();
    when(() => repo.fetchTargetCapacity(5)).thenAnswer((_) async =>
        const ReinforcementTargetInfo(
          cityId: 5,
          cityName: 'بلنسية',
          x: 12,
          y: 12,
          embassyLevel: 25,
          capacity: 50000,
          used: 0,
          remaining: 50000,
        ));
    when(() => repo.sendReinforcement(
          targetCityId: any(named: 'targetCityId'),
          troops: any(named: 'troops'),
        )).thenThrow(_refused);
    final send = SendReinforcementCubit(repo)..loadTarget(5);
    addTearDown(send.close);

    await tester.pumpWidget(arabicApp(
      Scaffold(
        body: BlocProvider.value(
          value: send,
          child: const SendReinforcementSheet(
              targetCityId: 5, targetCityName: 'بلنسية'),
        ),
      ),
      cubit: mockCity(testCity({
        'troops': [
          {'type': 'infantry', 'tier': 1, 'count': 90000, 'wounded': 0},
        ],
      })),
    ));
    await tester.pumpAndSettle();
    final field = find.byType(TroopCountField);
    tester.widget<TroopCountField>(field).onChanged!(12000);
    await tester.pump();
    await tester
        .tap(find.byKey(const ValueKey('send_reinforce_submit_btn')));
    await tester.pumpAndSettle();

    final error = find.byKey(const ValueKey('reinforce_send_error'));
    expect(error, findsOneWidget);
    expect(tester.widget<Text>(error).data, ar.error('march_cap_exceeded'));
    expect(find.byType(SnackBar), findsNothing);

    tester.widget<TroopCountField>(field).onChanged!(10);
    await tester.pump();
    expect(error, findsNothing);
  });

  testWidgets('army sheet groups the upkeep and the wounded count',
      (tester) async {
    phone(tester);
    final cubit = mockCity(testCity({
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 5000, 'wounded': 1554},
      ],
      'army': {'upkeep_per_hour': 9027.1},
    }));
    await tester.pumpWidget(arabicApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showArmySheet(context),
          child: const Text('open'),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('9,027'), findsOneWidget);
    expect(find.textContaining('9,027.'), findsNothing);
    // Kit2Tabs shows compact red badge (99+ for >99), and Overview + Heal show exact grouped 1,554.
    expect(find.text('99+'), findsOneWidget);
    expect(find.textContaining('1,554'), findsWidgets);
  });

  testWidgets('alliance member power and honor are grouped', (tester) async {
    phone(tester);
    final cubit = mockCity(testCity());
    when(cubit.fetchMyAlliance).thenAnswer((_) async => {
          'id': 1,
          'name': 'حلف قرطبة',
          'tag': 'QRT',
          'my_rank': 5,
          'my_honor': 1250,
          'members': [
            {
              'id': 1,
              'city_name': 'مدينتي',
              'rank': 5,
              'is_me': true,
              'power': 122679,
              'honor_points': 1250,
            },
          ],
        });
    await tester.pumpWidget(arabicApp(const AllianceScreen(), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Hub shows grouped power & honor, and Members view shows grouped member stats.
    expect(find.textContaining('122,679'), findsOneWidget);
    expect(find.textContaining('122679'), findsNothing);
    expect(find.textContaining('1,250'), findsWidgets);

    await tester.tap(find.text(ar.tabMembers));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('122,679'), findsOneWidget);
    expect(find.textContaining('122679'), findsNothing);
    expect(find.textContaining('1,250'), findsWidgets);
  });

  testWidgets('battle report groups the soldiers of each type',
      (tester) async {
    phone(tester);
    final cubit = mockCity(testCity());
    Map<String, dynamic> side(int initial, int remaining) => {
          'formation': 'balanced',
          'initial_total': initial,
          'remaining_total': remaining,
          'stacks': [
            {
              'type': 'cavalry',
              'tier': 1,
              'initial': initial,
              'remaining': remaining,
            },
          ],
        };
    when(() => cubit.fetchMail(category: any(named: 'category')))
        .thenAnswer((_) async => MailboxData.fromJson({
              'unread': {'total': 0, 'battle': 0, 'scout': 0, 'system': 0},
              'mails': [
                {
                  'id': 1,
                  'category': 'battle',
                  'title': 'قلعة الشمال',
                  'title_key': 'mail_battle_victory',
                  'read_at': '2026-12-23T09:00:00Z',
                  'expires_at': '2027-01-05T10:00:00Z',
                  'data': {
                    'mode': 'pvp',
                    'side': 'attacker',
                    'outcome': 'victory',
                    'winner': 'attacker',
                    'opponent': 'قلعة الشمال',
                    'attacker': side(12345, 12267),
                    'defender': side(2000, 0),
                    'round_log': const [],
                  },
                },
              ],
            }));
    when(() => cubit.markMailRead(any())).thenAnswer((_) async =>
        const MailUnreadCounts(total: 0, battle: 0, scout: 0, system: 0));
    await tester.pumpWidget(arabicApp(const MailScreen(), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.textContaining('قلعة الشمال').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // Summary groups initial and remaining totals with commas.
    expect(find.textContaining('12,345'), findsWidgets);
    expect(find.textContaining('12,267'), findsWidgets);
    expect(find.textContaining('12345'), findsNothing);
    expect(find.textContaining('12267'), findsNothing);

    // Armies tab groups each troop stack's count with commas.
    await tester.tap(find.text(ar.get('report_tab_armies')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('12,267'), findsOneWidget);
    expect(find.textContaining('12267'), findsNothing);
  });
}
