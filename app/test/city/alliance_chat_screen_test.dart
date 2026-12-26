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

  testWidgets('sending a message does not skip an ally message with lower id',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());

    // Initial load returns msg 1 (lastScannedId = 1).
    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [_msg(id: 1, body: 'رسالة ١')],
          hasMore: false,
          lastScannedId: 1,
          nextBeforeId: 1,
          pollIntervalSeconds: 1,
          maxLength: 300,
        ));

    // Player sends -> server assigns id 3 (while ally sent id 2 in between).
    when(() => cubit.sendAllianceChat(
          body: any(named: 'body'),
          clientMessageId: any(named: 'clientMessageId'),
        )).thenAnswer((inv) async => _msg(
          id: 3,
          body: inv.namedArguments[#body] as String,
          isMine: true,
          clientMessageId: inv.namedArguments[#clientMessageId] as String,
        ));

    // Poll MUST still query afterId=1 (not 3), returning both 2 and 3.
    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: 1,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [
            _msg(id: 2, body: 'رسالة الحليف ٢'),
            _msg(id: 3, body: 'رسالتي ٣', isMine: true),
          ],
          hasMore: false,
          lastScannedId: 3,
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

    await tester.enterText(
      find.byKey(const ValueKey('alliance_chat_input')),
      'رسالتي ٣',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('alliance_chat_send_btn')));
    await tester.pumpAndSettle();

    // Next poll tick fetches afterId=1 and displays ally's message 2.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('رسالة الحليف ٢'), findsOneWidget);
    expect(find.text('رسالتي ٣'), findsOneWidget);
  });

  testWidgets('all-blocked initial page auto-loads older and keeps older button when hasMore',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());

    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => const AllianceChatPage(
          messages: [],
          hasMore: true,
          lastScannedId: 100,
          nextBeforeId: 70,
          pollIntervalSeconds: 5,
          maxLength: 300,
        ));

    when(() => cubit.fetchAllianceChat(
          beforeId: 70,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [_msg(id: 50, body: 'رسالة أقدم مرئية')],
          hasMore: true,
          lastScannedId: 50,
          nextBeforeId: 50,
          pollIntervalSeconds: 5,
          maxLength: 300,
        ));

    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
        allianceName: 'قرطبة',
        allianceTag: 'QRT',
        enablePolling: false,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.text('رسالة أقدم مرئية'), findsOneWidget);
    expect(find.text('تحميل رسائل أقدم'), findsOneWidget);
  });

  testWidgets('permanent send error offers Edit and Delete instead of Retry, and Edit uses new clientMessageId',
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
        throw const ApiException(
          message: 'inappropriate',
          statusCode: 422,
          code: 'inappropriate_content',
        );
      }
      return _msg(id: 88, body: body, isMine: true, clientMessageId: cid);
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
      'نص مرفوض',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('alliance_chat_send_btn')));
    await tester.pumpAndSettle();

    // No Retry button for permanent rejection; Edit and Delete are shown.
    expect(find.text('إعادة المحاولة'), findsNothing);
    expect(find.text('تعديل'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);

    // Tap Edit -> puts text back into input and removes failed bubble.
    await tester.tap(find.text('تعديل'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('alliance_chat_input')),
    );
    expect(field.controller?.text, 'نص مرفوض');

    await tester.enterText(
      find.byKey(const ValueKey('alliance_chat_input')),
      'نص مقبول',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('alliance_chat_send_btn')));
    await tester.pumpAndSettle();

    expect(sentClientIds.length, 2);
    expect(sentClientIds[1], isNot(equals(sentClientIds[0])));
    expect(find.text('نص مقبول'), findsOneWidget);
  });

  testWidgets('does not auto-scroll when scrolled up and shows New Messages button',
      (tester) async {
    phone(tester, const Size(420, 600));
    final cubit = mockCity(testCity());

    final initial = List.generate(
      25,
      (i) => _msg(id: i + 1, body: 'رسالة رقم ${i + 1}'),
    );
    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: initial,
          hasMore: false,
          lastScannedId: 25,
          nextBeforeId: 1,
          pollIntervalSeconds: 1,
          maxLength: 300,
        ));

    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: 25,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [_msg(id: 26, body: 'رسالة جديدة وصلت')],
          hasMore: false,
          lastScannedId: 26,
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

    // Scroll up far away from bottom.
    final listFinder = find.byType(ListView);
    await tester.drag(listFinder, const Offset(0, 1200));
    await tester.pumpAndSettle();

    // Poll delivers message 26 -> should NOT auto-scroll, should show New Messages button.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('رسائل جديدة'), findsOneWidget);

    // Tapping New Messages jumps to bottom and hides the button.
    await tester.tap(find.text('رسائل جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('رسائل جديدة'), findsNothing);
    expect(find.text('رسالة جديدة وصلت'), findsOneWidget);
  });

  testWidgets('kicked while report confirmation dialog is open closes both without reporting',
      (tester) async {
    phone(tester, const Size(420, 820));
    final cubit = mockCity(testCity());
    final pollCompleter = Completer<AllianceChatPage>();

    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: [_msg(id: 10, body: 'رسالة للإبلاغ', senderCityId: 88)],
          hasMore: false,
          lastScannedId: 10,
          nextBeforeId: 10,
          pollIntervalSeconds: 1,
          maxLength: 300,
        ));

    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: 10,
          limit: null,
        )).thenAnswer((_) => pollCompleter.future);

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

    // Start in-flight poll.
    await tester.pump(const Duration(seconds: 1));

    // Open actions sheet -> open report confirmation dialog on top of chat screen.
    await tester.tap(find.byKey(const ValueKey('chat_more_10')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إبلاغ عن الرسالة'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    // In-flight poll completes with not_in_alliance while confirm dialog is open!
    pollCompleter.completeError(const ApiException(
      message: 'not in alliance',
      statusCode: 403,
      code: 'not_in_alliance',
    ));
    await tester.pumpAndSettle();

    // Both dialog and chat screen closed, parent received true, and NO report was sent!
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(popResult, isTrue);
    verifyNever(() => cubit.reportAllianceMessage(
          messageId: any(named: 'messageId'),
          reason: any(named: 'reason'),
        ));
  });

  testWidgets('500/503 and uncoded 429 throttle offer Retry with the same clientMessageId',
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
        throw const ApiException(message: 'server error', statusCode: 503);
      }
      if (sentClientIds.length == 2) {
        throw const ApiException(message: 'too many requests', statusCode: 429);
      }
      return _msg(id: 91, body: body, isMine: true, clientMessageId: cid);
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
      'رسالة قد تنجح بعد 503',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('alliance_chat_send_btn')));
    await tester.pumpAndSettle();

    // 503 must show Retry (NOT Edit/Delete) and reuse exact clientMessageId.
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('تعديل'), findsNothing);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();

    // Uncoded 429 throttle must also show Retry and reuse exact clientMessageId.
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('تعديل'), findsNothing);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();

    expect(sentClientIds.length, 3);
    expect(sentClientIds[1], sentClientIds[0]);
    expect(sentClientIds[2], sentClientIds[0]);
    expect(find.text('رسالة قد تنجح بعد 503'), findsOneWidget);
  });

  testWidgets('loading older messages with 60 variable-length items keeps visible anchor in place',
      (tester) async {
    phone(tester, const Size(420, 640));
    final cubit = mockCity(testCity());

    String variableBody(int id) =>
        'رسالة #$id ${'نص طويل لتغيير ارتفاع الفقاعة ' * ((id % 5) + 1)}';

    // Initial 30 messages: ids 31..60.
    final recent = List.generate(30, (i) => _msg(id: 31 + i, body: variableBody(31 + i)));
    // Older 30 messages: ids 1..30.
    final older = List.generate(30, (i) => _msg(id: 1 + i, body: variableBody(1 + i)));

    when(() => cubit.fetchAllianceChat(
          beforeId: null,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: recent,
          hasMore: true,
          lastScannedId: 60,
          nextBeforeId: 31,
          pollIntervalSeconds: 5,
          maxLength: 300,
        ));

    when(() => cubit.fetchAllianceChat(
          beforeId: 31,
          afterId: null,
          limit: null,
        )).thenAnswer((_) async => AllianceChatPage(
          messages: older,
          hasMore: false,
          lastScannedId: 30,
          nextBeforeId: 1,
          pollIntervalSeconds: 5,
          maxLength: 300,
        ));

    await tester.pumpWidget(arabicApp(
      const AllianceChatScreen(
        allianceName: 'قرطبة',
        allianceTag: 'QRT',
        enablePolling: false,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    // Scroll to the top of the initial 30 messages so "Load older" is visible.
    final listFinder = find.byType(ListView);
    for (var i = 0; i < 12; i++) {
      if (find.text('تحميل رسائل أقدم').evaluate().isNotEmpty) break;
      await tester.drag(listFinder, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
    expect(find.text('تحميل رسائل أقدم'), findsOneWidget);

    // Record the on-screen Y position of message #31 before loading older messages.
    final anchorFinder = find.textContaining('رسالة #31 ');
    expect(anchorFinder, findsOneWidget);
    final beforeDy = tester.getTopLeft(anchorFinder).dy;

    await tester.tap(find.text('تحميل رسائل أقدم'));
    await tester.pumpAndSettle();

    // Message #31 must STILL be visible at virtually the same Y position!
    expect(tester.widget<ListView>(listFinder).reverse, isTrue);
    expect(anchorFinder, findsOneWidget);
    final afterDy = tester.getTopLeft(anchorFinder).dy;
    expect((afterDy - beforeDy).abs(), lessThan(5.0));
  });
}
