import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/city_iso_scene.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/slot_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

Future<void> _loadCairoFonts() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

Widget _app(
  Widget child, {
  required CityCubit cubit,
  Locale locale = const Locale('ar'),
  double textScale = 1.3,
}) =>
    MaterialApp(
      locale: locale,
      theme: AppTheme.dark(),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (ctx, body) => MediaQuery(
        data: MediaQuery.of(ctx)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: Directionality(
          textDirection: locale.languageCode == 'ar'
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: body!,
        ),
      ),
      home: BlocProvider<CityCubit>.value(value: cubit, child: child),
    );

City _batch23City() => testCity({
      'palace_level': 12,
      'resources': [
        stock('wheat', 500000, capacity: 1000000),
        stock('wood', 500000, capacity: 1000000),
        stock('stone', 500000, capacity: 1000000),
        stock('dinar', 500000, capacity: 1000000),
      ],
      'buildings': [
        {
          ...building(1, 'palace', 12),
          'demolish': {
            'can_demolish': false,
            'reason': 'protected',
            'to_level': 11,
            'seconds': 0,
            'refund': <String, int>{},
          },
        },
        {
          ...building(2, 'infantry_camp', 6, next: {
            'level': 7,
            'cost': {'wheat': 4000, 'wood': 4000, 'stone': 800},
            'seconds': 300,
            'power_gain': 15,
          }),
          'demolish': {
            'can_demolish': false,
            'reason': 'protected',
            'to_level': 5,
            'seconds': 0,
            'refund': <String, int>{},
          },
        },
        {
          ...building(3, 'archery_camp', 5, next: {
            'level': 6,
            'cost': {'wheat': 3000, 'wood': 3000, 'stone': 600},
            'seconds': 240,
            'power_gain': 12,
          }),
          'demolish': {
            'can_demolish': true,
            'reason': null,
            'to_level': 4,
            'seconds': 120,
            'refund': {'wheat': 300, 'wood': 300, 'stone': 60, 'dinar': 0},
          },
        },
        building(4, 'cavalry_camp', 7),
        building(5, 'siege_workshop', 4),
        building(6, 'wall', 7),
        {
          ...building(21, 'farm', 5, plot: 1),
          'demolish': {
            'can_demolish': true,
            'reason': null,
            'to_level': 4,
            'seconds': 90,
            'refund': {'wheat': 0, 'wood': 0, 'stone': 0, 'dinar': 0},
          },
        },
      ],
      'plots': [
        {'plot': 1, 'opens_at_palace': 1, 'building_id': 21},
      ],
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 500, 'wounded': 0},
        {'type': 'infantry', 'tier': 2, 'count': 100, 'wounded': 0},
      ],
      'army': {
        'barracks_level': 6,
        'camp_levels': {
          'infantry': 6,
          'archer': 5,
          'cavalry': 7,
          'siege': 4,
        },
        'batch_cap': 3400,
        'batch_caps': {
          'infantry': 3400,
          'archer': 3000,
          'cavalry': 3800,
          'siege': 2600,
        },
        'camp_speed_bonuses': {
          'infantry': 0.06,
          'archer': 0.05,
          'cavalry': 0.07,
          'siege': 0.04,
        },
        'training_speed_by_type': {
          'infantry': 0.06,
          'archer': 0.05,
          'cavalry': 0.07,
          'siege': 0.04,
        },
        'upgrade_time_factor': 1.0,
        'hospital_level': 4,
        'types': [
          {
            'type': 'infantry',
            'camp': 'infantry_camp',
            'base_cost': {'wheat': 5, 'wood': 4, 'stone': 0, 'dinar': 0},
            'load_mult': 1.0,
            'base_stats': {'attack': 10, 'defense': 12, 'hp': 100},
          },
          {
            'type': 'archer',
            'camp': 'archery_camp',
            'base_cost': {'wheat': 4, 'wood': 5, 'stone': 0, 'dinar': 0},
            'load_mult': 0.8,
            'base_stats': {'attack': 14, 'defense': 8, 'hp': 80},
          },
          {
            'type': 'cavalry',
            'camp': 'cavalry_camp',
            'base_cost': {'wheat': 6, 'wood': 3.5, 'stone': 0, 'dinar': 0},
            'load_mult': 1.4,
            'base_stats': {'attack': 12, 'defense': 10, 'hp': 110},
          },
          {
            'type': 'siege',
            'camp': 'siege_workshop',
            'base_cost': {'wheat': 0, 'wood': 8.5, 'stone': 7.5, 'dinar': 3.5},
            'load_mult': 1.8,
            'base_stats': {'attack': 16, 'defense': 6, 'hp': 90},
          },
        ],
        'tiers': [
          {
            'tier': 1,
            'camp_level': 1,
            'barracks': 1,
            'cost_mult': 1.0,
            'seconds': 2.6,
            'power': 0.1,
            'upkeep': 0.02,
            'stat_mult': 1.0,
            'load': 2.5,
          },
          {
            'tier': 2,
            'camp_level': 5,
            'barracks': 5,
            'cost_mult': 2.2,
            'seconds': 4.8,
            'power': 0.2,
            'upkeep': 0.04,
            'stat_mult': 1.6,
            'load': 3.75,
          },
          {
            'tier': 3,
            'camp_level': 10,
            'barracks': 10,
            'cost_mult': 4.8,
            'seconds': 8.8,
            'power': 0.4,
            'upkeep': 0.08,
            'stat_mult': 2.56,
            'load': 5.0,
          },
        ],
      },
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all four military camps are active slots; only prison and wish_house stay inactive', () {
    final activeTypes =
        CityIsoLayout.slots.map((s) => s.type).whereType<String>().toSet();
    expect(
      activeTypes,
      containsAll([
        'infantry_camp',
        'archery_camp',
        'cavalry_camp',
        'siege_workshop',
      ]),
    );
    expect(CityIsoLayout.inactivePads.keys.toSet(), {'prison', 'wish_house'});

    final city = _batch23City();
    for (final camp in City.campBuildingTypes) {
      final slot = CityIsoLayout.slots.firstWhere((s) => s.type == camp);
      final hit = CityIsoScene.hitTest(city, slot.center);
      expect(hit?.type, camp, reason: camp);
    }
  });

  test('ArmyInfo computes upgrade cost diff, time factor, and unit stats from server data', () {
    final army = _batch23City().army;
    // T1 -> T2 infantry (100 units): wheat (5*2.2 - 5*1)*100 = 600, wood (4*2.2 - 4*1)*100 = 480.
    final cost = army.upgradeCost('infantry', 1, 2, 100);
    expect(cost['wheat'], 600);
    expect(cost['wood'], 480);

    // Upgrade seconds: (4.8 - 2.6) * 100 = 220s, the exact difference.
    expect(army.upgradeSeconds(1, 2, 100), 220);

    // Stats for T2 infantry: 10*1.6=16.0, 12*1.6=19.2, 100*1.6=160.0, load=3.75*1=3.75.
    final stats = army.unitStats('infantry', 2);
    expect(stats.attack, closeTo(16.0, 0.01));
    expect(stats.defense, closeTo(19.2, 0.01));
    expect(stats.hp, closeTo(160.0, 0.01));
    expect(stats.load, closeTo(3.75, 0.01));
  });

  testWidgets(
      'Camp page displays stats, locked tier requirement, and troop upgrade flow at 360x640 1.3x (AR & EN)',
      (tester) async {
    await tester.runAsync(_loadCairoFonts);
    phone(tester, const Size(360, 640));

    for (final locale in const [Locale('ar'), Locale('en')]) {
      final s = AppStrings(locale);
      final city = _batch23City();
      final cubit = mockCity(city);
      when(
        () => cubit.upgradeTroops(
          type: any(named: 'type'),
          fromTier: any(named: 'fromTier'),
          toTier: any(named: 'toTier'),
          count: any(named: 'count'),
        ),
      ).thenAnswer((_) async {});

      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: ArmySheet(
              initialTab: ArmyTab.train,
              initialTroopType: 'infantry',
            ),
          ),
          cubit: cubit,
          locale: locale,
          textScale: 1.3,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'initial $locale');

      // Unit stats strip labels are visible.
      expect(find.text(s.statAttack), findsOneWidget);
      expect(find.text(s.statDefense), findsOneWidget);
      expect(find.text(s.statHp), findsOneWidget);
      expect(find.text(s.statLoad), findsOneWidget);

      // Locked tier 3 shows required camp level (10).
      expect(find.text('${s.levelShort} 10'), findsOneWidget);

      // Select Tier 2 (unlocked at infantry_camp Lv5), switch to Upgrade mode, and submit.
      final tier2 = find.text('2');
      await tester.ensureVisible(tier2);
      await tester.tap(tier2);
      await tester.pumpAndSettle();

      final upgradeModeBtn = find.byKey(const ValueKey('camp_mode_upgrade_btn'));
      expect(upgradeModeBtn, findsOneWidget);
      await tester.ensureVisible(upgradeModeBtn);
      await tester.pumpAndSettle();
      await tester.tap(upgradeModeBtn);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'upgrade mode $locale');

      expect(find.byKey(const ValueKey('upgrade_from_tier_1')), findsOneWidget);
      final submitBtn = find.byKey(const ValueKey('upgrade_troops_btn'));
      expect(submitBtn, findsOneWidget);
      await tester.ensureVisible(submitBtn);
      await tester.pumpAndSettle();
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      verify(
        () => cubit.upgradeTroops(
          type: 'infantry',
          fromTier: 1,
          toTier: 2,
          count: any(named: 'count'),
        ),
      ).called(1);
    }
  });

  testWidgets('SlotSheet shows demolish button + confirm dialog only for demolishable buildings',
      (tester) async {
    await tester.runAsync(_loadCairoFonts);
    phone(tester, const Size(360, 640));

    final city = _batch23City();
    final cubit = mockCity(city);
    final archeryBuilding = city.buildingOfType('archery_camp')!;
    when(() => cubit.demolish(archeryBuilding)).thenAnswer((_) async {});

    // Protected building (infantry_camp): demolish button hidden.
    final infantrySlot =
        CityIsoLayout.slots.firstWhere((s) => s.type == 'infantry_camp');
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (ctx) => Scaffold(
            body: SlotSheet(
              slot: infantrySlot,
              hostContext: ctx,
              fullScreen: true,
            ),
          ),
        ),
        cubit: cubit,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('demolish_building_btn')), findsNothing);

    // Demolishable building (archery_camp): shows button, confirms, calls cubit.demolish.
    final archerySlot =
        CityIsoLayout.slots.firstWhere((s) => s.type == 'archery_camp');
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (ctx) => Scaffold(
            body: SlotSheet(
              slot: archerySlot,
              hostContext: ctx,
              fullScreen: true,
            ),
          ),
        ),
        cubit: cubit,
      ),
    );
    await tester.pumpAndSettle();

    final demolishBtn = find.byKey(const ValueKey('demolish_building_btn'));
    expect(demolishBtn, findsOneWidget);
    await tester.ensureVisible(demolishBtn);
    await tester.tap(demolishBtn);
    await tester.pumpAndSettle();

    expect(find.text(ar.demolishConfirmTitle), findsOneWidget);
    await tester.tap(find.text(ar.demolish));
    await tester.pumpAndSettle();

    verify(() => cubit.demolish(archeryBuilding)).called(1);
  });

  testWidgets('Palace any_camp prerequisite is satisfied when any camp meets the required level',
      (tester) async {
    phone(tester, const Size(360, 640));
    final city = testCity({
      'palace_level': 7,
      'resources': [
        stock('wheat', 500000, capacity: 1000000),
        stock('wood', 500000, capacity: 1000000),
        stock('stone', 500000, capacity: 1000000),
      ],
      'buildings': [
        building(1, 'palace', 7, next: {
          'level': 8,
          'cost': {'wheat': 5000, 'wood': 5000, 'stone': 5000},
          'seconds': 1800,
          'power_gain': 250,
          'requires_buildings': {'wall': 7, 'any_camp': 7},
        }),
        building(2, 'wall', 7),
        building(3, 'infantry_camp', 3),
        building(4, 'cavalry_camp', 7),
      ],
    });
    final cubit = mockCity(city);
    final palaceSlot = CityLayout.slots.firstWhere((s) => s.type == 'palace');

    await tester.pumpWidget(
      arabicApp(
        Builder(
          builder: (ctx) => Scaffold(
            body: SlotSheet(slot: palaceSlot, hostContext: ctx),
          ),
        ),
        cubit: cubit,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(ar.needsBuilding('any_camp', 7)), findsNothing);
    expect(find.text(ar.needsBuilding('wall', 7)), findsNothing);
  });
}
