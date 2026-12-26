import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/player_profile.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:fajr_andalus/features/city/view/city_page.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

final _message = AllianceChatMessage.fromJson(const {
  'id': 5,
  'sender_name': 'AmirB',
  'sender_city_id': 9,
  'client_message_id': 'c5',
  'body': 'أهلا بالحلفاء',
});

const _alliance = {'id': 3, 'name': 'فرسان قرطبة', 'tag': 'QRT', 'rank': 1};
final _strip = find.byKey(const ValueKey('last_chat_strip'));

void main() {
  late MockCityCubit cubit;

  void setCity(Map<String, dynamic> extra) {
    cubit = mockCity(testCity(extra));
    when(() => cubit.rewards).thenAnswer((_) => const Stream.empty());
    when(() => cubit.destinations).thenAnswer((_) => const Stream.empty());
    when(() => cubit.fetchLatestAllianceMessage()).thenAnswer(
        (_) async => (message: _message, pollIntervalSeconds: 20));
    when(() => cubit.fetchPlayerProfile(9)).thenAnswer((_) async =>
        PlayerProfile.fromJson(const {'city_id': 9, 'name': 'AmirB', 'power': 4321}));
  }

  testWidgets('the city shows the strip right above the menu', (tester) async {
    setCity({'alliance': _alliance});
    phone(tester, const Size(360, 640));
    await tester.pumpWidget(arabicApp(const CityPage(), cubit: cubit));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(_strip, findsOneWidget);
    final menu = tester.getRect(find.text(ar.get('menu_map')));
    expect(tester.getRect(_strip).bottom, lessThanOrEqualTo(menu.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the map shows the strip and opens a rival profile',
      (tester) async {
    setCity({'alliance': _alliance, 'x': 250, 'y': 250});
    phone(tester, const Size(360, 640));
    when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
        .thenAnswer((_) async => {
              'map_size': 500,
              'region': 'cordoba',
              'radius': 6,
              'center_x': 250,
              'center_y': 250,
              'tiles': [
                {
                  'id': 1,
                  'x': 250,
                  'y': 250,
                  'type': 'city',
                  'level': 1,
                  'data': const <String, dynamic>{},
                  'city': {
                    'id': 9,
                    'name': 'AmirB',
                    'palace_level': 3,
                    'power': 4321,
                    'is_mine': false,
                    'shielded': false,
                  },
                },
              ],
            });
    await tester.pumpWidget(arabicApp(const WorldMapScreen(), cubit: cubit));
    await tester.pumpAndSettle();
    expect(_strip, findsOneWidget);

    await tester.tapAt(
        tester.getCenter(find.byKey(const Key('world_map_canvas'))));
    await tester.pumpAndSettle();
    // Four round buttons still fit a narrow phone.
    for (final label in [ar.scout, ar.get('map_attack'), ar.get('player_profile'), ar.blockPlayer]) {
      final box = tester.getRect(find.text(label));
      expect(box.left, greaterThanOrEqualTo(0), reason: label);
      expect(box.right, lessThanOrEqualTo(360), reason: label);
    }
    await tester.tap(find.text(ar.get('player_profile')));
    await tester.pumpAndSettle();
    expect(find.text('4,321'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on a sender in the chat opens their profile',
      (tester) async {
    setCity({'alliance': _alliance});
    phone(tester);
    when(() => cubit.fetchAllianceChat(
          beforeId: any(named: 'beforeId'),
          afterId: any(named: 'afterId'),
          limit: any(named: 'limit'),
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [_message],
          hasMore: false,
          lastScannedId: 5,
          nextBeforeId: 5,
          pollIntervalSeconds: 5,
          maxLength: 300,
        ));
    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
          allianceName: 'فرسان قرطبة', allianceTag: 'QRT', enablePolling: false),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat_sender_5')));
    await tester.pumpAndSettle();
    expect(find.text('4,321'), findsOneWidget);
  });
}
