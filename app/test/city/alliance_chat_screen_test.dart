import 'dart:async';

import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/player_settings.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

AllianceChatMessage _msg({
  required int id,
  required String body,
  String senderName = 'طارق',
  int senderCityId = 22,
  int senderRank = 3,
  bool isMine = false,
  String clientMessageId = 'c-1',
}) =>
    AllianceChatMessage(
      id: id,
      allianceId: 5,
      clientMessageId: clientMessageId,
      senderCityId: senderCityId,
      senderName: senderName,
      senderRank: senderRank,
      body: body,
      isMine: isMine,
      createdAt: DateTime(2026, 12, 26, 12, 0),
    );

void main() {
  test('chatCharLength counts Unicode characters, not UTF-8/UTF-16 units', () {
    expect(chatCharLength('  مرحبا  '), 5);
    expect(chatCharLength('😀'), 1);
    expect(chatCharLength('أ' * 300), 300);
  });

  testWidgets('shows loading, then empty state when no messages',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());
    final completer = Completer<AllianceChatPage>();
    when(() => cubit.fetchAllianceChat(
          beforeId: any(named: 'beforeId'),
          afterId: any(named: 'afterId'),
          limit: any(named: 'limit'),
        )).thenAnswer((_) => completer.future);

    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
        allianceName: 'قرطبة',
        allianceTag: 'QRT',
        enablePolling: false,
      ),
      cubit: cubit,
    ));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(const AllianceChatPage(
      messages: [],
      hasMore: false,
      lastScannedId: 0,
      nextBeforeId: null,
      pollIntervalSeconds: 5,
      maxLength: 300,
    ));
    await tester.pumpAndSettle();

    expect(find.text('ما في رسائل بعد. ابدأ المحادثة مع حلفائك!'),
        findsOneWidget);
  });

  testWidgets('shows error state and recovers on retry', (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());
    var attempt = 0;
    when(() => cubit.fetchAllianceChat(
          beforeId: any(named: 'beforeId'),
          afterId: any(named: 'afterId'),
          limit: any(named: 'limit'),
        )).thenAnswer((_) async {
      attempt++;
      if (attempt == 1) {
        throw const ApiException(message: 'network');
      }
      return AllianceChatPage(
        messages: [_msg(id: 10, body: 'أهلاً بالحلفاء')],
        hasMore: false,
        lastScannedId: 10,
        nextBeforeId: 10,
        pollIntervalSeconds: 5,
        maxLength: 300,
      );
    });

    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
        allianceName: 'قرطبة',
        allianceTag: 'QRT',
        enablePolling: false,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.text('تعذّر تحميل الدردشة.'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();

    expect(find.text('أهلاً بالحلفاء'), findsOneWidget);
  });

  testWidgets('failed send shows retry and reuses the exact clientMessageId',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());
    when(() => cubit.fetchAllianceChat(
          beforeId: any(named: 'beforeId'),
          afterId: any(named: 'afterId'),
          limit: any(named: 'limit'),
        )).thenAnswer((_) async => const AllianceChatPage(
          messages: [],
          hasMore: false,
          lastScannedId: 0,
          nextBeforeId: null,
          pollIntervalSeconds: 5,
          maxLength: 300,
        ));

    final sentClientIds = <String>[];
    when(() => cubit.sendAllianceChat(
          body: any(named: 'body'),
          clientMessageId: any(named: 'clientMessageId'),
        )).thenAnswer((inv) async {
      final cid = inv.namedArguments[#clientMessageId] as String;
      final body = inv.namedArguments[#body] as String;
      sentClientIds.add(cid);
      if (sentClientIds.length == 1) {
        throw const ApiException(message: 'network');
      }
      return _msg(
        id: 55,
        body: body,
        isMine: true,
        clientMessageId: cid,
      );
    });

    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
        allianceName: 'قرطبة',
        allianceTag: 'QRT',
        enablePolling: false,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('alliance_chat_input')),
      'هجوم بعد ساعة',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('alliance_chat_send_btn')));
    await tester.pumpAndSettle();

    expect(find.text('فشل الإرسال'), findsOneWidget);
    expect(sentClientIds.length, 1);

    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();

    expect(sentClientIds.length, 2);
    expect(sentClientIds[1], sentClientIds[0]);
    expect(find.text('فشل الإرسال'), findsNothing);
    expect(find.text('هجوم بعد ساعة'), findsOneWidget);
  });

  testWidgets('report sends messageId only and block hides sender messages',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());
    when(() => cubit.fetchAllianceChat(
          beforeId: any(named: 'beforeId'),
          afterId: any(named: 'afterId'),
          limit: any(named: 'limit'),
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [
            _msg(id: 77, body: 'رسالة مزعجة', senderName: 'سعيد', senderCityId: 99),
          ],
          hasMore: false,
          lastScannedId: 77,
          nextBeforeId: 77,
          pollIntervalSeconds: 5,
          maxLength: 300,
        ));
    when(() => cubit.reportAllianceMessage(
          messageId: 77,
          reason: any(named: 'reason'),
        )).thenAnswer((_) async {});
    when(() => cubit.blockPlayer(99)).thenAnswer(
      (_) async => const PlayerSettings(notifications: {}, blocked: []),
    );

    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
        allianceName: 'قرطبة',
        allianceTag: 'QRT',
        enablePolling: false,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    // Report message
    await tester.tap(find.byKey(const ValueKey('chat_more_77')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إبلاغ عن الرسالة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إبلاغ عن الرسالة').last);
    await tester.pumpAndSettle();

    verify(() => cubit.reportAllianceMessage(
          messageId: 77,
          reason: any(named: 'reason'),
        )).called(1);

    // Block sender -> message removed immediately
    await tester.tap(find.byKey(const ValueKey('chat_more_77')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حظر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حظر').last);
    await tester.pumpAndSettle();

    verify(() => cubit.blockPlayer(99)).called(1);
    expect(find.text('رسالة مزعجة'), findsNothing);
  });

  testWidgets('kicked during polling stops polling, clears messages, and pops',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());
    var calls = 0;
    when(() => cubit.fetchAllianceChat(
          beforeId: any(named: 'beforeId'),
          afterId: any(named: 'afterId'),
          limit: any(named: 'limit'),
        )).thenAnswer((_) async {
      calls++;
      if (calls == 1) {
        return AllianceChatPage(
          messages: [_msg(id: 1, body: 'قبل الطرد')],
          hasMore: false,
          lastScannedId: 1,
          nextBeforeId: 1,
          pollIntervalSeconds: 1,
          maxLength: 300,
        );
      }
      throw const ApiException(
        message: 'not in alliance',
        statusCode: 403,
        code: 'not_in_alliance',
      );
    });

    bool? popResult;
    await tester.pumpWidget(arabicApp(
      Builder(
        builder: (ctx) => Center(
          child: ElevatedButton(
            onPressed: () async {
              popResult = await Navigator.of(ctx).push<bool>(
                MaterialPageRoute(
                  builder: (_) => const AllianceChatScreen(
                    allianceName: 'قرطبة',
                    allianceTag: 'QRT',
                    enablePolling: true,
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
      cubit: cubit,
    ));

    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('قبل الطرد'), findsOneWidget);

    // Trigger poll tick -> receives not_in_alliance -> pops with true.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(popResult, isTrue);
    expect(find.text('open'), findsOneWidget);
    expect(find.text('قبل الطرد'), findsNothing);

    // Further time passes -> no additional poll calls after pop.
    final callsAfterPop = calls;
    await tester.pump(const Duration(seconds: 3));
    expect(calls, callsAfterPop);
  });

  testWidgets('polling continues past a full blocked page without losing messages',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());
    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => const AllianceChatPage(
          messages: [],
          hasMore: false,
          lastScannedId: 10,
          nextBeforeId: null,
          pollIntervalSeconds: 1,
          maxLength: 300,
        ));
    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: 10,
          limit: null,
        )).thenAnswer((_) async => const AllianceChatPage(
          messages: [],
          hasMore: true,
          lastScannedId: 40,
          nextBeforeId: null,
          pollIntervalSeconds: 1,
          maxLength: 300,
        ));
    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: 40,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [_msg(id: 41, body: 'رسالة بعد المحظورين')],
          hasMore: false,
          lastScannedId: 41,
          nextBeforeId: null,
          pollIntervalSeconds: 1,
          maxLength: 300,
        ));

    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
        allianceName: 'قرطبة',
        allianceTag: 'QRT',
        enablePolling: true,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('رسالة بعد المحظورين'), findsOneWidget);
  });
}
