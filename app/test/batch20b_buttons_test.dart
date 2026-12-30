import 'dart:async';

import 'package:fajr_andalus/core/api/api_client.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/battle_report_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/world_map_screen.dart';
import 'package:fajr_andalus/features/rally/data/rally_models.dart';
import 'package:fajr_andalus/features/rally/data/rally_repository.dart';
import 'package:fajr_andalus/features/rally/view/join_rally_sheet.dart';
import 'package:fajr_andalus/features/rally/view/open_rally_sheet.dart';
import 'package:fajr_andalus/features/rally/view/war_screen.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'support/city_harness.dart';

/// Presses the buttons of batch 20b in an app built like the real one: CityCubit lives
/// inside the home page, never above the Navigator, so a screen opened without it fails.
class _Tokens implements TokenStorage {
  @override
  Future<void> clear() async {}
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String token) async {}
}

final _api = ApiClient(tokenStorage: _Tokens());

class _Rallies extends RallyRepository {
  _Rallies({this.overview}) : super(api: _api);

  WarOverview? overview;
  bool overviewFails = false;
  bool cancelFails = false;
  final previews = <Completer<RallyJoinPreview>>[];
  final joined = <int>[];

  @override
  Future<WarOverview> getWarOverview() async {
    if (overviewFails) throw const ApiException(message: 'offline');
    return overview!;
  }

  @override
  Future<RallyInfo> cancel(int rallyId) async {
    if (cancelFails) {
      throw const ApiException(message: 'no', code: 'not_rally_participant');
    }
    return _rally(rallyId, status: 'cancelled');
  }

  @override
  Future<RallyInfo> joinRally({
    required int rallyId,
    required List<Map<String, dynamic>> troops,
  }) async {
    joined.add(troops.single['count'] as int);
    throw const ApiException(message: 'no', code: 'not_enough_troops');
  }

  @override
  Future<RallyJoinPreview> previewJoin({
    required int rallyId,
    required List<Map<String, dynamic>> troops,
  }) {
    final answer = Completer<RallyJoinPreview>();
    previews.add(answer);
    return answer.future;
  }
}

RallyInfo _rally(
  int id, {
  String status = 'gathering',
  int? reportId,
  bool canCancel = false,
  Map<String, dynamic> extra = const {},
}) =>
    RallyInfo.fromJson({
      'id': id,
      'leader_name': 'قائد $id',
      'target_type': 'city',
      'target_label': 'طليطلة',
      'status': status,
      'winner': status == 'resolved' ? 'attacker' : null,
      'has_report_mail': reportId != null,
      'battle_report_id': reportId,
      'max_troops': 2000,
      'current_troops': 500,
      'participants_count': 1,
      'can_cancel': canCancel,
      'launches_at': testNow.add(const Duration(minutes: 5)).toIso8601String(),
      ...extra,
    });

WarOverview _overview({
  List<RallyInfo> rallies = const [],
  List<RallyInfo> history = const [],
}) =>
    WarOverview(rallies: rallies, incomingAttacks: const [], history: history);

City _city({bool inAlliance = true, List<Map<String, dynamic>>? marches}) =>
    testCity({
      'alliance': inAlliance
          ? {'id': 10, 'name': 'بنو أمية', 'tag': 'UMA', 'rank': 5}
          : null,
      'troops': [
        {'type': 'infantry', 'tier': 1, 'count': 400, 'wounded': 0},
      ],
      'army': {'march_cap': 800, 'defense_line_cap': 1200},
      'max_marches': 2,
      'marches': marches ?? const [],
    });

MailItem _report(int reportId, Map<String, dynamic> data) => MailItem.fromJson({
      'id': 1000 + reportId,
      'category': 'battle',
      'title': 'طليطلة',
      'battle_report_id': reportId,
      'read_at': testNow.toIso8601String(),
      'expires_at': testNow.add(const Duration(days: 9)).toIso8601String(),
      'data': {'outcome': 'victory', 'side': 'attacker', 'mode': 'pvp', ...data},
    });

MailboxData _box(List<MailItem> mails) => MailboxData(
      mails: mails,
      unread: const MailUnreadCounts(),
      unclaimedCount: 0,
    );

CityCubit _loadable(City city) {
  final cubit = mockCity(city);
  when(cubit.load).thenAnswer((_) async {});
  return cubit;
}

