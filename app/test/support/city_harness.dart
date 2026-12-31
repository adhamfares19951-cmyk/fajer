import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

class MockCityCubit extends MockCubit<CityState> implements CityCubit {}

const ar = AppStrings(Locale('ar'));
final testNow = DateTime.utc(2026, 12, 23, 10);

/// A small city; [extra] replaces or adds top-level keys of the server's answer.
City testCity([Map<String, dynamic> extra = const {}]) => City.fromJson({
      'id': 1,
      'name': 'قرطبة',
      'x': 1,
      'y': 1,
      'palace_level': 5,
      'power': 70,
      'kingdom': {'id': 1, 'name': 'قرطبة', 'timezone': 'Asia/Riyadh'},
      'server_time': '2026-12-23T10:00:00+00:00',
      ...extra,
    });

Map<String, dynamic> stock(String type, num amount,
        {num rate = 100, int capacity = 10000}) =>
    {
      'type': type,
      'amount': amount,
      'rate_per_hour': rate,
      'capacity': capacity,
    };

Map<String, dynamic> building(int id, String type, int level,
        {int? plot, Map<String, dynamic>? next}) =>
    {
      'id': id,
      'type': type,
      'plot': plot,
      'level': level,
      'max_level': 25,
      'production_per_hour': 0,
      'next': next,
    };

MockCityCubit mockCity(City city) {
  final cubit = MockCityCubit();
  whenListen(cubit, const Stream<CityState>.empty(),
      initialState: CityState(city: city, now: testNow));
  return cubit;
}

Widget arabicApp(Widget home, {CityCubit? cubit, Locale? locale}) {
  return MaterialApp(
    locale: locale ?? const Locale('ar'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const [
      AppStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    // Test-font glyphs are full squares, about twice as wide as real text.
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(0.5)),
      child: child!,
    ),
    // Below the navigator, as in the app's city route: a sheet or dialog that needs
    // the city has to bring it along.
    home: cubit == null
        ? home
        : BlocProvider<CityCubit>.value(value: cubit, child: home),
  );
}

void phone(WidgetTester tester, [Size size = const Size(400, 800)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}
