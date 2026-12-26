import 'dart:async';

import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:fajr_andalus/features/city/view/last_chat_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

AllianceSummary _alliance([int id = 3]) => AllianceSummary(
      id: id,
      name: 'فرسان قرطبة',
      tag: 'QRT',
      emblem: 'crescent',
      rank: 1,
      honorPoints: 0,
    );

LatestAllianceMessage _latest(String? body) => (
      message: body == null
          ? null
          : AllianceChatMessage.fromJson({
              'id': body.hashCode,
              'sender_name': 'AmirB',
              'sender_city_id': 9,
              'body': body,
            }),
      pollIntervalSeconds: 20,
    );

final _strip = find.byKey(const ValueKey('last_chat_strip'));

void main() {
  late MockCityCubit cubit;
  late int calls;
  late Future<LatestAllianceMessage> Function() answer;

  setUp(() {
    cubit = mockCity(testCity());
    calls = 0;
    answer = () async => _latest('مرحبا\nيا حلفاء');
    when(() => cubit.fetchLatestAllianceMessage()).thenAnswer((_) {
      calls++;
      return answer();
    });
    when(() => cubit.load()).thenAnswer((_) async {});
  });

  Future<void> show(WidgetTester tester, AllianceSummary? alliance) async {
    await tester.pumpWidget(arabicApp(
      cubit: cubit,
      Scaffold(body: LastChatStrip(alliance: alliance)),
    ));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('no alliance: nothing shown and nothing asked', (tester) async {
    await show(tester, null);
    await tester.pump(const Duration(minutes: 1));
    expect(_strip, findsNothing);
    expect(calls, 0);
  });

  testWidgets('shows one line and follows new messages', (tester) async {
    await show(tester, _alliance());
    expect(find.textContaining('مرحبا يا حلفاء', findRichText: true),
        findsOneWidget);

    answer = () async => _latest('وصل المدد');
    await tester.pump(const Duration(seconds: 20));
    await tester.pump();
    expect(find.textContaining('وصل المدد', findRichText: true), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('an empty chat invites to start it', (tester) async {
    answer = () async => _latest(null);
    await show(tester, _alliance());
    expect(find.text(ar.get('alliance_chat_empty')), findsOneWidget);
  });

  testWidgets('a bad connection keeps the last line', (tester) async {
    await show(tester, _alliance());
    answer = () async =>
        throw const ApiException(message: 'network');
    await tester.pump(const Duration(seconds: 20));
    await tester.pump();
    expect(find.textContaining('مرحبا', findRichText: true), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
    expect(calls, 3);
  });

  testWidgets('asks nothing while covered, and refreshes on return',
      (tester) async {
    await show(tester, _alliance());
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(nav.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('covered')))));
    await tester.pumpAndSettle();
    final before = calls;
    await tester.pump(const Duration(minutes: 2));
    expect(calls, before);

    nav.pop();
    await tester.pumpAndSettle();
    expect(calls, before + 1);
  });

  testWidgets('asks nothing while the app is in the background',
      (tester) async {
    await show(tester, _alliance());
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(minutes: 2));
    expect(calls, 1);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, 2);
  });

  testWidgets('removed from the alliance: hides and reloads the city',
      (tester) async {
    await show(tester, _alliance());
    answer = () async =>
        throw const ApiException(message: 'no', code: 'not_in_alliance');
    await tester.pump(const Duration(seconds: 20));
    await tester.pump();
    expect(_strip, findsNothing);
    verify(() => cubit.load()).called(1);
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 2);
  });

  testWidgets('a late answer from the old alliance is dropped', (tester) async {
    final old = Completer<LatestAllianceMessage>();
    answer = () => old.future;
    await show(tester, _alliance(3));
    answer = () async => _latest('التحالف الجديد');
    await show(tester, _alliance(4));
    old.complete(_latest('سر التحالف القديم'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('القديم', findRichText: true), findsNothing);
    expect(find.textContaining('الجديد', findRichText: true), findsOneWidget);
  });

  testWidgets('a tap opens the chat', (tester) async {
    when(() => cubit.fetchAllianceChat(
          beforeId: any(named: 'beforeId'),
          afterId: any(named: 'afterId'),
          limit: any(named: 'limit'),
        )).thenAnswer((_) async => AllianceChatPage.fromJson(const {}));
    phone(tester);
    await show(tester, _alliance());
    await tester.tap(_strip);
    await tester.pumpAndSettle();
    expect(find.byType(AllianceChatScreen), findsOneWidget);
  });
}
