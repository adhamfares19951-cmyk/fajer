import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/social.dart';
import 'package:fajr_andalus/features/city/view/city_page.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/revenge_screen.dart';
import 'package:fajr_andalus/features/city/view/social_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

/// Opens each screen from the button a player presses. `arabicApp` keeps CityCubit below the
/// navigator, as in the real app, so a screen opened without handing it on fails here.
void main() {
  late MockCityCubit cubit;

  Future<void> openCity(
    WidgetTester tester, {
    Map<String, dynamic> extra = const {},
    Size size = const Size(360, 640),
    Locale? locale,
  }) async {
    phone(tester, size);
    cubit = mockCity(testCity(extra));
    when(() => cubit.rewards).thenAnswer((_) => const Stream.empty());
    when(() => cubit.destinations).thenAnswer((_) => const Stream.empty());
    when(() => cubit.refreshOnReturn()).thenAnswer((_) async {});
    await tester
        .pumpWidget(arabicApp(const CityPage(), cubit: cubit, locale: locale));
    await tester.pump(const Duration(seconds: 1));
  }

  // The city behind never stops animating, so pumpAndSettle would never return.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  const friend = SocialPlayer(
    id: 7,
    name: 'قلعة الشمال',
    power: 12000,
    palaceLevel: 10,
    isFriend: true,
  );

  void stubSocial() {
    when(() => cubit.fetchFriends())
        .thenAnswer((_) async => const FriendsData(accepted: [friend]));
    when(() => cubit.fetchConversations()).thenAnswer((_) async => const [
          Conversation(player: friend, lastMessage: 'مرحبا', unread: 3),
        ]);
    when(() => cubit.fetchThread(7)).thenAnswer((_) async => const ChatThread(
          messages: [ChatMessage(id: 1, mine: false, body: 'أهلين')],
        ));
    when(() => cubit.markThreadRead(7)).thenAnswer((_) async {});
  }

  for (final size in const [Size(320, 568), Size(360, 640)]) {
    for (final code in const ['ar', 'en']) {
      testWidgets(
          'the city shows the messages button with its unread badge ($code ${size.width.toInt()})',
          (tester) async {
        await openCity(tester,
            extra: const {'social_unread': 5},
            size: size,
            locale: Locale(code));
        final button = find.byKey(const ValueKey('hud_social'));
        expect(button, findsOneWidget);
        expect(find.descendant(of: button, matching: find.text('5')),
            findsOneWidget);
        final rect = tester.getRect(button);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('city > messages > a friend opens the chat', (tester) async {
    await openCity(tester);
    stubSocial();
    await tap(tester, find.byKey(const ValueKey('hud_social')));
    expect(find.byType(SocialScreen), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('social_message_7')));
    expect(find.byType(PrivateChatScreen), findsOneWidget);
    expect(find.text('أهلين'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('city > messages > a conversation opens the chat, then refreshes',
      (tester) async {
    await openCity(tester);
    stubSocial();
    await tap(tester, find.byKey(const ValueKey('hud_social')));
    await tap(tester, find.text(ar.socialMessages).first);
    await tap(tester, find.byKey(const ValueKey('social_conversation_7')));
    expect(find.text('أهلين'), findsOneWidget);
    verify(() => cubit.markThreadRead(7)).called(1);

    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.pop();
    await settle(tester);
    verify(() => cubit.fetchConversations()).called(2);
    nav.pop();
    await settle(tester);
    verify(() => cubit.refreshOnReturn()).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('city > mail > who attacked me > show on map', (tester) async {
    await openCity(tester);
    when(() => cubit.fetchMail(
          category: any(named: 'category'),
          battleReportId: any(named: 'battleReportId'),
        )).thenAnswer((_) async => MailboxData.fromJson(const {'mails': []}));
    when(() => cubit.fetchRevenge()).thenAnswer((_) async => const [
          RevengeTarget(cityId: 7, name: 'قلعة الشمال', x: 120, y: 340, attacks: 2),
        ]);
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => const {
              'map_size': 500,
              'radius': 6,
              'region': 'plains',
              'tiles': <dynamic>[],
            });

    await tap(tester, find.bySemanticsLabel(ar.mailTitle));
    expect(find.byType(MailScreen), findsOneWidget);
    await tap(tester, find.text(ar.revengeTitle));
    expect(find.byKey(const ValueKey('revenge_row_7')), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('revenge_map_7')));
    expect(find.byType(RevengeScreen), findsNothing);
    expect(find.byType(MailScreen), findsNothing);
    final map = tester.widget<WorldMapScreen>(find.byType(WorldMapScreen));
    expect((map.initialX, map.initialY), (120, 340));
    expect(tester.takeException(), isNull);
  });

  testWidgets('city > heroes > a hero > training books', (tester) async {
    await openCity(tester, size: const Size(400, 900), extra: const {
      'heroes': {
        'hall_level': 10,
        'level_cap': 30,
        'roster': [
          {
            'id': 1,
            'key': 'tariq_ibn_ziyad',
            'rarity': 'legendary',
            'troop_type': 'infantry',
            'specialty': 'infantry_attack',
            'scope': 'march',
            'recruited': true,
            'level': 18,
            'stars': 3,
            'stats': {
              'attack': 300,
              'defense': 200,
              'leadership': 150,
              'power': 900,
            },
          },
        ],
      },
    });
    when(() => cubit.fetchInventory()).thenAnswer((_) async => const [
          BagItem(
            itemKey: 'hero_book_small',
            category: 'hero_book',
            nameAr: 'كتاب صغير',
            nameEn: 'Small book',
            quantity: 3,
          ),
        ]);

    await tap(tester, find.text(ar.get('menu_heroes')));
    expect(find.byType(HeroesScreen), findsOneWidget);
    await tap(tester, find.text('طارق بن زياد').first);
    await tap(tester, find.byKey(const ValueKey('hero_books_open')));
    expect(find.byKey(const ValueKey('hero_book_plus_hero_book_small')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
