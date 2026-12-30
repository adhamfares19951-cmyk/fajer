import 'dart:io';
import 'dart:ui' as ui;

import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

/// Opt-in pictures of the map screens (19–22) at 360x640, skipped in a normal run:
///   flutter test --dart-define=RENDER_PREVIEW=true test/city/ui5_map_preview_test.dart
const _runPreview = bool.fromEnvironment('RENDER_PREVIEW');
const _previewDir = String.fromEnvironment('PREVIEW_DIR',
    defaultValue: '../screenshots/preview');

Map<String, dynamic> _tile(int x, int y, String type, int level,
        {Map<String, dynamic> data = const {}, Map<String, dynamic>? city}) =>
    {
      'id': x * 1000 + y,
      'x': x,
      'y': y,
      'type': type,
      'level': level,
      'remaining': 185000,
      'data': data,
      'city': city,
    };

Map<String, dynamic> _city(int id, String name, int palace,
        {bool mine = false, bool ally = false, bool shielded = false}) =>
    {
      'id': id,
      'name': name,
      'palace_level': palace,
      'power': 128400,
      'is_mine': mine,
      'is_ally': ally,
      'alliance_tag': ally ? 'FJR' : 'QRT',
      'shielded': shielded,
    };

final _tiles = [
  _tile(100, 100, 'city', 12, city: _city(1, 'غرناطة', 12, mine: true)),
  _tile(103, 101, 'enemy', 4, data: {'enemy_key': 'bandits'}),
  _tile(100, 102, 'resource', 5, data: {'resource': 'wood'}),
  _tile(103, 105, 'city', 9, city: _city(2, 'فرسان إشبيلية', 9, ally: true)),
  _tile(97, 98, 'city', 17, city: _city(3, 'طليطلة', 17, shielded: true)),
  _tile(102, 97, 'resource', 2, data: {'resource': 'iron'}),
  _tile(104, 103, 'big_raider_camp', 3),
  _tile(100, 105, 'enemy', 11, data: {'enemy_key': 'coastal_pirates'}),
  _tile(96, 101, 'enemy', 7, data: {'enemy_key': 'mountain_raiders'}),
];

Map<String, dynamic> _march(int id, String purpose, String status, int x, int y,
        {bool recall = false}) =>
    {
      'id': id,
      'purpose': purpose,
      'status': status,
      'from_x': 100,
      'from_y': 100,
      'to_x': x,
      'to_y': y,
      'departs_at':
          testNow.subtract(const Duration(minutes: 4)).toIso8601String(),
      'arrives_at': testNow
          .add(Duration(minutes: status == 'returning' ? -1 : 5))
          .toIso8601String(),
      'returns_at': status == 'returning'
          ? testNow.add(const Duration(minutes: 3)).toIso8601String()
          : null,
      'can_recall': recall,
    };

void main() {
  for (final (lang, size) in [('ar', 1.0), ('ar', 1.3), ('en', 1.3)]) {
    testWidgets('map $lang $size', skip: !_runPreview, (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = size;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final cairo = FontLoader(AppTheme.fontFamily);
      for (final w in ['Regular', 'Bold', 'Black']) {
        cairo.addFont(rootBundle.load('assets/fonts/Cairo-$w.ttf'));
      }
      await cairo.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();

      final cubit = mockCity(testCity({
        'x': 100,
        'y': 100,
        'palace_level': 15,
        'resources': [
          for (final (i, r)
              in ['wheat', 'wood', 'stone', 'dinar', 'iron'].indexed)
            {
              'type': r,
              'amount': 48200 + i * 913000,
              'rate_per_hour': 900,
              'capacity': 2000000,
              'updated_at': testNow.toIso8601String(),
            },
        ],
        'troops': [
          for (final (t, tier, n) in [
            ('infantry', 3, 18400),
            ('cavalry', 2, 9200),
            ('archer', 3, 12100),
            ('siege', 1, 6800),
          ])
            {'type': t, 'tier': tier, 'count': n, 'wounded': 0},
        ],
        'marches': [
          _march(1, 'attack_pve', 'marching', 103, 101, recall: true),
          _march(2, 'gather', 'returning', 100, 102),
          _march(3, 'rally', 'marching', 104, 103),
        ],
      }));
      when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
          .thenAnswer((_) async => {
                'map_size': 500,
                'radius': 6,
                'center_x': 100,
                'center_y': 100,
                'tiles': _tiles,
              });
      when(() => cubit.previewMarch(
            toX: any(named: 'toX'),
            toY: any(named: 'toY'),
            purpose: any(named: 'purpose'),
            troops: any(named: 'troops'),
            formation: any(named: 'formation'),
            heroId: any(named: 'heroId'),
          )).thenAnswer((_) async => MarchPreview.fromJson(const {
            'travel_seconds': 48,
            'load': 116250,
            'slots_used': 3,
            'slots_max': 4,
            'your_power': 9820,
            'recommended_power': 7400,
            'difficulty': 'easy',
          }));

      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: BlocProvider<CityCubit>.value(
          value: cubit,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(lang),
            theme: AppTheme.dark(),
            supportedLocales: AppStrings.supportedLocales,
            localizationsDelegates: const [
              AppStrings.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const WorldMapScreen(),
          ),
        ),
      ));

      Future<void> snap(String name) async {
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 150)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image =
            await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
        final bytes = await tester
            .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
        Directory(_previewDir).createSync(recursive: true);
        File('$_previewDir/ui5_${name}_${lang}_$size.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      }

      Future<void> tapTile(int x, int y) async {
        final canvas = find.byKey(const Key('world_map_canvas'));
        await tester.tapAt(WorldMapViewport.toScreen(
          x: x.toDouble(),
          y: y.toDouble(),
          viewport: tester.getSize(canvas),
          cameraX: 100,
          cameraY: 100,
          scale: WorldMapViewport.startScale,
        ));
        await tester.pump();
      }

      final s = AppStrings(Locale(lang));
      await snap('19_map');
      await tester.tap(find.text(s.get('map_search_short')).last);
      await tester.pump();
      await snap('19_search');
      await tester.tap(find.text(s.get('map_search_short')).last);
      await tester.pump();
      await tapTile(97, 98);
      await snap('20_city');
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tapTile(103, 105);
      await snap('20_ally');
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tapTile(100, 102);
      await snap('21_field');
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tapTile(103, 101);
      await snap('21_enemy');
      await tester.tap(find.text(s.get('map_attack')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await snap('22_prepare');
      expect(tester.takeException(), isNull);
    });
  }
}
