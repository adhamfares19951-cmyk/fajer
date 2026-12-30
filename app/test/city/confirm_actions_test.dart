import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/confirm_dialog.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/shop_vip_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

Map<String, dynamic> _alliance({required int myRank, required int others}) => {
      'tag': 'QRT',
      'name': 'فرسان قرطبة',
      'my_rank': myRank,
      'my_honor': 120,
      'rejoin_cooldown_hours': 36,
      'members': [
        {'id': 1, 'city_name': 'مدينتي', 'rank': myRank, 'is_me': true},
        for (var i = 0; i < others; i++)
          {'id': 10 + i, 'city_name': 'رندة', 'rank': 1, 'is_me': false},
      ],
    };

void main() {
  const s = AppStrings(Locale('ar'));

  Future<_MockCityCubit> pumpAlliance(
      WidgetTester tester, Map<String, dynamic> detail) async {
    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: const CityState());
    when(cubit.fetchMyAlliance).thenAnswer((_) async => detail);
    when(cubit.leaveAlliance).thenAnswer((_) async => false);
    when(() => cubit.kickAllianceMember(any())).thenAnswer((_) async => null);
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider<CityCubit>.value(
          value: cubit, child: const AllianceScreen()),
    ));
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('only the red button confirms', (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    bool? answer;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => answer = await confirmAction(context,
              title: 'عنوان', message: 'رسالة', confirmLabel: 'تنفيذ'),
          child: const Text('open'),
        ),
      ),
    ));

    Future<bool?> ask(Future<void> Function() close) async {
      answer = null;
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await close();
      await tester.pumpAndSettle();
      return answer;
    }

    final cancel = find.text(AppStrings.of(tester.element(find.text('open')))
        .cancel);
    expect(await ask(() => tester.tap(cancel)), isFalse);
    expect(await ask(() => tester.tapAt(const Offset(5, 5))), isFalse);
    expect(await ask(() => tester.tap(find.text('تنفيذ'))), isTrue);
  });

  testWidgets('leaving names the wait and does nothing on cancel',
      (tester) async {
    final cubit = await pumpAlliance(tester, _alliance(myRank: 1, others: 1));
    final l = AppStrings.of(tester.element(find.byType(AllianceScreen)));

    await tester.tap(find.text(l.allianceManage));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.exit_to_app));
    await tester.pumpAndSettle();
    expect(find.textContaining('36'), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    verifyNever(cubit.leaveAlliance);

    await tester.tap(find.byIcon(Icons.exit_to_app));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.leaveAlliance).last);
    await tester.pumpAndSettle();
    verify(cubit.leaveAlliance).called(1);
  });

  testWidgets('the last member is told the alliance is disbanded',
      (tester) async {
    await pumpAlliance(tester, _alliance(myRank: 5, others: 0));
    final l = AppStrings.of(tester.element(find.byType(AllianceScreen)));

    await tester.tap(find.text(l.allianceManage));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.exit_to_app));
    await tester.pumpAndSettle();
    expect(find.text(l.get('disband_alliance')), findsNWidgets(3));
  });

  testWidgets('kicking asks first', (tester) async {
    final cubit = await pumpAlliance(tester, _alliance(myRank: 5, others: 1));
    final l = AppStrings.of(tester.element(find.byType(AllianceScreen)));

    await tester.tap(find.text(l.tabMembers));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.byType(GameDialog), findsOneWidget);
    expect(find.text(l.promoteR4), findsOneWidget);
    expect(find.text(l.demoteR1), findsNothing, reason: 'already R1');
    await tester.tap(find.text(l.kick));
    await tester.pumpAndSettle();
    verifyNever(() => cubit.kickAllianceMember(any()));
    await tester.tap(find.text(l.kick).last);
    await tester.pumpAndSettle();
    verify(() => cubit.kickAllianceMember(10)).called(1);
  });

  testWidgets('deleting the account shows the shared buttons and cancels',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: const CityState());
    when(cubit.fetchShop).thenAnswer((_) async => <String, dynamic>{});
    when(() => cubit.deleteAccount(any())).thenAnswer((_) async => false);
    final auth = _MockAuthCubit();
    whenListen(auth, const Stream<AuthState>.empty(),
        initialState: const AuthState());
    await tester.pumpWidget(MaterialApp(
      home: MultiBlocProvider(
        providers: [
          BlocProvider<CityCubit>.value(value: cubit),
          BlocProvider<AuthCubit>.value(value: auth),
        ],
        child: const ShopVipScreen(initialTab: ShopVipTab.account),
      ),
    ));
    await tester.pumpAndSettle();
    final l = AppStrings.of(tester.element(find.byType(ShopVipScreen)));

    await tester.tap(find.text(l.deleteAccount).last);
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmButtons), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmButtons), findsNothing);
    verifyNever(() => cubit.deleteAccount(any()));
  });

  test('no confirmation text is left with an empty place', () {
    final text = s.fillAll('leave_confirm',
        {'tag': 'A', 'name': 'B', 'honor': 1, 'hours': 24});
    expect(text, isNot(contains('{')));
  });
}
