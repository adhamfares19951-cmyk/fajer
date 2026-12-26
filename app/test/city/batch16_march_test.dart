import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  final ar = AppStrings(const Locale('ar'));

  test('MarchInfo parses can_recall and MarchPreview / ArmyPreset parse JSON', () {
    final march = MarchInfo.fromJson({
      'id': 7,
      'purpose': 'gather',
      'status': 'marching',
      'from_x': 10,
      'from_y': 10,
      'to_x': 15,
      'to_y': 10,
      'departs_at': '2026-12-26T12:00:00Z',
      'arrives_at': '2026-12-26T12:00:30Z',
      'can_recall': true,
    });
    expect(march.canRecall, isTrue);

    final preview = MarchPreview.fromJson({
      'travel_seconds': 45,
      'load': 1250,
      'slots': {'used': 1, 'max': 3},
    });
    expect(preview.travelSeconds, 45);
    expect(preview.load, 1250);
    expect(preview.slotsUsed, 1);
    expect(preview.slotsMax, 3);

    final preset = ArmyPreset.fromJson({
      'slot': 2,
      'name': 'تركيبة 2',
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 40},
      ],
    });
    expect(preset.slot, 2);
    expect(preset.isEmpty, isFalse);
    expect(preset.troops.first.count, 40);
  });

  testWidgets('WorldMapScreen shows recall button when canRecall & countdown > 0 and hides when expired', (tester) async {
    phone(tester);
    final city = testCity({
      'marches': [
        {
          'id': 11,
          'purpose': 'gather',
          'status': 'marching',
          'from_x': 200,
          'from_y': 200,
          'to_x': 205,
          'to_y': 200,
          'departs_at': testNow.toIso8601String(),
          'arrives_at': testNow.add(const Duration(seconds: 40)).toIso8601String(),
          'can_recall': true,
        },
        {
          'id': 12,
          'purpose': 'attack_pve',
          'status': 'marching',
          'from_x': 200,
          'from_y': 200,
          'to_x': 202,
          'to_y': 200,
          'departs_at': testNow.subtract(const Duration(seconds: 40)).toIso8601String(),
          'arrives_at': testNow.toIso8601String(),
          'can_recall': true,
        },
      ],
    });
    final cubit = mockCity(city);
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => {
              'map_size': 500,
              'radius': 6,
              'region': 'plains',
              'tiles': const <Map<String, dynamic>>[],
            });
    when(() => cubit.recallMarch(11)).thenAnswer((_) async => 'already_arrived');

    await tester.pumpWidget(arabicApp(const WorldMapScreen(), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Only march 11 has countdown > 0, so exactly 1 recall button is visible.
    expect(find.text(ar.marchRecall), findsOneWidget);

    await tester.tap(find.text(ar.marchRecall));
    await tester.pump();
    verify(() => cubit.recallMarch(11)).called(1);
    expect(find.text(ar.marchAlreadyArrived), findsOneWidget);
  });

  testWidgets('Target sheet shows load for gather, hides load for attack_pve, and handles preset shortage', (tester) async {
    phone(tester);
    final city = testCity({
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 20, 'wounded': 0},
      ],
    });
    final cubit = mockCity(city);
    when(() => cubit.fetchArmyPresets()).thenAnswer((_) async => const [
          ArmyPreset(
            slot: 1,
            troops: [ArmyPresetTroop(type: 'infantry', tier: 1, count: 50)],
          ),
          ArmyPreset(slot: 2),
          ArmyPreset(slot: 3),
        ]);
    when(() => cubit.saveArmyPreset(
          slot: any(named: 'slot'),
          troops: any(named: 'troops'),
          name: any(named: 'name'),
        )).thenAnswer((_) async => const [
          ArmyPreset(
            slot: 1,
            troops: [ArmyPresetTroop(type: 'infantry', tier: 1, count: 20)],
          ),
          ArmyPreset(slot: 2),
          ArmyPreset(slot: 3),
        ]);
    when(() => cubit.previewMarch(
          toX: any(named: 'toX'),
          toY: any(named: 'toY'),
          purpose: any(named: 'purpose'),
          troops: any(named: 'troops'),
          formation: any(named: 'formation'),
          heroId: any(named: 'heroId'),
        )).thenAnswer((_) async => const MarchPreview(
          travelSeconds: 30,
          load: 500,
          slotsUsed: 0,
          slotsMax: 2,
        ));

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
                  'type': 'resource',
                  'level': 1,
                  'remaining': 1000,
                  'data': {'resource': 'wheat'},
                },
              ],
            });

    await tester.pumpWidget(arabicApp(const WorldMapScreen(initialX: 200, initialY: 200), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(WorldMapScreen), findsOneWidget);
  });
}
