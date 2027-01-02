import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

MailboxData mailbox() => MailboxData.fromJson({
      'unread': {'total': 2, 'battle': 1, 'scout': 0, 'system': 1},
      'unclaimed_count': 0,
      'sections': [
        {
          'category': 'battle',
          'unread': 1,
          'last_line': 'قلعة الشمال',
          'last_at': '2026-12-23T09:00:00Z',
        },
        {'category': 'scout', 'unread': 0, 'last_line': null, 'last_at': null},
        {
          'category': 'system',
          'unread': 1,
          'last_line': 'هدية',
          'last_at': '2026-12-23T08:00:00Z',
        },
        {
          'category': 'starred',
          'unread': 0,
          'last_line': 'رسالة محفوظة',
          'last_at': '2026-12-22T08:00:00Z',
        },
      ],
      'mails': [
        {
          'id': 1,
          'category': 'battle',
          'title': 'قلعة الشمال',
          'title_key': 'mail_battle_victory',
          'has_attachments': false,
          'read_at': null,
          'starred_at': '2026-12-22T10:00:00Z',
          'expires_at': '2027-01-05T10:00:00Z',
          'data': {'mode': 'pvp', 'outcome': 'victory', 'winner': 'attacker'},
        },
        {
          'id': 2,
          'category': 'system',
          'title': 'هدية',
          'has_attachments': false,
          'read_at': null,
          'expires_at': '2027-01-05T10:00:00Z',
          'data': <String, dynamic>{},
        },
      ],
    });

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'mail home shows a card per section (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        phone(tester, size);
        final s = AppStrings(locale);
        final cubit = _MockCityCubit();
        whenListen(cubit, const Stream<CityState>.empty(),
            initialState: CityState(city: testCity(), now: testNow));
        when(() => cubit.fetchMail(category: any(named: 'category')))
            .thenAnswer((_) async => mailbox());
        when(() => cubit.markMailRead(any())).thenAnswer(
          (_) async => const MailUnreadCounts(
              total: 2, battle: 1, scout: 0, system: 1),
        );

        await tester.pumpWidget(arabicApp(
          BlocProvider<CityCubit>.value(
            value: cubit,
            child: const MailScreen(),
          ),
          locale: locale,
        ));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('mail_sections')), findsOneWidget);
        for (final key in ['battle', 'scout', 'system']) {
          expect(find.byKey(ValueKey('mail_section_$key')), findsOneWidget);
        }

        // The fourth card sits past the edge of a narrow screen; scroll the strip to it.
        await tester.drag(
          find.byKey(const ValueKey('mail_sections')),
          const Offset(-260, 0),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('mail_section_starred')), findsOneWidget);

        // The battle card carries the unread count.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('mail_section_battle')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );

        // Tapping the favourites card keeps the starred mail on screen.
        await tester.tap(find.byKey(const ValueKey('mail_section_starred')));
        await tester.pumpAndSettle();
        expect(find.textContaining('قلعة الشمال'), findsWidgets);
        expect(find.text(s.mailTabStarred), findsWidgets);

        expect(tester.takeException(), isNull);
      });
    }
  }
}
