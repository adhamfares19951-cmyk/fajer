import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

void main() {
  const s = AppStrings(Locale('ar'));

  final city = City.fromJson({
    'id': 1,
    'name': 'قرطبة',
    'x': 1,
    'y': 1,
    'palace_level': 5,
    'power': 70,
    'kingdom': {'id': 1, 'name': 'قرطبة', 'timezone': 'Asia/Riyadh'},
    'troops': [
      for (final type in ['infantry', 'archer', 'cavalry', 'siege'])
        for (var tier = 1; tier <= 3; tier++)
          {'type': type, 'tier': tier, 'count': 20, 'wounded': 5},
    ],
    'server_time': '2026-12-22T10:00:00+00:00',
  });

  testWidgets('scrolling the army keeps the tabs and the totals in place',
      (tester) async {
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState:
            CityState(city: city, now: DateTime.utc(2026, 12, 22, 10)));
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider<CityCubit>.value(
        value: cubit,
        child: const Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: ArmySheet()),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final tabs = find.byType(GameTabs<ArmyTab>);
    final total =
        find.text(AppStrings.of(tester.element(tabs)).totalTroops);
    final tabsBefore = tester.getRect(tabs);
    final totalBefore = tester.getRect(total);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);

    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(scroll.position.pixels, greaterThan(100));
    expect(tester.getRect(tabs), tabsBefore);
    expect(tester.getRect(total), totalBefore);
    expect(tester.takeException(), isNull);
  });

  test('the first siege engine is called a mangonel', () {
    expect(s.siegeTierName(1), 'منجنيق');
    expect(const AppStrings(Locale('en')).siegeTierName(1), 'Mangonel');
  });
}
