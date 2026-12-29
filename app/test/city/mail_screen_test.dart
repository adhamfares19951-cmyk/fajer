import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/city_badges.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/battle_report_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/scout_report_screen.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

void main() {
  MailboxData sampleMailbox() => MailboxData.fromJson({
        'unread': {'total': 3, 'battle': 1, 'scout': 1, 'system': 1},
        'unclaimed_count': 1,
        'mails': [
          {
            'id': 1,
            'category': 'battle',
            'title': 'قلعة الشمال',
            'title_key': 'mail_battle_victory',
            'has_attachments': false,
            'read_at': null,
            'expires_at': '2027-01-05T10:00:00Z',
            'data': {
              'mode': 'pvp',
              'side': 'attacker',
              'outcome': 'victory',
              'winner': 'attacker',
              'opponent': 'قلعة الشمال',
              'attacker_name': 'قرطبة',
              'defender_name': 'قلعة الشمال',
              'attacker_hero_key': 'tariq_ibn_ziyad',
              'attacker': {
                'formation': 'spearhead',
                'initial_total': 100,
                'remaining_total': 88,
                'wounded_total': 9,
                'dead_total': 3,
                'initial_power': 100,
                'remaining_power': 88,
                'stacks': [
                  {'type': 'infantry', 'tier': 1, 'initial': 100, 'remaining': 88}
                ],
              },
              'defender': {
                'formation': 'skirmish',
                'initial_total': 80,
                'remaining_total': 20,
                'wounded_total': 60,
                'dead_total': 0,
                'initial_power': 80,
                'remaining_power': 20,
                'stacks': [
                  {'type': 'cavalry', 'tier': 1, 'initial': 80, 'remaining': 20}
                ],
              },
              'loot': {'wheat': 500},
              'reasons': [
                {'code': 'type_counter', 'favored': 'attacker', 'dominant_type': 'infantry'},
                {'code': 'formation', 'favored': 'attacker', 'formation': 'spearhead'},
                {'code': 'heroes', 'favored': 'attacker', 'hero_key': 'tariq_ibn_ziyad'},
              ],
              'round_log': const [],
            },
          },
          {
            'id': 2,
            'category': 'scout',
            'title': 'قلعة الشمال',
            'title_key': 'mail_scout_title',
            'has_attachments': false,
            'read_at': null,
            'expires_at': '2027-01-01T10:00:00Z',
            'data': {
              'city_name': 'قلعة الشمال',
              'x': 260,
              'y': 240,
              'palace_level': 5,
              'power': 4200,
              'total_troops': 150,
              'resources': {'wheat': 3000, 'dinar': 450},
              'troops_detail': null,
            },
          },
          {
            'id': 3,
            'category': 'system',
            'title': '',
            'title_key': 'mail_welcome_title',
            'body_key': 'mail_welcome_body',
            'has_attachments': true,
            'attachments': {
              'resources': {'wheat': 300, 'dinar': 100},
            },
            'read_at': null,
            'claimed_at': null,
            'expires_at': '2027-01-20T10:00:00Z',
            'data': const {},
          },
        ],
      });

  test('CityBadges reads unread mail count from server badges', () {
    final b = CityBadges.of(
      testCity({
        'badges': {'mail_unread': 4},
      }),
      testNow,
      (_) => true,
    );
    expect(b.mail, 4);
  });

  testWidgets('MailScreen shows 3 tabs, battle reasons, claim all, and confirms unclaimed delete',
      (tester) async {
    phone(tester);
    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: CityState(city: testCity(), now: testNow));

    when(() => cubit.fetchMail(category: any(named: 'category')))
        .thenAnswer((_) async => sampleMailbox());
    when(() => cubit.markMailRead(any())).thenAnswer(
      (_) async => const MailUnreadCounts(total: 2, battle: 0, scout: 1, system: 1),
    );
    when(() => cubit.claimAllMail(category: any(named: 'category'))).thenAnswer(
      (_) async => (
        reward: Reward.fromJson(const {
          'resources': {'wheat': 300}
        }),
        claimedCount: 1,
        unread: const MailUnreadCounts(total: 2, battle: 1, scout: 1, system: 0),
      ),
    );
    when(() => cubit.deleteMail(any())).thenAnswer(
      (_) async => const MailUnreadCounts(total: 2, battle: 1, scout: 1, system: 0),
    );

    await tester.pumpWidget(arabicApp(
      BlocProvider<CityCubit>.value(
        value: cubit,
        child: const MailScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    // All three tabs + Claim All button visible.
    expect(find.text(ar.mailTabBattle), findsOneWidget);
    expect(find.text(ar.mailTabScout), findsOneWidget);
    expect(find.text(ar.mailTabSystem), findsOneWidget);
    expect(find.textContaining(ar.mailClaimAll), findsOneWidget);

    // Tapping Claim All triggers cubit.claimAllMail.
    await tester.tap(find.textContaining(ar.mailClaimAll));
    await tester.pumpAndSettle();
    verify(() => cubit.claimAllMail(category: any(named: 'category'))).called(1);

    // Open Battle mail -> marks read and opens BattleReportScreen with armies, losses, loot, and short reasons.
    await tester.tap(find.textContaining('قلعة الشمال').first);
    await tester.pumpAndSettle();
    verify(() => cubit.markMailRead(1)).called(1);
    expect(find.byType(BattleReportScreen), findsOneWidget);
    expect(find.text(ar.get('report_why_won')), findsOneWidget);
    expect(find.textContaining('Closure'), findsNothing);
    expect(find.textContaining('تفوق نوع الجيش'), findsAtLeastNWidgets(1));
    expect(find.textContaining('تفوق التشكيلة'), findsOneWidget);
    expect(find.textContaining('تفوق الأبطال'), findsOneWidget);

    // Armies tab shows the commanding hero and troop stacks.
    await tester.tap(find.text(ar.get('report_tab_armies')));
    await tester.pumpAndSettle();
    expect(find.text('طارق بن زياد'), findsOneWidget);
    expect(find.textContaining('Closure'), findsNothing);

    // Go back from BattleReportScreen to MailScreen.
    await tester.tap(find.byType(Kit2RoundButton).first);
    await tester.pumpAndSettle();

    // Switch to Scout tab and open ScoutReportScreen.
    await tester.tap(find.textContaining(ar.mailTabScout));
    await tester.pumpAndSettle();
    expect(find.textContaining('X 260 · Y 240'), findsOneWidget);
    await tester.tap(find.textContaining('قلعة الشمال').first);
    await tester.pumpAndSettle();
    expect(find.byType(ScoutReportScreen), findsOneWidget);
    expect(find.text(ar.mailScoutWatchtowerHint), findsOneWidget);
    await tester.tap(find.byType(Kit2RoundButton).first);
    await tester.pumpAndSettle();

    // Switch to System tab, open letter and attempt deleting unclaimed mail -> shows confirm dialog.
    await tester.tap(find.textContaining(ar.mailTabSystem));
    await tester.pumpAndSettle();
    expect(find.text(ar.get('mail_welcome_title')), findsOneWidget);

    await tester.tap(find.text(ar.get('mail_welcome_title')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.mailDelete).last);
    await tester.pumpAndSettle();
    expect(find.text(ar.mailDeleteUnclaimedTitle), findsOneWidget);

    await tester.tap(find.text(ar.mailDelete).last);
    await tester.pumpAndSettle();
    verify(() => cubit.deleteMail(3)).called(1);
  });
}