RallyJoinPreview _okPreview() => RallyJoinPreview(
      rallyId: 1,
      travelSeconds: 60,
      arrivesAt: testNow,
      launchesAt: testNow,
      tooFar: false,
      palaceGapBlocked: false,
      marchCap: 800,
      rallyMaxTroops: 2000,
      rallyCurrentTroops: 500,
      rallyRemainingCapacity: 1500,
      participantsCount: 1,
      maxParticipants: 10,
      energyCost: 0,
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _pumpApp(
  WidgetTester tester,
  CityCubit cubit,
  _Rallies rallies,
  void Function(BuildContext) open,
) async {
  await tester.pumpWidget(MultiRepositoryProvider(
    providers: [
      RepositoryProvider.value(value: ServerClock()..sync(testNow)),
      RepositoryProvider<RallyRepository>.value(value: rallies),
      RepositoryProvider.value(value: ReinforcementRepository(api: _api)),
    ],
    child: arabicApp(BlocProvider<CityCubit>.value(
      value: cubit,
      child: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => open(context),
            child: const Text('open'),
          ),
        ),
      ),
    )),
  ));
  await tester.pump();
  await tester.tap(find.text('open'));
  await _settle(tester);
}

void main() {
  group('war screen buttons', () {
    testWidgets('View report opens the report of that very rally',
        (tester) async {
      phone(tester);
      final cubit = mockCity(_city());
      // Report 77 is older than the newest mails, so the plain list does not hold it.
      when(() => cubit.fetchMail()).thenAnswer((_) async => _box([
            _report(5, {'attacker_name': 'آخر'})
          ]));
      when(() => cubit.fetchMail(battleReportId: 77)).thenAnswer(
          (_) async => _box([_report(77, {'attacker_name': 'طارق'})]));
      final rallies = _Rallies(
          overview: _overview(
              history: [_rally(21, status: 'resolved', reportId: 77)]));

      await _pumpApp(tester, cubit, rallies,
          (c) => showWarScreen(c, rallyId: 21));
      await tester
          .tap(find.byKey(const ValueKey('war_history_report_btn_21')));
      await _settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(BattleReportScreen), findsOneWidget);
      expect(find.textContaining('طارق'), findsWidgets);
      expect(find.text(ar.mailReportGone), findsNothing);
      verify(() => cubit.fetchMail(battleReportId: 77)).called(1);
    });

    testWidgets('a deleted report says so', (tester) async {
      phone(tester);
      final cubit = mockCity(_city());
      when(() => cubit.fetchMail(
              battleReportId: any(named: 'battleReportId')))
          .thenAnswer((_) async => _box(const []));
      await _pumpApp(tester, cubit, _Rallies(),
          (c) => showMailScreen(c, battleReportId: 77));

      expect(find.text(ar.mailReportGone), findsOneWidget);
    });

    testWidgets('Join alliance opens the alliance screen in its place',
        (tester) async {
      phone(tester);
      final cubit = mockCity(_city(inAlliance: false));
      when(cubit.fetchMyAlliance).thenAnswer((_) async => null);
      when(() => cubit.fetchAlliances(q: any(named: 'q')))
          .thenAnswer((_) async => {'alliances': <dynamic>[]});

      await _pumpApp(tester, cubit, _Rallies(), showWarScreen);
      await tester.tap(find.byKey(const ValueKey('war_join_alliance_btn')));
      await _settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(AllianceScreen), findsOneWidget);
      expect(find.byType(WarScreen, skipOffstage: false), findsNothing);
    });

    testWidgets('a cancel that worked is not called a failure when refresh fails',
        (tester) async {
      phone(tester);
      final cubit = mockCity(_city());
      when(cubit.load).thenAnswer((_) async {});
      final rallies =
          _Rallies(overview: _overview(rallies: [_rally(3, canCancel: true)]));
      await _pumpApp(tester, cubit, rallies, showWarScreen);

      Future<void> cancel() async {
        await tester.tap(find.byKey(const ValueKey('war_cancel_btn_3')));
        await _settle(tester);
        await tester.tap(find.widgetWithText(GameButton, ar.rallyCancelButton).last);
        await _settle(tester);
      }

      rallies.overviewFails = true;
      await cancel();
      expect(find.text(ar.warRefreshFailed), findsOneWidget);
      expect(find.text(ar.error(null, network: true)), findsNothing);
      verify(cubit.load).called(1);

      rallies
        ..overviewFails = false
        ..cancelFails = true;
      await cancel();
      expect(find.text(ar.error('not_rally_participant')), findsOneWidget);
      verifyNever(cubit.load);
    });
  });

  group('chat notice', () {
    Future<void> openFromChat(WidgetTester tester, WarOverview overview) async {
      phone(tester);
      final cubit = mockCity(_city());
      when(() => cubit.fetchAllianceChat(
            beforeId: any(named: 'beforeId'),
            afterId: any(named: 'afterId'),
            limit: any(named: 'limit'),
          )).thenAnswer((_) async => AllianceChatPage(
            messages: [
              AllianceChatMessage.fromJson({
                'id': 9,
                'type': 'rally_open',
                'body': 'x',
                'sender_name': 'طارق',
                'meta': {
                  'rally_id': 42,
                  'target_type': 'city',
                  'target_city_name': 'طليطلة',
                },
              })
            ],
            hasMore: false,
            lastScannedId: 9,
            nextBeforeId: null,
            pollIntervalSeconds: 5,
            maxLength: 300,
          ));
      await _pumpApp(
        tester,
        cubit,
        _Rallies(overview: overview),
        (c) => Navigator.of(c).push(MaterialPageRoute<void>(
          builder: (_) => BlocProvider<CityCubit>.value(
            value: cubit,
            child: const AllianceChatScreen(
                allianceName: 'أ', allianceTag: 'UMA', enablePolling: false),
          ),
        )),
      );
      await tester.tap(find.byKey(const ValueKey('chat_rally_open_9')));
      await _settle(tester);
      await _settle(tester);
    }

    bool isHighlighted(WidgetTester tester, int id) =>
        tester
            .widget<Container>(find.byKey(ValueKey('war_rally_card_$id')))
            .decoration !=
        null;

    testWidgets('an active rally comes first and highlighted', (tester) async {
      await openFromChat(
          tester, _overview(rallies: [_rally(41), _rally(42)]));
      expect(isHighlighted(tester, 42), isTrue);
      expect(isHighlighted(tester, 41), isFalse);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('war_rally_card_42'))).dy,
        lessThan(tester
            .getTopLeft(find.byKey(const ValueKey('war_rally_card_41')))
            .dy),
      );
      expect(find.text(ar.rallyNoLongerAvailable), findsNothing);
    });

    testWidgets('a finished rally opens in the history', (tester) async {
      await openFromChat(
        tester,
        _overview(
            rallies: [_rally(41)], history: [_rally(42, status: 'resolved')]),
      );
      expect(isHighlighted(tester, 42), isTrue);
      expect(find.byKey(const ValueKey('war_rally_card_41')), findsNothing);
    });

    testWidgets('a vanished rally is explained', (tester) async {
      await openFromChat(tester, _overview(rallies: [_rally(41)]));
      expect(find.text(ar.rallyNoLongerAvailable), findsOneWidget);
    });
  });

  group('rally battle mail', () {
    Future<void> openReport(
        WidgetTester tester, Map<String, dynamic> data) async {
      phone(tester, const Size(500, 1400));
      final cubit = mockCity(_city());
      when(() => cubit.fetchMail())
          .thenAnswer((_) async => _box([_report(8, data)]));
      await _pumpApp(tester, cubit, _Rallies(),
          (c) => showMailScreen(c, battleReportId: 8));
    }

    testWidgets('shows my share, and the total only as the total',
        (tester) async {
      await openReport(tester, {
        'loot': {'wheat': 50000},
        'rally_participant': {
          'initial_total': 100,
          'loot': {'wheat': 25000},
        },
      });
      expect(find.text(ar.rallyYourShare), findsOneWidget);
      expect(find.text(ar.get('report_loot')), findsNothing);
      expect(find.text(ar.compactAmount(25000)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mail_rally_total_loot')),
          matching: find.text(ar.compactAmount(50000)),
        ),
        findsOneWidget,
      );
      // 50,000 appears only inside the total-loot section, never as the player's share.
      expect(find.text(ar.compactAmount(50000)), findsOneWidget);
    });

    testWidgets('shows the camp reward in full', (tester) async {
      await openReport(tester, {
        'mode': 'pve',
        'loot': <dynamic>[],
        'rally_participant': {
          'loot': {'wood': 4000},
          'materials': [
            {'material_key': 'manuscript', 'quality': 'green', 'quantity': 2}
          ],
          'gems': [
            {'gem_key': 'infantry_attack', 'grade': 1, 'quantity': 1}
          ],
          'xp': 350,
          'reward_capped': false,
        },
      });
      expect(find.text(ar.compactAmount(4000)), findsOneWidget);
      expect(find.text(AppStrings.ltr('+350 XP')), findsOneWidget);
      final tiles = tester.widgetList<ItemTile>(find.byType(ItemTile)).toList();
      expect(
        tiles.any((t) =>
            t.name ==
                '${ar.materialName('manuscript')} · ${ar.qualityName('green')}' &&
            t.bottom == '2'),
        isTrue,
      );
      expect(
        tiles.any((t) =>
            t.name.startsWith(ar.gemName('infantry_attack')) &&
            t.bottom == '1'),
        isTrue,
      );
      expect(find.byKey(const ValueKey('mail_rally_reward_capped')),
          findsNothing);
    });

    testWidgets('says when the daily limit was reached', (tester) async {
      // PHP sends an empty map as an empty list.
      await openReport(tester, {
        'mode': 'pve',
        'loot': <dynamic>[],
        'rally_participant': {
          'loot': <dynamic>[],
          'materials': <dynamic>[],
          'gems': <dynamic>[],
          'xp': 0,
          'reward_capped': true,
        },
      });
      expect(tester.takeException(), isNull);
      expect(find.text(ar.rallyRewardCapped), findsOneWidget);
      expect(find.text(ar.rallyYourShare), findsNothing);
    });

    testWidgets('a solo report still says "loot"', (tester) async {
      await openReport(tester, {
        'loot': {'wheat': 700},
      });
      expect(find.text(ar.get('report_loot')), findsOneWidget);
      expect(find.text(ar.rallyYourShare), findsNothing);
    });
  });

  group('join sheet preview', () {
    RallyJoinPreview preview({bool tooFar = false}) => RallyJoinPreview(
          rallyId: 1,
          travelSeconds: 60,
          arrivesAt: testNow,
          launchesAt: testNow,
          tooFar: tooFar,
          palaceGapBlocked: false,
          marchCap: 800,
          rallyMaxTroops: 2000,
          rallyCurrentTroops: 500,
          rallyRemainingCapacity: 1500,
          participantsCount: 1,
          maxParticipants: 10,
          energyCost: 0,
        );
    bool canJoin(WidgetTester tester) =>
        tester
            .widget<GameButton>(
                find.byKey(const ValueKey('join_rally_submit_btn')))
            .onTap !=
        null;

    testWidgets('an older answer arriving last is ignored', (tester) async {
      phone(tester);
      final rallies = _Rallies();
      await _pumpApp(tester, _loadable(_city()), rallies,
          (c) => showJoinRallySheet(c, rally: _rally(1)));
      expect(rallies.previews, hasLength(1));
      expect(canJoin(tester), isFalse);

      await tester.drag(
          find.byKey(const ValueKey('join_rally_slider_infantry:1')),
          const Offset(120, 0));
      await tester.pump();
      expect(canJoin(tester), isFalse);
      await _settle(tester);
      expect(rallies.previews.length, greaterThan(1));

      rallies.previews.last.complete(preview());
      await _settle(tester);
      expect(canJoin(tester), isTrue);

      rallies.previews.first.complete(preview(tooFar: true));
      await _settle(tester);
      expect(find.text(ar.error('too_far_for_rally')), findsNothing);
      expect(canJoin(tester), isTrue);
    });

    testWidgets('a failed preview blocks joining until a retry works',
        (tester) async {
      phone(tester);
      final rallies = _Rallies();
      await _pumpApp(tester, _loadable(_city()), rallies,
          (c) => showJoinRallySheet(c, rally: _rally(1)));
      rallies.previews.last.completeError(const ApiException(message: 'off'));
      await _settle(tester);
      expect(find.byKey(const ValueKey('join_rally_preview_error')),
          findsOneWidget);
      expect(canJoin(tester), isFalse);

      await tester.tap(find.byKey(const ValueKey('join_rally_preview_retry')));
      await tester.pump();
      rallies.previews.last.complete(preview());
      await _settle(tester);
      expect(find.byKey(const ValueKey('join_rally_preview_error')),
          findsNothing);
      expect(canJoin(tester), isTrue);
    });
  });

  group('emulator findings', () {
    testWidgets('a refused join brings the real troop count', (tester) async {
      phone(tester);
      City withTroops(int count) => testCity({
            'troops': [
              {'type': 'infantry', 'tier': 1, 'count': count, 'wounded': 0},
            ],
            'army': {'march_cap': 800},
            'max_marches': 2,
          });
      final cubit = mockCity(withTroops(400));
      var city = withTroops(400);
      when(cubit.load).thenAnswer((_) async {
        when(() => cubit.state).thenReturn(CityState(city: city, now: testNow));
      });
      final rallies = _Rallies();
      await _pumpApp(tester, cubit, rallies,
          (c) => showJoinRallySheet(c, rally: _rally(1)));
      rallies.previews.last.complete(_okPreview());
      await _settle(tester);

      city = withTroops(390); // attacked meanwhile
      await tester.tap(find.byKey(const ValueKey('join_rally_submit_btn')));
      await _settle(tester);
      expect(rallies.joined, [400]);
      expect(find.text(ar.error('not_enough_troops')), findsOneWidget);
      rallies.previews.last.complete(_okPreview());
      await _settle(tester);

      await tester.tap(find.byKey(const ValueKey('join_rally_submit_btn')));
      await _settle(tester);
      expect(rallies.joined, [400, 390]);
    });

    testWidgets('a lone leader is told the rally needs more players',
        (tester) async {
      phone(tester);
      await _pumpApp(
        tester,
        mockCity(_city()),
        _Rallies(
          overview: _overview(rallies: [
            _rally(1, extra: {'min_participants': 2}),
            _rally(2, extra: {'min_participants': 2, 'participants_count': 2}),
          ]),
        ),
        showWarScreen,
      );
      expect(find.byKey(const ValueKey('war_min_participants_1')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('war_min_participants_2')), findsNothing);
      // The arrow icon sits between the leader and the target, reading right to left in Arabic.
      final card1 = find.byKey(const ValueKey('war_rally_card_1'));
      final leader = find.descendant(of: card1, matching: find.text('قائد 1'));
      final target = find.descendant(of: card1, matching: find.text('طليطلة'));
      expect(leader, findsOneWidget);
      expect(target, findsOneWidget);
      expect(
        find.descendant(of: card1, matching: find.byIcon(Icons.arrow_forward)),
        findsOneWidget,
      );
      expect(tester.getCenter(leader).dx, greaterThan(tester.getCenter(target).dx));
    });

    testWidgets('the text of a rally card stays inside its frame',
        (tester) async {
      phone(tester);
      await _pumpApp(tester, mockCity(_city()),
          _Rallies(overview: _overview(rallies: [_rally(1)])), showWarScreen);
      final card =
          tester.getRect(find.byKey(const ValueKey('war_rally_card_1')));
      final title = tester.getRect(find.text('قائد 1'));
      expect(card.right - title.right, greaterThanOrEqualTo(18));
      expect(title.top - card.top, greaterThanOrEqualTo(18));
    });

    testWidgets('the open sheet has no raw words', (tester) async {
      phone(tester);
      await _pumpApp(
        tester,
        _loadable(_city()),
        _Rallies(),
        (c) => showOpenRallySheet(
          c,
          targetType: 'big_raider_camp',
          toX: 1,
          toY: 2,
          targetTitle: 'معسكر',
        ),
      );
      expect(find.text('التشكيلة'), findsOneWidget);
      expect(find.textContaining('الهمة: '), findsOneWidget);
      expect(find.textContaining('formation'), findsNothing);
      expect(find.textContaining('energy'), findsNothing);
    });

    testWidgets('all five buttons of an enemy city fit a narrow phone',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(_city());
      when(() => cubit.fetchMapChunk(x: any(named: 'x'), y: any(named: 'y')))
          .thenAnswer((_) async => {
                'map_size': 500,
                'radius': 6,
                'region': 'plains',
                'tiles': [
                  {
                    'id': 1,
                    'x': 200,
                    'y': 200,
                    'type': 'city',
                    'level': 1,
                    'city': {
                      'id': 6,
                      'name': 'طليطلة',
                      'palace_level': 1,
                      'power': 10,
                    },
                  },
                ],
              });
      await _pumpApp(
        tester,
        cubit,
        _Rallies(),
        (c) => Navigator.of(c).push(MaterialPageRoute<void>(
          builder: (_) => BlocProvider<CityCubit>.value(
            value: cubit,
            child: const WorldMapScreen(initialX: 200, initialY: 200),
          ),
        )),
      );
      await tester.tap(find.byKey(const Key('world_map_canvas')));
      await _settle(tester);
      for (final label in [
        ar.scout,
        ar.get('map_attack'),
        ar.mapActionRally,
        ar.get('player_profile'),
        ar.blockPlayer,
      ]) {
        final button = find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is Column),
        );
        final rect = tester.getRect(button.first);
        expect(rect.left, greaterThanOrEqualTo(0), reason: label);
        expect(rect.right, lessThanOrEqualTo(360), reason: label);
      }
    });

    test('the big camp has a name in reports', () {
      const en = AppStrings(Locale('en'));
      expect(ar.battleTarget('big_raider_camp'), 'معسكر غزاة كبير');
      expect(en.battleTarget('big_raider_camp'), 'Big Raider Camp');
      expect(ar.error('kicked_from_rally'),
          isNot(ar.error('no_such_code')));
    });
  });

  testWidgets('a failed alliance load offers a retry, not "no alliance"',
      (tester) async {
    phone(tester);
    final cubit = mockCity(_city());
    var fails = true;
    when(cubit.fetchMyAlliance).thenAnswer((_) async {
      if (fails) throw const ApiException(message: 'offline');
      return {'name': 'فرسان قرطبة', 'my_rank': 1, 'members': <dynamic>[]};
    });
    await _pumpApp(tester, cubit, _Rallies(), showAllianceScreen);
    expect(find.byKey(const ValueKey('alliance_load_error')), findsOneWidget);
    expect(find.text(ar.allianceCreate), findsNothing);

    fails = false;
    await tester.tap(find.byKey(const ValueKey('alliance_retry_btn')));
    await _settle(tester);
    expect(find.textContaining('فرسان قرطبة'), findsWidgets);

    // Losing the connection later keeps the alliance on screen.
    fails = true;
    await tester.tap(find.byIcon(Icons.refresh).first);
    await _settle(tester);
    expect(find.textContaining('فرسان قرطبة'), findsWidgets);
    expect(find.byKey(const ValueKey('alliance_load_error')), findsNothing);
  });

  group('waiting rally march', () {
    Map<String, dynamic> march(DateTime? launches) => {
          'id': 1,
          'purpose': 'rally',
          'status': 'rally_waiting',
          'from_x': 1,
          'from_y': 1,
          'to_x': 5,
          'to_y': 5,
          'departs_at':
              testNow.subtract(const Duration(minutes: 3)).toIso8601String(),
          'arrives_at':
              testNow.subtract(const Duration(minutes: 1)).toIso8601String(),
          'rally_id': 7,
          'rally_launches_at': launches?.toIso8601String(),
        };

    test('is due at the launch, not at its own past arrival', () {
      final m =
          MarchInfo.fromJson(march(testNow.add(const Duration(minutes: 4))));
      expect(m.isDueAt(testNow), isFalse);
      expect(m.leftAt(testNow), const Duration(minutes: 4));
      expect(m.isDueAt(testNow.add(const Duration(minutes: 4))), isTrue);
    });

    test('has words in both languages', () {
      const en = AppStrings(Locale('en'));
      expect(ar.marchPurpose('rally'), 'حشد');
      expect(ar.marchStatus('rally_waiting'), 'بانتظار الانطلاق');
      expect(en.marchPurpose('rally'), 'Rally');
      expect(en.marchStatus('rally_waiting'), 'Waiting to set off');
    });

    testWidgets('the map bar shows words and no dead 00:00 clock',
        (tester) async {
      phone(tester);
      for (final launches in [
        testNow.add(const Duration(minutes: 4)),
        testNow,
      ]) {
        final cubit = mockCity(_city(marches: [march(launches)]));
        await _pumpApp(tester, cubit, _Rallies(), showWorldMapScreen);
        expect(find.textContaining('بانتظار الانطلاق'), findsOneWidget);
        expect(find.textContaining('rally_waiting'), findsNothing);
        expect(find.textContaining(' 0:00'), findsNothing);
        expect(find.textContaining('\u20664:00'),
            launches == testNow ? findsNothing : findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    });
  });
}
