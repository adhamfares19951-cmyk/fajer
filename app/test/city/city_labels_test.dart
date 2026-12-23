import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/city_label_layout.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const s = AppStrings(Locale('ar'));
  const viewport = Size(360, 640);

  final city = City.fromJson({
    'id': 1,
    'name': 'قرطبة',
    'x': 1,
    'y': 1,
    'palace_level': 2,
    'power': 70,
    'kingdom': {'id': 1, 'name': 'قرطبة', 'timezone': 'Asia/Riyadh'},
    'resources': const [],
    'buildings': const [
      {'id': 1, 'type': 'barracks', 'plot': null, 'level': 3, 'max_level': 25, 'production_per_hour': 0},
    ],
    'plots': const [],
    'catalog': const [
      {
        'type': 'forge',
        'max_level': 25,
        'unlock_palace': 6,
        'on_plot': false,
        'build_cost': {'wheat': 1},
        'build_seconds': 60,
      },
    ],
    'server_time': '2026-12-22T10:00:00+00:00',
  });

  // Every glyph of the test font is a full square, about twice as wide as real Arabic
  // text; [textScale] brings the labels back to the width they have on a phone.
  Future<List<CitySlot>> pump(WidgetTester tester,
      {double textScale = 1}) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tapped = <CitySlot>[];
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        // The real app is right-to-left, which puts the gifts column on the left.
        child: Directionality(
            textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(
        body: CityScene(
          state: CityState(city: city, now: DateTime.utc(2026, 12, 22, 10)),
          onTapSlot: tapped.add,
        ),
      ),
    ));
    await tester.pump();
    return tapped;
  }

  TransformationController cameraOf(WidgetTester tester) => tester
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!;

  final barracks = s.building('barracks');
  final forgeLocked = s.opensAtPalace(6);

  testWidgets('Opening zoom shows badges only, without names or unlock hints',
      (tester) async {
    await pump(tester);
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsWidgets);
    expect(find.text(barracks), findsNothing);
    expect(find.text(forgeLocked), findsNothing);
  });

  testWidgets('Names appear from 1.4x, below the building base, at 12sp',
      (tester) async {
    await pump(tester, textScale: 0.5);
    final slot = CityLayout.slots.firstWhere((x) => x.type == 'barracks');
    final pad = CityScene.canvasPadding(viewport);

    void zoom(double factor) {
      final scale = CityScene.startScaleFor(viewport) * factor;
      final p = (slot.center + pad) * scale;
      cameraOf(tester).value = Matrix4.diagonal3Values(scale, scale, scale)
        ..setEntry(0, 3, 180 - p.dx)
        ..setEntry(1, 3, 300 - p.dy);
    }

    zoom(1.35);
    await tester.pump();
    expect(find.text(barracks), findsNothing);

    zoom(1.45);
    await tester.pump();
    expect(find.text(barracks), findsOneWidget);
    expect(find.text(forgeLocked), findsOneWidget);
    expect(tester.widget<Text>(find.text(barracks)).style!.fontSize, 12);
    // The base of the building stands at y = 300 on the screen.
    expect(
        tester.getTopLeft(find.text(barracks)).dy, greaterThanOrEqualTo(300));
  });

  testWidgets('A tap shows the name at any zoom, and opens the place',
      (tester) async {
    final tapped = await pump(tester);

    await tester.tap(find.text('3'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tapped.single.type, 'barracks');
    expect(find.text(barracks), findsOneWidget);
  });

  testWidgets('Pinching can zoom in well past 1.8x the opening zoom',
      (tester) async {
    await pump(tester);
    final start = CityScene.startScaleFor(viewport);
    for (var i = 0; i < 2; i++) {
      final a = await tester.startGesture(const Offset(170, 320), pointer: 1);
      final b = await tester.startGesture(const Offset(190, 320), pointer: 2);
      for (var k = 0; k < 10; k++) {
        await a.moveBy(const Offset(-8, 0));
        await b.moveBy(const Offset(8, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await tester.pump(const Duration(milliseconds: 400));
    }
    final scale = cameraOf(tester).value.entry(0, 0);
    expect(scale, greaterThan(start * 2.5));
    expect(scale, lessThanOrEqualTo(CityScene.maxScale + 0.001));
  });

  testWidgets('Labels never overlap, at the gate and everywhere else',
      (tester) async {
    await pump(tester);
    final pad = CityScene.canvasPadding(viewport);
    final start = CityScene.startScaleFor(viewport);
    var named = 0;

    for (final slot in CityLayout.slots) {
      for (final factor in [1.0, 1.4, 1.7, 2.2]) {
        final scale = start * factor;
        final p = (slot.center + pad) * scale;
        cameraOf(tester).value = Matrix4.diagonal3Values(scale, scale, scale)
          ..setEntry(0, 3, 180 - p.dx)
          ..setEntry(1, 3, 330 - p.dy);
        await tester.pump();

        final rects = tester
            .renderObjectList<RenderBox>(find.byWidgetPredicate(
                (w) => w.runtimeType.toString() == '_SlotLabel'))
            .map((box) => box.localToGlobal(Offset.zero) & box.size)
            .toList();
        if (factor > 1) named += rects.where((r) => r.width > 30).length;
        for (var a = 0; a < rects.length; a++) {
          for (var b = a + 1; b < rects.length; b++) {
            expect(rects[a].overlaps(rects[b]), isFalse,
                reason: '${rects[a]} and ${rects[b]} at zoom $factor');
          }
        }
      }
    }
    expect(named, greaterThan(0));
  });

  test('A crowded label moves, then loses its name, then hides', () {
    LabelRequest at(double y, int priority) => LabelRequest(
          anchor: Offset(100, y),
          badge: const Size(16, 16),
          full: const Size(120, 20),
          priority: priority,
        );

    // The built place (priority 1) keeps its spot; the locked one moves down.
    final two = layoutLabels([at(50, 3), at(50, 1)]);
    expect(two[1], (display: LabelDisplay.full, dy: 0.0));
    expect(two[0].display, LabelDisplay.full);
    expect(two[0].dy, 24);

    // No room for the name: the badge fits beside the wall of obstacles.
    final narrow = layoutLabels([
      at(50, 1)
    ], obstacles: const [
      Rect.fromLTRB(0, 0, 80, 200),
      Rect.fromLTRB(120, 0, 200, 200),
    ]);
    expect(narrow.single.display, LabelDisplay.badge);

    final none = layoutLabels([at(50, 1)],
        obstacles: const [Rect.fromLTRB(0, 0, 200, 200)]);
    expect(none.single.display, LabelDisplay.hidden);
  });
}
