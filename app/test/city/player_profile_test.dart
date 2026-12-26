import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/features/city/data/player_profile.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/view/player_profile_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

Map<String, dynamic> _json([Map<String, dynamic> extra = const {}]) => {
      'city_id': 9,
      'name': 'AmirB',
      'x': 12,
      'y': 34,
      'palace_level': 7,
      'power': 12500,
      'emir_level': 15,
      'title_key': 'banner_bearer',
      'alliance': {'name': 'فرسان قرطبة', 'tag': 'QRT', 'rank': 4},
      'is_mine': false,
      'is_blocked': false,
      ...extra,
    };

void main() {
  late MockCityCubit cubit;
  bool? result;

  setUp(() {
    cubit = mockCity(testCity());
    result = null;
  });

  Future<void> open(WidgetTester tester) async {
    phone(tester, const Size(360, 640));
    await tester.pumpWidget(arabicApp(
      cubit: cubit,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showPlayerProfile(
              context,
              cityId: 9,
              cityName: 'AmirB',
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  void answer(Map<String, dynamic> json) =>
      when(() => cubit.fetchPlayerProfile(9))
          .thenAnswer((_) async => PlayerProfile.fromJson(json));

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the public facts and the title without its bonus',
      (tester) async {
    answer(_json());
    await open(tester);

    expect(find.text('12,500'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('[QRT] فرسان قرطبة · R4'), findsOneWidget);
    expect(find.text('حامل الراية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('own profile has no report or block', (tester) async {
    answer(_json({'is_mine': true, 'alliance': null, 'title_key': null}));
    await open(tester);

    expect(find.text('بدون تحالف'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_report_btn')), findsNothing);
    expect(find.byKey(const ValueKey('profile_block_btn')), findsNothing);
  });

  testWidgets('blocking asks first and answers true', (tester) async {
    answer(_json());
    when(() => cubit.blockPlayer(9))
        .thenAnswer((_) async => PlayerSettings.fromJson(const {}));
    await open(tester);
    await tapKey(tester, 'profile_block_btn');
    verifyNever(() => cubit.blockPlayer(9));

    await tester.tap(find.text(ar.blockPlayer).last);
    await tester.pumpAndSettle();
    verify(() => cubit.blockPlayer(9)).called(1);
    expect(result, isTrue);
  });

  testWidgets('a blocked player can be unblocked', (tester) async {
    answer(_json({'is_blocked': true}));
    when(() => cubit.unblockPlayer(9))
        .thenAnswer((_) async => PlayerSettings.fromJson(const {}));
    await open(tester);
    expect(find.byKey(const ValueKey('profile_block_btn')), findsNothing);
    await tapKey(tester, 'profile_unblock_btn');

    verify(() => cubit.unblockPlayer(9)).called(1);
    expect(find.text('تم فك الحظر عن «AmirB».'), findsOneWidget);
    expect(result, isFalse);
  });

  testWidgets('reporting sends the chosen reason', (tester) async {
    answer(_json());
    when(() => cubit.reportPlayer(cityId: 9, reason: 'impersonation'))
        .thenAnswer((_) async {});
    await open(tester);
    await tapKey(tester, 'profile_report_btn');
    await tapKey(tester, 'report_reason_impersonation');

    verify(() => cubit.reportPlayer(cityId: 9, reason: 'impersonation'))
        .called(1);
    expect(find.text(ar.get('alliance_chat_reported')), findsOneWidget);
  });

  testWidgets('a failed load can be retried', (tester) async {
    when(() => cubit.fetchPlayerProfile(9))
        .thenThrow(const ApiException(message: 'network'));
    await open(tester);
    expect(find.text(ar.get('error_network')), findsOneWidget);

    answer(_json());
    await tester.tap(find.text(ar.retry));
    await tester.pumpAndSettle();
    expect(find.text('12,500'), findsOneWidget);
  });
}
