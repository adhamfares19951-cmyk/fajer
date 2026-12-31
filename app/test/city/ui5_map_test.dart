import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/audio/game_audio.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/map_curtain.dart';
import 'package:fajr_andalus/features/city/view/map_hud.dart';
import 'package:fajr_andalus/features/city/view/map_target.dart';
import 'package:fajr_andalus/features/city/view/world_map_iso.dart';
import 'package:fajr_andalus/features/city/view/world_map_marches.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

Map<String, dynamic> _json(
  int id, {
  String purpose = 'attack_pve',
  String status = 'marching',
  int left = 60,
  int? returnsIn,
  int? report,
  bool recall = false,
  List<Map<String, dynamic>>? troops,
}) =>
    {
      'id': id,
      'purpose': purpose,
      'status': status,
      'from_x': 200,
      'from_y': 200,
      'to_x': 210,
      'to_y': 200,
      'departs_at':
          testNow.subtract(const Duration(seconds: 60)).toIso8601String(),
      'arrives_at': testNow.add(Duration(seconds: left)).toIso8601String(),
      'returns_at': returnsIn == null
          ? null
          : testNow.add(Duration(seconds: returnsIn)).toIso8601String(),
      'battle_report_id': report,
      'can_recall': recall,
      'troops': troops,
    };

MarchInfo _march(Map<String, dynamic> json) => MarchInfo.fromJson(json);

Map<String, dynamic> _cityTile(int x, int y,
        {bool mine = false, bool ally = false}) =>
    {
      'id': x * 1000 + y,
      'x': x,
      'y': y,
      'type': 'city',
      'level': 9,
      'data': const <String, dynamic>{},
      'city': {
        'id': 9,
        'name': 'طليطلة',
        'palace_level': 9,
        'power': 900,
        'is_mine': mine,
        'is_ally': ally,
        'alliance_tag': 'QRT',
        'shielded': false,
      },
    };

MockCityCubit _cubit(City city, [List<Map<String, dynamic>> tiles = const []]) {
  final cubit = mockCity(city);
  when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
      .thenAnswer((_) async => {
            'map_size': 500,
            'radius': 6,
            'center_x': 200,
            'center_y': 200,
            'tiles': tiles,
          });
  return cubit;
}

