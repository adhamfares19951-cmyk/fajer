import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/features/auth/bloc/auth_cubit.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/shield_dialog.dart';
import 'package:fajr_andalus/features/city/view/shop_vip_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockAuth extends MockCubit<AuthState> implements AuthCubit {}

City shieldCity({String? readyAt, int owned = 0}) => testCity({
      'gold': 1000,
      'shield': {
        'purchase_ready_at': readyAt,
        'tiers': [
          {'key': '8h', 'hours': 8, 'gold': 150, 'owned': owned},
          {'key': '3d', 'hours': 72, 'gold': 900, 'owned': 0},
        ],
      },
    });

void main() {
  Future<MockCityCubit> open(WidgetTester tester, City city) async {
    phone(tester);
    final cubit = mockCity(city);
    when(() => cubit.activateShield(any(), fromBag: any(named: 'fromBag')))
        .thenAnswer((_) async {});
    await tester.pumpWidget(arabicApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showShieldDialog(context, city, testNow),
          child: const Text('open'),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('an attack or a scout asks before it ends a running shield',
      (tester) async {
    phone(tester);
    final answers = <bool>[];
    Future<void> ask(String? shieldUntil) async {
      await tester.pumpWidget(RepositoryProvider(
        key: UniqueKey(),
        create: (_) => ServerClock(),
        child: arabicApp(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => answers.add(
                  await confirmShieldLoss(context, confirmLabel: 'هجوم')),
              child: const Text('open'),
            ),
          ),
          cubit: mockCity(testCity({'shield_until': shieldUntil})),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await ask(null);
    expect(answers, [true]);

    await ask('2099-01-01T00:00:00+00:00');
    expect(find.text(ar.shieldLossBody), findsOneWidget);
    await tester.tap(find.text(ar.cancel));
    await tester.pumpAndSettle();
    expect(answers, [true, false]);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('هجوم'));
    await tester.pumpAndSettle();
    expect(answers, [true, false, true]);
  });

  testWidgets('prices come from the server and gold buys a shield',
      (tester) async {
    final cubit = await open(tester, shieldCity());
    expect(find.textContaining('900'), findsOneWidget);
    expect(find.textContaining(ar.shieldUse), findsNothing);

    await tester.tap(find.textContaining('150'));
    await tester.pumpAndSettle();
    verifyNever(() => cubit.activateShield(any(), fromBag: false));
    await tester.tap(find.text(ar.get('spend_gold_confirm')));
    await tester.pumpAndSettle();
    verify(() => cubit.activateShield('8h', fromBag: false)).called(1);
  });

  testWidgets('during the cooldown only shields from the bag work',
      (tester) async {
    final cubit = await open(
        tester, shieldCity(readyAt: '2026-12-23T15:00:00+00:00', owned: 2));
    expect(find.text(ar.shieldNextPurchase(ar.formatClock(const Duration(hours: 5)))), findsOneWidget);

    await tester.tap(find.textContaining('150'), warnIfMissed: false);
    await tester.pumpAndSettle();
    verifyNever(() => cubit.activateShield(any(), fromBag: false));

    await tester.tap(find.textContaining(ar.shieldUse));
    await tester.pumpAndSettle();
    verify(() => cubit.activateShield('8h', fromBag: true)).called(1);
  });

  test('a shield in a chest is a reward line', () {
    expect(
      Reward.fromJson(const {
        'items': {'shield_8h': 1}
      }).lines,
      const [RewardLine(RewardKind.item, 1, key: 'shield_8h')],
    );
    expect(ar.itemName('shield_8h'), ar.shieldTier('8h'));
  });

  for (final enabled in [false, true]) {
    testWidgets('real-money products: billing_enabled=$enabled',
        (tester) async {
      phone(tester);
      final cubit = mockCity(testCity());
      when(cubit.fetchShop).thenAnswer((_) async => {
            'billing_enabled': enabled,
            'billing_mode': 'google_play',
            'products': [
              {'id': 'gold_small', 'price_usd': 0.99, 'gold': 100},
            ],
          });
      final auth = _MockAuth();
      whenListen(auth, const Stream<AuthState>.empty(),
          initialState: const AuthState());
      await tester.pumpWidget(arabicApp(
        BlocProvider<AuthCubit>.value(
            value: auth, child: const ShopVipScreen()),
        cubit: cubit,
      ));
      await tester.pumpAndSettle();
      expect(find.text(ar.buyButton), enabled ? findsOneWidget : findsNothing);
      expect(find.text(ar.shopClosed), enabled ? findsNothing : findsOneWidget);
    });
  }
}
