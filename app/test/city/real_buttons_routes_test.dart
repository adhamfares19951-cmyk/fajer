import 'dart:async';

import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/city_destination.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/data/social.dart';
import 'package:fajr_andalus/features/city/view/building_levels_screen.dart';
import 'package:fajr_andalus/features/city/view/city_page.dart';
import 'package:fajr_andalus/features/city/view/emir_info_screen.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/palace_milestones_screen.dart';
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
  late StreamController<CityDestination> goTo;

  // What the server sends: an English sentence for developers and a code for players.
  const refused = ApiException(message: 'English text', statusCode: 422);

  Future<void> openCity(
    WidgetTester tester, {
    Map<String, dynamic> extra = const {},
    Size size = const Size(360, 640),
    Locale? locale,
  }) async {
    phone(tester, size);
    cubit = mockCity(testCity(extra));
    when(() => cubit.rewards).thenAnswer((_) => const Stream.empty());
    goTo = StreamController<CityDestination>.broadcast();
    addTearDown(goTo.close);
    when(() => cubit.destinations).thenAnswer((_) => goTo.stream);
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

  testWidgets('a long chat opens on its newest message', (tester) async {
    await openCity(tester);
    stubSocial();
    when(() => cubit.fetchThread(7)).thenAnswer((_) async => ChatThread(
          messages: [
            for (var i = 1; i <= 60; i++)
              ChatMessage(id: i, mine: i.isEven, body: 'رسالة رقم $i'),
          ],
        ));
    await tap(tester, find.byKey(const ValueKey('hud_social')));
    await tap(tester, find.byKey(const ValueKey('social_message_7')));

    expect(find.text('رسالة رقم 60').hitTestable(), findsOneWidget);
    expect(find.text('رسالة رقم 1'), findsNothing);
    expect(tester.getCenter(find.text('رسالة رقم 59')).dy,
        lessThan(tester.getCenter(find.text('رسالة رقم 60')).dy));
  });

  for (final code in const ['ar', 'en']) {
    testWidgets('a chat can report, then block and close ($code)',
        (tester) async {
      await openCity(tester, size: const Size(320, 568), locale: Locale(code));
      stubSocial();
      when(() => cubit.reportPlayer(cityId: 7, reason: 'harassment'))
          .thenAnswer((_) async {});
      when(() => cubit.blockPlayer(7)).thenAnswer((_) async =>
          const PlayerSettings(notifications: {}, blocked: []));
      final s = AppStrings(Locale(code));
      await tap(tester, find.byKey(const ValueKey('hud_social')));
      await tap(tester, find.byKey(const ValueKey('social_message_7')));

      await tap(tester, find.byKey(const ValueKey('private_chat_report')));
      await tap(tester, find.byKey(const ValueKey('report_reason_harassment')));
      verify(() => cubit.reportPlayer(cityId: 7, reason: 'harassment'))
          .called(1);
      expect(find.text(s.get('alliance_chat_reported')), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('private_chat_block')));
      await tap(tester, find.text(s.blockPlayer).last);
      verify(() => cubit.blockPlayer(7)).called(1);
      expect(find.byType(PrivateChatScreen), findsNothing);
      expect(find.byType(SocialScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('city > mail > favourites asks for them and keeps an expired one',
      (tester) async {
    await openCity(tester);
    MailboxData box(List<Map<String, dynamic>> mails) =>
        MailboxData.fromJson({'mails': mails});
    final old = {
      'id': 5,
      'category': 'system',
      'title': 'هدية العيد',
      'body': 'كل عام وأنت بخير',
      'has_attachments': true,
      'attachments': {'gold': 40},
      'read_at': '2026-11-01T10:00:00Z',
      'starred_at': '2026-11-02T10:00:00Z',
      'expires_at': '2026-11-10T10:00:00Z',
    };
    when(() => cubit.fetchMail(
          category: any(named: 'category'),
          battleReportId: any(named: 'battleReportId'),
        )).thenAnswer((call) async =>
        box([if (call.namedArguments[#category] == 'starred') old]));
    when(() => cubit.starMail(5, starred: false))
        .thenAnswer((_) async => MailItem.fromJson(old));

    await tap(tester, find.bySemanticsLabel(ar.mailTitle));
    expect(find.text('هدية العيد'), findsNothing);
    await tap(tester, find.text(ar.mailTabStarred));
    verify(() => cubit.fetchMail(category: 'starred')).called(1);
    expect(find.text('هدية العيد'), findsOneWidget);
    expect(find.textContaining(ar.mailExpired), findsOneWidget);

    // The letter opens, but its gift is no longer offered.
    await tap(tester, find.text('هدية العيد'));
    expect(find.text('كل عام وأنت بخير'), findsWidgets);
    expect(find.text(ar.mailClaim), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);

    // Pressing the star of a favourite takes it off.
    await tester.longPress(find.text('هدية العيد'));
    await settle(tester);
    await tap(tester, find.text(ar.mailUnstar));
    verify(() => cubit.starMail(5, starred: false)).called(1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an attacker who is now an ally cannot be targeted, and says why',
      (tester) async {
    await openCity(tester);
    when(() => cubit.fetchMail(
          category: any(named: 'category'),
          battleReportId: any(named: 'battleReportId'),
        )).thenAnswer((_) async => MailboxData.fromJson(const {'mails': []}));
    when(() => cubit.fetchRevenge()).thenAnswer((_) async => const [
          RevengeTarget(
            cityId: 7,
            name: 'قلعة الشمال',
            x: 120,
            y: 340,
            attacks: 2,
            canAttack: false,
            blockedReason: 'same_alliance',
          ),
        ]);
    await tap(tester, find.bySemanticsLabel(ar.mailTitle));
    await tap(tester, find.text(ar.revengeTitle));

    expect(find.text(ar.revengeSameAlliance), findsOneWidget);
    final button = tester.widget<TextButton>(
        find.byKey(const ValueKey('revenge_map_7')));
    expect(button.onPressed, isNull);
  });

  for (final code in const ['ar', 'en']) {
    testWidgets('city > settings > who can message me ($code)', (tester) async {
      await openCity(tester, size: const Size(320, 568), locale: Locale(code));
      final s = AppStrings(Locale(code));
      when(() => cubit.fetchSettings()).thenAnswer((_) async =>
          const PlayerSettings(notifications: {}, blocked: []));
      when(() => cubit.fetchMessagePolicy())
          .thenAnswer((_) async => 'friends_alliance');
      when(() => cubit.saveMessagePolicy('nobody'))
          .thenAnswer((_) async => 'nobody');
      when(() => cubit.saveMessagePolicy('everyone')).thenThrow(refused);
      await tap(tester, find.bySemanticsLabel(s.settingsTitle));
      await tester.ensureVisible(find.text(s.settingsMessages));
      await tap(tester, find.text(s.settingsMessages));

      Finder chosen(String policy) => find.descendant(
          of: find.byKey(ValueKey('message_policy_$policy')),
          matching: find.byIcon(Icons.check));
      expect(chosen('friends_alliance'), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('message_policy_nobody')));
      verify(() => cubit.saveMessagePolicy('nobody')).called(1);
      expect(chosen('nobody'), findsOneWidget);

      // A refusal is said here, and the old choice stays.
      await tap(tester, find.byKey(const ValueKey('message_policy_everyone')));
      expect(find.text(s.error(null)), findsOneWidget);
      expect(chosen('nobody'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('city > settings > gift code sends the code', (tester) async {
    await openCity(tester);
    when(() => cubit.fetchSettings()).thenAnswer((_) async =>
        const PlayerSettings(notifications: {}, blocked: []));
    when(() => cubit.redeemGiftCode('EID2026')).thenThrow(refused);
    await tap(tester, find.bySemanticsLabel(ar.settingsTitle));
    await tap(tester, find.text(ar.giftCode));
    await tester.enterText(find.byType(TextField), 'EID2026');
    await tap(tester, find.byKey(const ValueKey('gift_code_redeem')));
    verify(() => cubit.redeemGiftCode('EID2026')).called(1);
    expect(find.text(ar.giftCodeInvalid), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('city > alliance > settings keeps the floor and explains a refusal',
      (tester) async {
    await openCity(tester, size: const Size(360, 800));
    when(() => cubit.fetchMyAlliance()).thenAnswer((_) async => {
          'id': 1,
          'name': 'فرسان الفجر',
          'tag': 'FJR',
          'emblem': 'sword',
          'join_mode': 'open',
          'min_palace_level': 7,
          'min_power': 20000,
          'power': 3420500,
          'max_members': 50,
          'my_rank': 5,
          'my_honor': 0,
          'members': const <dynamic>[],
          'requests': const <dynamic>[],
          'helps': const <dynamic>[],
          'techs': const <dynamic>[],
          'events': const <dynamic>[],
          'shop': const <dynamic>[],
        });
    when(() => cubit.fetchAllianceDonations()).thenThrow(refused);
    when(() => cubit.updateAllianceSettings(
          1,
          description: any(named: 'description'),
          joinMode: any(named: 'joinMode'),
          minPalaceLevel: any(named: 'minPalaceLevel'),
          minPower: any(named: 'minPower'),
        )).thenThrow(refused);
    await tap(tester, find.text(ar.get('menu_alliance')));

    await tester
        .ensureVisible(find.byKey(const ValueKey('open_alliance_donations_btn')));
    await tap(tester, find.byKey(const ValueKey('open_alliance_donations_btn')));
    expect(find.text(ar.error(null)), findsOneWidget);
    expect(find.text('English text'), findsNothing);
    tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await settle(tester);

    await tap(tester, find.text(ar.allianceManage));
    await tap(tester, find.byKey(const ValueKey('alliance_settings_btn')));
    await tap(tester, find.byKey(const ValueKey('alliance_settings_save')));
    verify(() => cubit.updateAllianceSettings(1,
        description: '',
        joinMode: 'open',
        minPalaceLevel: 7,
        minPower: 20000)).called(1);
    expect(find.byKey(const ValueKey('alliance_settings_error')),
        findsOneWidget);
    expect(find.text(ar.error(null)), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('city > events > this week says a failure in Arabic',
      (tester) async {
    await openCity(tester);
    when(() => cubit.fetchEvents()).thenAnswer((_) async => {});
    when(() => cubit.fetchEventWeek()).thenThrow(refused);
    await tap(tester, find.bySemanticsLabel(ar.get('menu_events')));
    await tester.ensureVisible(find.text(ar.eventsTabWeek));
    await tap(tester, find.text(ar.eventsTabWeek));
    expect(find.text(ar.error(null)), findsOneWidget);
    expect(find.text('English text'), findsNothing);
  });

  testWidgets('city > what now lists the steps', (tester) async {
    await openCity(tester);
    when(() => cubit.fetchNextSteps()).thenThrow(refused);
    await tap(tester, find.byKey(const ValueKey('city_next_steps')));
    expect(find.text(ar.nextStepsFailed), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Map<String, dynamic> palaceCity({bool busy = false}) => {
        'palace_level': 5,
        'buildings': [building(1, 'palace', 5)],
        if (busy)
          'actions': [
            {
              'id': 9,
              'type': 'building_upgrade',
              'building_id': 1,
              'building_type': 'palace',
              'to_level': 6,
              'started_at': '2026-12-23T09:00:00+00:00',
              'finishes_at': '2026-12-23T12:00:00+00:00',
            },
          ],
      };

  testWidgets('city > palace > milestones, and > all levels', (tester) async {
    await openCity(tester, size: const Size(400, 900), extra: palaceCity());
    goTo.add(const CityDestination.building('palace'));
    await settle(tester);
    await tester
        .ensureVisible(find.byKey(const ValueKey('palace_milestones_button')));
    await tap(tester, find.byKey(const ValueKey('palace_milestones_button')));
    expect(find.byType(PalaceMilestonesScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('all_levels_button')));
    await tap(tester, find.byKey(const ValueKey('all_levels_button')));
    expect(find.byType(BuildingLevelsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('city > palace timer > smart speedup and cancel', (tester) async {
    await openCity(tester,
        size: const Size(400, 900), extra: palaceCity(busy: true));
    when(() => cubit.smartSpeedupPreview(9)).thenThrow(refused);
    goTo.add(const CityDestination.building('palace'));
    await settle(tester);

    await tester
        .ensureVisible(find.byKey(const ValueKey('smart_speedup_button')));
    await tap(tester, find.byKey(const ValueKey('smart_speedup_button')));
    final error = find.byKey(const ValueKey('smart_speedup_error'));
    expect(find.descendant(of: error, matching: find.text(ar.error(null))),
        findsOneWidget);
    expect(find.text('English text'), findsNothing);
    await tap(tester, find.text(ar.cancelKeep));

    await tap(tester, find.byKey(const ValueKey('cancel_timer_button')));
    expect(find.byKey(const ValueKey('cancel_timer_confirm')), findsOneWidget);
    await tap(tester, find.text(ar.cancelKeep));
    expect(tester.takeException(), isNull);
  });

  testWidgets('city > emir > city info > emir info', (tester) async {
    await openCity(tester, size: const Size(400, 900));
    when(() => cubit.fetchCityRecord()).thenAnswer((_) async => {});
    goTo.add(CityDestination.forge);
    await settle(tester);
    await tap(tester, find.text(ar.emirTab));
    await tap(tester, find.byIcon(Icons.info_outline).first);
    await tap(tester, find.byKey(const ValueKey('city_info_emir')));
    expect(find.byType(EmirInfoScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