Future<void> _open(WidgetTester tester, CityCubit cubit,
    {Size size = const Size(360, 640),
    Locale locale = const Locale('ar')}) async {
  phone(tester, size);
  await tester.pumpWidget(
      arabicApp(const WorldMapScreen(), cubit: cubit, locale: locale));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('march on the map', () {
    test('goes out, and comes back from where it turned', () {
      final home = WorldMapIso.gridToIso(200, 200);
      final target = WorldMapIso.gridToIso(210, 200);
      final out = MarchMotion.of(_march(_json(1)), testNow);
      expect(out.progress, closeTo(.5, 1e-6));
      expect(out.position, Offset.lerp(home, target, .5));

      // Recalled now, half-way: a minute out, a minute home.
      final back = _march(_json(1, status: 'returning', returnsIn: 60));
      final turned = MarchMotion.of(back, testNow);
      expect((turned.position - Offset.lerp(home, target, .5)!).distance,
          lessThan(1e-6));
      expect(
          MarchMotion.of(back, testNow.add(const Duration(seconds: 60)))
              .position,
          home);
    });

    test('walks as its largest type, or infantry when the server says nothing',
        () {
      expect(marchKind(_march(_json(1))), 'infantry');
      expect(
        marchKind(_march(_json(1, troops: [
          {'type': 'archer', 'tier': 1, 'count': 30},
          {'type': 'cavalry', 'tier': 1, 'count': 20},
          {'type': 'cavalry', 'tier': 2, 'count': 20},
        ]))),
        'cavalry',
      );
      expect(marchKind(_march(_json(1, purpose: 'gather'))), 'gather');
      expect(marchKind(_march(_json(1, purpose: 'rally'))), 'rally');
    });

    test('has its own colour out, to a field and home', () {
      final colors = {
        marchColor(_march(_json(1))),
        marchColor(_march(_json(1, purpose: 'gather'))),
        marchColor(_march(_json(1, status: 'returning', returnsIn: 9))),
      };
      expect(colors, hasLength(3));
    });
  });

  test('news only of what happened: arrival and return, not a recall', () {
    final arriving = _march(_json(1, left: 0));
    final resolved =
        _march(_json(1, left: 0, status: 'returning', returnsIn: 60));
    expect(marchNews([arriving], [resolved], testNow),
        [(resolved, MarchNews.arrived)]);

    final early = _march(_json(2, left: 60));
    final recalled = _march(_json(2, status: 'returning', returnsIn: 60));
    expect(marchNews([early], [recalled], testNow), isEmpty);

    final last = _march(_json(3, status: 'returning', returnsIn: 0));
    expect(marchNews([last], const [], testNow), [(last, MarchNews.home)]);
    expect(marchNews([resolved], [resolved], testNow), isEmpty);
  });

  test('the round buttons stay on screen wherever the city is', () {
    const area = Rect.fromLTRB(4, 80, 356, 520);
    for (final centre in [
      Offset.zero,
      const Offset(360, 0),
      const Offset(0, 640),
      const Offset(360, 640),
      const Offset(180, 300),
    ]) {
      for (var count = 1; count <= 5; count++) {
        final spots = MapActionRing.places(
            centre: centre, area: area, count: count, rtl: true);
        final boxes = [
          for (final at in spots)
            Rect.fromCenter(
              center: at,
              width: MapActionRing.buttonSize.width,
              height: MapActionRing.buttonSize.height,
            ),
        ];
        for (final (i, box) in boxes.indexed) {
          expect(area.inflate(.01).expandToInclude(box), area.inflate(.01),
              reason: '$centre $count');
          for (final other in boxes.skip(i + 1)) {
            final shared = box.intersect(other);
            expect(shared.width > 14 && shared.height > 14, isFalse,
                reason: '$centre $count');
          }
        }
      }
    }
  });

  test('the arrow home shows only while the city is out of view', () {
    const visible = Rect.fromLTRB(0, 80, 360, 560);
    const area = Rect.fromLTRB(90, 120, 270, 500);
    expect(MapHomeArrow.place(const Offset(20, 300), visible, area), isNull);
    final right = MapHomeArrow.place(const Offset(2000, 310), visible, area)!;
    expect(right.at.dx, area.right);
    expect(right.angle, closeTo(0, 1e-6));
    final up = MapHomeArrow.place(const Offset(180, -900), visible, area)!;
    expect(up.at.dy, area.top);
  });

  testWidgets('two marches show, the rest unfold, and recall is the server\'s',
      (tester) async {
    await _open(
      tester,
      _cubit(testCity({
        'x': 200,
        'y': 200,
        'marches': [
          _json(1, recall: true),
          _json(2, purpose: 'gather', status: 'returning', returnsIn: 50),
          _json(3),
        ],
      })),
    );
    expect(find.byKey(const ValueKey('march_row_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('march_row_2')), findsOneWidget);
    expect(find.byKey(const ValueKey('march_row_3')), findsNothing);
    expect(find.text(ar.marchRecall), findsOneWidget);

    await tester.tap(find.byKey(const Key('marches_more')));
    await tester.pump();
    expect(find.byKey(const ValueKey('march_row_3')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back closes the chosen city before the map', (tester) async {
    await _open(
        tester, _cubit(testCity({'x': 230, 'y': 230}), [_cityTile(230, 230)]));
    await tester.tapAt(const Offset(180, 320));
    await tester.pump();
    expect(find.byKey(const Key('map_city_card')), findsOneWidget);
    expect(find.text(ar.scout), findsOneWidget);
    // The side buttons make room.
    expect(find.text(ar.get('map_reports')), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('map_city_card')), findsNothing);
    expect(find.byType(WorldMapScreen), findsOneWidget);
    expect(find.text(ar.get('map_reports')), findsOneWidget);
  });

  testWidgets('the dome over my city goes when the shield ends', (tester) async {
    final city = testCity({
      'x': 230,
      'y': 230,
      'shield_until': '2026-12-23T10:01:00+00:00',
    });
    final tile = _cityTile(230, 230, mine: true);
    (tile['city'] as Map<String, dynamic>)['shielded'] = true;
    final cubit = _cubit(city, [tile]);
    final states = StreamController<CityState>();
    addTearDown(states.close);
    whenListen(cubit, states.stream,
        initialState: CityState(city: city, now: testNow));
    await _open(tester, cubit);

    bool dome() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<WorldMapPainter>()
        .single
        .scene
        .any((item) => item.city?['shielded'] == true);
    expect(dome(), isTrue);

    // The map is not asked again; only the clock moves on.
    states.add(CityState(
        city: city, now: testNow.add(const Duration(seconds: 61))));
    await tester.pump();
    await tester.pump();
    expect(dome(), isFalse);
  });

  for (final locale in AppStrings.supportedLocales) {
    testWidgets(
        'nothing overflows at 360 with large text (${locale.languageCode})',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final cubit = _cubit(
        testCity({
          'x': 200,
          'y': 200,
          'troops': [
            {'type': 'infantry', 'tier': 5, 'count': 1234567, 'wounded': 0},
          ],
          'marches': [_json(1, recall: true), _json(2), _json(3)],
        }),
        [_cityTile(200, 200)],
      );
      await _open(tester, cubit, locale: locale);
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(180, 320));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(AppStrings(locale).get('map_attack')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('march_send')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('the curtain is short, and gone with reduced motion',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester
        .pumpWidget(MaterialApp(navigatorKey: key, home: const Text('city')));
    key.currentState!.push(MapCurtainRoute<void>(
        builder: (_) => const Scaffold(body: Text('map'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('map_curtain')), findsOneWidget);
    // Already built behind the gates.
    expect(find.text('map'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byKey(const Key('map_curtain')), findsNothing);
    key.currentState!.pop();
    await tester.pumpAndSettle();

    final audio = GameAudio(
      storage: MemoryGameFeelStorage(const GameFeelPrefs()),
      backend: SilentAudioBackend(),
    );
    final before = GameAudio.instance;
    GameAudio.setInstance(audio);
    addTearDown(() => GameAudio.setInstance(before));
    await audio.setReducedMotion(true);
    key.currentState!.push(MapCurtainRoute<void>(
        builder: (_) => const Scaffold(body: Text('map'))));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('map_curtain')), findsNothing);
    expect(find.text('map'), findsOneWidget);
  });

  testWidgets('a formation name never breaks inside a word', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final name in [ar.formationName('skirmish'), ar.mapFavorites]) {
      await tester.pumpWidget(arabicApp(Center(
        child: SizedBox(width: 40, child: TwoLineName(name, fontSize: 12)),
      )));
      await tester.pump();
      final text = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text(name), matching: find.byType(RichText)));
      expect(name.contains(' '), isFalse);
      expect(
          text
              .getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: name.length))
              .map((b) => b.top.round())
              .toSet(),
          hasLength(1));
    }
  });
}
