import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/clock/server_clock.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/alliance_chat_message.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/alliance_chat_screen.dart';
import 'package:fajr_andalus/features/city/view/alliance_screen.dart';
import 'package:fajr_andalus/features/city/view/army_sheet.dart';
import 'package:fajr_andalus/features/city/view/battle_screen.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:fajr_andalus/features/rally/bloc/war_cubit.dart';
import 'package:fajr_andalus/features/rally/data/rally_models.dart';
import 'package:fajr_andalus/features/rally/view/join_rally_sheet.dart';
import 'package:fajr_andalus/features/rally/view/open_rally_sheet.dart';
import 'package:fajr_andalus/features/rally/view/war_screen.dart';
import 'package:fajr_andalus/features/reinforcement/bloc/reinforcement_cubit.dart';
import 'package:fajr_andalus/features/reinforcement/data/reinforcement_models.dart';
import 'package:fajr_andalus/features/reinforcement/view/alliance_profile_dialog.dart';
import 'package:fajr_andalus/features/reinforcement/view/reinforcement_screen.dart';
import 'package:fajr_andalus/features/reinforcement/view/send_reinforcement_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockWarCubit extends MockCubit<WarState> implements WarCubit {}

class _MockReinfCubit extends MockCubit<ReinforcementState>
    implements ReinforcementCubit {}

class _MockSendReinfCubit extends MockCubit<SendReinforcementState>
    implements SendReinforcementCubit {}

class _MockAllianceProfileCubit extends MockCubit<AllianceProfileState>
    implements AllianceProfileCubit {}

Future<void> _loadCairo() async {
  final cairo = FontLoader(AppTheme.fontFamily)
    ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
  await cairo.load();
}

Map<String, dynamic> _allianceDetail(DateTime now) => {
      'id': 1,
      'name': 'فرسان الفجر',
      'tag': 'FJR',
      'emblem': 'sword',
      'join_mode': 'open',
      'power': 3420500,
      'max_members': 50,
      'rejoin_cooldown_hours': 24,
      'my_rank': 5,
      'my_honor': 12400,
      'donations_today': 4,
      'daily_donations_cap': 10,
      'donations': {
        'wheat': {'amount': 500, 'xp': 100, 'honor': 50},
        'wood': {'amount': 500, 'xp': 100, 'honor': 50},
        'stone': {'amount': 400, 'xp': 120, 'honor': 60},
        'dinar': {'amount': 300, 'xp': 150, 'honor': 80},
      },
      'members': [
        {
          'id': 1,
          'city_id': 1,
          'city_name': 'ثائر',
          'power': 82168,
          'palace_level': 21,
          'rank': 5,
          'honor_points': 12400,
          'is_me': true,
          'last_active_at':
              now.subtract(const Duration(seconds: 20)).toIso8601String(),
        },
        {
          'id': 2,
          'city_id': 12,
          'city_name': 'أحمد',
          'power': 78400,
          'palace_level': 20,
          'rank': 4,
          'honor_points': 6200,
          'is_me': false,
          'last_active_at':
              now.subtract(const Duration(hours: 2)).toIso8601String(),
        },
        {
          'id': 3,
          'city_id': 13,
          'city_name': 'سالم',
          'power': 54000,
          'palace_level': 18,
          'rank': 1,
          'honor_points': 1200,
          'is_me': false,
          'last_active_at':
              now.subtract(const Duration(hours: 5)).toIso8601String(),
        },
      ],
      'requests': [
        {
          'id': 91,
          'city_id': 99,
          'city_name': 'طارق',
          'power': 42000,
          'palace_level': 15,
        },
      ],
      'helps': [
        {
          'id': 101,
          'city_name': 'أحمد',
          'type': 'building_upgrade',
          'label_key': 'palace',
          'helps': 4,
          'max_helps': 10,
          'can_help': true,
          'finishes_at': now.add(const Duration(hours: 2)).toIso8601String(),
        },
      ],
      'techs': [
        {
          'key': 'collective_builders',
          'level': 3,
          'max_level': 5,
          'xp': 750,
          'xp_next': 1280,
          'effects': {'construction_speed': 0.02},
        },
      ],
      'shop': [
        {
          'key': 'universal_shard',
          'honor': 500,
          'reward_type': 'universal_shard',
          'weekly_cap': 5,
          'weekly_bought': 2,
        },
      ],
      'events': [
        {
          'id': 1,
          'type': 'joined',
          'actor_name': 'أحمد',
          'created_at':
              now.subtract(const Duration(minutes: 5)).toIso8601String(),
        },
      ],
    };

void main() {
  const ar = AppStrings(Locale('ar'));

  test('Piece 0 & Piece 2 art helpers: quarry interior and deterministic avatars',
      () {
    expect(
      GameArt.buildingInterior('quarry'),
      'assets/interiors/inside_warehouse.webp',
    );
    expect(GameArt.playerAvatar(12, isMe: true), GameArt.emir);
    expect(GameArt.playerAvatar(null, isMe: true), GameArt.emir);

    // Other players use only avatar_1..4 (avatar_5..8 wait for avatar picker),
    // and the same cityId always resolves to the same portrait.
    final allowed = {
      'assets/avatars/avatar_1.webp',
      'assets/avatars/avatar_2.webp',
      'assets/avatars/avatar_3.webp',
      'assets/avatars/avatar_4.webp',
    };
    final seen = <String>{};
    for (var id = -5; id <= 50; id++) {
      final first = GameArt.playerAvatar(id);
      final second = GameArt.playerAvatar(id);
      expect(first, second, reason: 'cityId $id must be deterministic');
      expect(
        allowed.contains(first),
        isTrue,
        reason: 'cityId $id returned unexpected portrait: $first',
      );
      seen.add(first);
    }
    expect(seen, equals(allowed));
    for (var i = 1; i <= 8; i++) {
      expect(
        File('assets/avatars/avatar_$i.webp').existsSync(),
        isTrue,
        reason: 'avatar_$i.webp must exist',
      );
    }
  });

  test('Coordinates helper keeps (x, y) LTR and unbreakable in chat & war cards',
      () {
    final xy = AppStrings.coords(214, 146);
    expect(xy.startsWith('\u2066'), isTrue);
    expect(xy.endsWith('\u2069'), isTrue);
    expect(xy.contains('214'), isTrue);
    expect(xy.contains('146'), isTrue);
    expect(xy.indexOf('214'), lessThan(xy.indexOf('146')));
    expect(xy.contains('\u00A0'), isTrue);
    expect(xy.contains(' '), isFalse);

    final campNotice = ar.rallyChatNoticeText(const {
      'target_type': 'big_raider_camp',
      'target_level': 10,
      'target_x': 214,
      'target_y': 146,
      'duration_minutes': 5,
    });
    expect(campNotice, contains(xy));
    // The bracket and the number stay on one line.
    expect(campNotice, contains('(مستوى\u00A010)'));

    final cityNotice = ar.rallyChatNoticeText(const {
      'target_type': 'city',
      'target_city_name': 'قرطبة',
      'target_x': 120,
      'target_y': 88,
      'duration_minutes': 10,
    });
    expect(cityNotice, contains(AppStrings.coords(120, 88)));
  });

  test('Shop badges with a fraction are written in the language of the screen',
      () {
    expect(ar.itemBadge('2.5K'), contains('2.5 ألف'));
    expect(ar.itemBadge('8h'), contains('8 س'));
    expect(ar.itemBadge('×3'), '×3');
    expect(const AppStrings(Locale('en')).itemBadge('2.5K'), '2.5K');
  });

  testWidgets('Piece 0: Army overview tab uses game_kit2 with zero GamePanel',
      (tester) async {
    phone(tester);
    final city = testCity({
      'buildings': [building(1, 'palace', 15), building(2, 'barracks', 15)],
      'troops': [
        {'type': 'infantry', 'tier': 3, 'count': 5000, 'wounded': 200},
      ],
    });
    final cubit = mockCity(city);
    await tester.pumpWidget(arabicApp(
      const Scaffold(
        body: ArmySheet(initialTab: ArmyTab.overview, fullScreen: true),
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(Kit2Card), findsWidgets);
    expect(find.byType(ItemTile), findsOneWidget);
    expect(find.byKey(const ValueKey('army_march_cap_text')), findsOneWidget);
    expect(find.text(ar.battleSim), findsOneWidget);
  });

  testWidgets(
      'Piece 1–3: Alliance Hub, Manage, Members, Tech, Help, Shop & No-Alliance buttons wire to cubit actions',
      (tester) async {
    phone(tester);
    final city = testCity({
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
    });
    final detail = _allianceDetail(testNow);
    final cubit = mockCity(city);
    when(cubit.fetchMyAlliance).thenAnswer((_) async => detail);
    when(() => cubit.respondAllianceRequest(91, approve: true))
        .thenAnswer((_) async => detail);
    when(() => cubit.respondAllianceRequest(91, approve: false))
        .thenAnswer((_) async => detail);
    when(() => cubit.setAllianceMemberRank(3, 3))
        .thenAnswer((_) async => detail);
    when(() => cubit.setAllianceMemberRank(2, 1))
        .thenAnswer((_) async => detail);
    when(() => cubit.transferAllianceLeadership(2))
        .thenAnswer((_) async => detail);
    when(() => cubit.kickAllianceMember(3)).thenAnswer((_) async => detail);
    when(() => cubit.donateAllianceTech(
          techKey: 'collective_builders',
          resource: 'wheat',
        )).thenAnswer((_) async => detail);
    when(() => cubit.helpAllianceAction(101)).thenAnswer((_) async => detail);
    when(cubit.helpAllAllianceActions).thenAnswer((_) async => detail);
    when(() => cubit.buyAllianceShopItem('universal_shard'))
        .thenAnswer((_) async => detail);

    // Hub (13)
    await tester.pumpWidget(arabicApp(const AllianceScreen(), cubit: cubit));
    await tester.pumpAndSettle();
    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    // Night 3 / stage 7 added the donation ranking tile to the hub, so it is six now.
    expect(find.byType(PictureCard), findsNWidgets(6));
    expect(find.byKey(const ValueKey('open_alliance_war_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('open_alliance_reinforcements_btn')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('open_alliance_tech_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('open_alliance_donations_btn')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('open_alliance_help_btn')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('open_alliance_shop_btn')), findsOneWidget);
    expect(find.textContaining('المستوى'), findsNothing);

    // Manage -> Approve & Reject
    await tester.tap(find.text(ar.allianceManage));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.approve));
    await tester.pumpAndSettle();
    verify(() => cubit.respondAllianceRequest(91, approve: true)).called(1);
    await tester.tap(find.text(ar.reject));
    await tester.pumpAndSettle();
    verify(() => cubit.respondAllianceRequest(91, approve: false)).called(1);
    expect(find.byKey(const ValueKey('alliance_leave_btn')), findsOneWidget);

    // Members (14): no "متواجد", no "2/4" cap, promote/demote/transfer/kick all work
    await tester.pumpWidget(arabicApp(
      const AllianceScreen(
        key: ValueKey('members_sec'),
        initialSection: AllianceSection.members,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(GamePanel), findsNothing);
    expect(find.textContaining('متواجد'), findsNothing);
    expect(find.textContaining('قبل'), findsWidgets);
    await tester.tap(find.text(ar.allianceByPower));
    await tester.pumpAndSettle();
    expect(find.text('أحمد'), findsOneWidget);

    // Open R4 member menu -> change rank to R1
    await tester.tap(find.text('أحمد'));
    await tester.pumpAndSettle();
    expect(find.text(ar.allianceOpenProfile), findsOneWidget);
    expect(find.text(ar.reinforceTitle), findsOneWidget);
    expect(find.text(ar.changeRank), findsOneWidget);
    expect(find.text(ar.transferLeader), findsOneWidget);
    await tester.tap(find.text(ar.changeRank));
    await tester.pumpAndSettle();
    for (var r = 1; r <= 4; r++) {
      expect(find.byKey(ValueKey('alliance_rank_pick_$r')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('alliance_rank_pick_1')));
    await tester.pumpAndSettle();
    verify(() => cubit.setAllianceMemberRank(2, 1)).called(1);

    // Open R1 member menu -> change rank to R3
    await tester.tap(find.text('سالم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.changeRank));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('alliance_rank_pick_3')));
    await tester.pumpAndSettle();
    verify(() => cubit.setAllianceMemberRank(3, 3)).called(1);

    // Tech (16): shows "تبرعت X من Y اليوم", opens resource picker, donates
    await tester.pumpWidget(arabicApp(
      const AllianceScreen(
        key: ValueKey('tech_sec'),
        initialSection: AllianceSection.tech,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(GamePanel), findsNothing);
    expect(find.text(ar.allianceDonatedToday(4, 10)), findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('alliance_donate_btn_collective_builders')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.resource('wheat')));
    await tester.pumpAndSettle();
    verify(() => cubit.donateAllianceTech(
          techKey: 'collective_builders',
          resource: 'wheat',
        )).called(1);

    // Help (18b): single help + fixed bottom Help All
    await tester.pumpWidget(arabicApp(
      const AllianceScreen(
        key: ValueKey('help_sec'),
        initialSection: AllianceSection.help,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.helpOne));
    await tester.pumpAndSettle();
    verify(() => cubit.helpAllianceAction(101)).called(1);
    await tester.tap(find.byKey(const ValueKey('alliance_help_all_btn')));
    await tester.pumpAndSettle();
    verify(cubit.helpAllAllianceActions).called(1);

    // Shop: tiles with weekly cap and buy action
    await tester.pumpWidget(arabicApp(
      const AllianceScreen(
        key: ValueKey('shop_sec'),
        initialSection: AllianceSection.shop,
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    expect(find.text(ar.allianceWeeklyCap(2, 5)), findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('alliance_shop_buy_universal_shard')));
    await tester.pumpAndSettle();
    verify(() => cubit.buyAllianceShopItem('universal_shard')).called(1);
  });

  testWidgets('Piece 1b: No-Alliance browse, join, and create call cubit',
      (tester) async {
    phone(tester);
    final cubit = mockCity(testCity());
    when(cubit.fetchMyAlliance).thenAnswer((_) async => null);
    when(() => cubit.fetchAlliances(q: any(named: 'q')))
        .thenAnswer((_) async => {
              'rules': {
                'create_cost_dinar': 500,
                'emblems': ['crescent', 'falcon', 'sword'],
              },
              'alliances': [
                {
                  'id': 5,
                  'name': 'صقور الأندلس',
                  'tag': 'FAL',
                  'emblem': 'falcon',
                  'join_mode': 'open',
                  'power': 50000,
                  'members_count': 10,
                  'max_members': 50,
                  'requested': false,
                },
              ],
            });
    when(() => cubit.joinAlliance(5)).thenAnswer((_) async => null);
    when(() => cubit.createAlliance(
          name: any(named: 'name'),
          tag: any(named: 'tag'),
          emblem: any(named: 'emblem'),
          joinMode: any(named: 'joinMode'),
        )).thenAnswer((_) async => null);

    await tester.pumpWidget(arabicApp(const AllianceScreen(), cubit: cubit));
    await tester.pumpAndSettle();
    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text(ar.searchBtn), findsOneWidget);

    await tester.tap(find.text(ar.joinNow));
    await tester.pumpAndSettle();
    verify(() => cubit.joinAlliance(5)).called(1);

    await tester.tap(find.text(ar.allianceCreate));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('alliance_create_submit_btn')));
    await tester.pumpAndSettle();
    verify(() => cubit.createAlliance(
          name: '',
          tag: '',
          emblem: 'crescent',
          joinMode: 'open',
        )).called(1);
  });

  testWidgets(
      'Piece 4: WarScreen, ReinforcementScreen & modals use game_kit2 and keep actions',
      (tester) async {
    phone(tester);
    final city = testCity({
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
      'troops': [
        {'type': 'infantry', 'tier': 3, 'count': 5000, 'wounded': 0},
      ],
    });
    final cubit = mockCity(city);
    when(cubit.load).thenAnswer((_) async {});
    final clock = ServerClock()..sync(testNow);

    final warCubit = _MockWarCubit();
    final rally = RallyInfo(
      id: 7,
      leaderCityId: 1,
      leaderName: 'ثائر',
      leaderX: 10,
      leaderY: 10,
      targetType: 'big_raider_camp',
      targetX: 15,
      targetY: 15,
      targetLabel: 'معسكر',
      targetLevel: 10,
      formation: 'balanced',
      durationMinutes: 5,
      status: 'gathering',
      maxTroops: 100000,
      currentTroops: 50000,
      participantsCount: 2,
      maxParticipants: 10,
      launchesAt: testNow.add(const Duration(minutes: 4)),
      isLeader: true,
      isParticipant: true,
      canJoin: false,
      canWithdraw: true,
      canCancel: true,
      participants: [
        RallyParticipantInfo(
          id: 9,
          cityId: 12,
          cityName: 'أحمد',
          isLeader: false,
          status: 'joined',
          troopsCount: 20000,
          arrivesAtLeader: testNow,
          canKick: true,
        ),
      ],
    );
    whenListen(
      warCubit,
      const Stream<WarState>.empty(),
      initialState: WarState(
        overview: WarOverview(
          rallies: [rally],
          incomingAttacks: const [],
          history: const [],
        ),
      ),
    );
    when(() => warCubit.cancel(7)).thenAnswer((_) async => true);
    when(() => warCubit.withdraw(7)).thenAnswer((_) async => true);
    when(() => warCubit.kick(7, 9)).thenAnswer((_) async => true);
    when(() => warCubit.load()).thenAnswer((_) async {});

    await tester.pumpWidget(arabicApp(
      RepositoryProvider<ServerClock>.value(
        value: clock,
        child: BlocProvider<WarCubit>.value(
          value: warCubit,
          child: const WarScreen(),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pump();
    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(Kit2Tabs<int>), findsOneWidget);
    expect(find.textContaining(AppStrings.coords(15, 15)), findsOneWidget);

    // Kick participant confirmation
    await tester.tap(find.byKey(const ValueKey('kick_participant_9')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.rallyKickButton).last);
    await tester.pumpAndSettle();
    verify(() => warCubit.kick(7, 9)).called(1);

    // Cancel rally confirmation
    await tester.tap(find.byKey(const ValueKey('war_cancel_btn_7')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.rallyCancelButton).last);
    await tester.pumpAndSettle();
    verify(() => warCubit.cancel(7)).called(1);

    // Reinforcements (18)
    final reinfCubit = _MockReinfCubit();
    final march = ReinforcementMarch(
      id: 21,
      direction: 'garrisoned',
      status: 'garrisoned',
      fromCityId: 12,
      fromCityName: 'أحمد',
      fromX: 10,
      fromY: 10,
      toX: 11,
      toY: 11,
      troopsCount: 4000,
      woundedCount: 0,
      troops: const [
        ReinforcementTroopStack(type: 'infantry', tier: 3, count: 4000),
      ],
      departsAt: testNow,
      arrivesAt: testNow,
    );
    whenListen(
      reinfCubit,
      const Stream<ReinforcementState>.empty(),
      initialState: ReinforcementState(
        overview: ReinforcementOverview(
          embassyLevel: 10,
          capacity: 20000,
          incomingCount: 0,
          garrisonedCount: 1,
          usedCapacity: 4000,
          incoming: const [],
          garrisoned: [march],
          outgoing: const [],
        ),
      ),
    );
    when(() => reinfCubit.sendBack(21)).thenAnswer((_) async => true);

    await tester.pumpWidget(arabicApp(
      BlocProvider<ReinforcementCubit>.value(
        value: reinfCubit,
        child: const ReinforcementScreen(),
      ),
      cubit: cubit,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(ItemTile), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reinforce_action_21')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ar.reinforceSendBack).last);
    await tester.pumpAndSettle();
    verify(() => reinfCubit.sendBack(21)).called(1);

    // Modals: zero GamePanel
    final sendCubit = _MockSendReinfCubit();
    whenListen(
      sendCubit,
      const Stream<SendReinforcementState>.empty(),
      initialState: const SendReinforcementState(
        target: ReinforcementTargetInfo(
          cityId: 12,
          cityName: 'أحمد',
          x: 10,
          y: 10,
          embassyLevel: 10,
          capacity: 20000,
          used: 4000,
          remaining: 16000,
        ),
      ),
    );
    await tester.pumpWidget(arabicApp(
      Scaffold(
        body: BlocProvider<SendReinforcementCubit>.value(
          value: sendCubit,
          child: const SendReinforcementSheet(
            targetCityId: 12,
            targetCityName: 'أحمد',
          ),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pump();
    expect(find.byType(GamePanel), findsNothing);

    final profCubit = _MockAllianceProfileCubit();
    whenListen(
      profCubit,
      const Stream<AllianceProfileState>.empty(),
      initialState: const AllianceProfileState(
        profile: AlliancePublicProfile(
          id: 1,
          name: 'فرسان الفجر',
          tag: 'FJR',
          emblem: 'sword',
          joinMode: 'open',
          power: 50000,
          membersCount: 1,
          maxMembers: 50,
          leaderName: 'ثائر',
          isMine: false,
          viewerInAlliance: false,
          requested: false,
          canJoin: true,
          members: [
            AlliancePublicMember(
              cityId: 1,
              cityName: 'ثائر',
              power: 50000,
              palaceLevel: 15,
              rank: 5,
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(arabicApp(
      BlocProvider<AllianceProfileCubit>.value(
        value: profCubit,
        child: const AllianceProfileDialog(
          allianceId: 1,
          allianceName: 'فرسان الفجر',
        ),
      ),
      cubit: cubit,
    ));
    await tester.pump();
    expect(find.byType(Kit2Section), findsOneWidget);
    expect(find.byType(Kit2Card), findsOneWidget);

    await tester.pumpWidget(arabicApp(
      RepositoryProvider<ServerClock>.value(
        value: clock,
        child: const Scaffold(
          body: OpenRallySheet(
            targetType: 'big_raider_camp',
            toX: 15,
            toY: 15,
            targetTitle: 'معسكر',
          ),
        ),
      ),
      cubit: cubit,
    ));
    await tester.pump();
    expect(find.byType(GamePanel), findsNothing);

    await tester.pumpWidget(arabicApp(
      RepositoryProvider<ServerClock>.value(
        value: clock,
        child: Scaffold(body: JoinRallySheet(rally: rally)),
      ),
      cubit: cubit,
    ));
    await tester.pump();
    expect(find.byType(GamePanel), findsNothing);
  });

  testWidgets(
      'Piece 5: BattleScreen, Chat (17) and Rankings (24) use game_kit2 and keep actions',
      (tester) async {
    phone(tester);
    final city = testCity({
      'troops': [
        {'type': 'infantry', 'tier': 2, 'count': 3000, 'wounded': 0},
      ],
    });
    final cubit = mockCity(city);
    when(() => cubit.simulateBattle(
          troops: any(named: 'troops'),
          formation: any(named: 'formation'),
          presetKey: any(named: 'presetKey'),
          heroId: any(named: 'heroId'),
        )).thenAnswer((_) async => null);
    when(() => cubit.practiceBattle(
          troops: any(named: 'troops'),
          formation: any(named: 'formation'),
          presetKey: any(named: 'presetKey'),
          heroId: any(named: 'heroId'),
        )).thenAnswer((_) async => null);
    when(cubit.fetchBattleReports).thenAnswer((_) async => const []);

    await tester.pumpWidget(arabicApp(const BattleScreen(), cubit: cubit));
    await tester.pumpAndSettle();
    expect(find.byType(GamePanel), findsNothing);
    expect(find.byType(GameTabs<int>), findsNothing);
    expect(find.byType(Kit2Tabs<int>), findsOneWidget);

    await tester.tap(find.text(ar.runSimulation));
    await tester.pumpAndSettle();
    verify(() => cubit.simulateBattle(
          troops: any(named: 'troops'),
          formation: any(named: 'formation'),
          presetKey: any(named: 'presetKey'),
          heroId: any(named: 'heroId'),
        )).called(1);

    await tester.tap(find.text(ar.runPractice));
    await tester.pumpAndSettle();
    verify(() => cubit.practiceBattle(
          troops: any(named: 'troops'),
          formation: any(named: 'formation'),
          presetKey: any(named: 'presetKey'),
          heroId: any(named: 'heroId'),
        )).called(1);

    await tester.tap(find.text(ar.battleReports));
    await tester.pumpAndSettle();
    verify(cubit.fetchBattleReports).called(1);
  });

  testWidgets(
      'All UI-4 screens render cleanly at 360x640 with Cairo 1.3x in AR and EN',
      (tester) async {
    await _loadCairo();
    final city = testCity({
      'alliance': {'id': 1, 'name': 'فرسان الفجر', 'tag': 'FJR', 'rank': 5},
      'troops': [
        {'type': 'infantry', 'tier': 4, 'count': 12000, 'wounded': 500},
      ],
    });
    final detail = _allianceDetail(testNow);
    final cubit = mockCity(city);
    when(cubit.fetchMyAlliance).thenAnswer((_) async => detail);
    when(() => cubit.fetchAllianceChat(
          afterId: any(named: 'afterId'),
          beforeId: any(named: 'beforeId'),
          limit: any(named: 'limit'),
        )).thenAnswer(
      (_) async => AllianceChatPage(
        messages: [
          AllianceChatMessage(
            id: 1,
            allianceId: 1,
            clientMessageId: 'm1',
            senderCityId: 12,
            senderName: 'أحمد',
            senderRank: 4,
            body: 'رسالة تجريبية طويلة قليلاً للتحقق من الالتفاف',
            isMine: false,
            createdAt: testNow,
          ),
        ],
        hasMore: false,
        nextBeforeId: null,
        lastScannedId: 1,
        pollIntervalSeconds: 5,
        maxLength: 300,
      ),
    );
    when(() => cubit.fetchRankings(type: any(named: 'type'))).thenAnswer(
      (_) async => const RankingBoard(
        type: 'cities',
        limit: 50,
        entries: [
          RankingEntry(rank: 1, id: 1, name: 'ثائر', power: 82168, isMine: true),
          RankingEntry(rank: 2, id: 12, name: 'أحمد', power: 78400),
          RankingEntry(rank: 3, id: 13, name: 'سالم', power: 71050),
          RankingEntry(rank: 4, id: 14, name: 'يوسف', power: 64300),
        ],
        myEntry: RankingEntry(
            rank: 1, id: 1, name: 'ثائر', power: 82168, isMine: true),
      ),
    );

    final screens = <(String, Widget)>[
      ('13 Hub', const AllianceScreen(initialSection: AllianceSection.hub)),
      ('14 Members', const AllianceScreen(initialSection: AllianceSection.members)),
      ('16 Tech', const AllianceScreen(initialSection: AllianceSection.tech)),
      ('18b Help', const AllianceScreen(initialSection: AllianceSection.help)),
      ('Shop', const AllianceScreen(initialSection: AllianceSection.shop)),
      ('Manage', const AllianceScreen(initialSection: AllianceSection.manage)),
      (
        '17 Chat',
        const AllianceChatScreen(
          allianceName: 'فرسان الفجر',
          allianceTag: 'FJR',
          enablePolling: false,
        ),
      ),
      ('24 Rankings', const RankingsScreen()),
      ('BattleScreen', const BattleScreen()),
      (
        'Army Overview',
        const Scaffold(
          body: ArmySheet(initialTab: ArmyTab.overview, fullScreen: true),
        ),
      ),
    ];

    for (final locale in const [Locale('ar'), Locale('en')]) {
      for (final (name, widget) in screens) {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          BlocProvider<CityCubit>.value(
            value: cubit,
            child: MaterialApp(
              locale: locale,
              theme: AppTheme.dark(),
              supportedLocales: AppStrings.supportedLocales,
              localizationsDelegates: const [
                AppStrings.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              builder: (_, child) => MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: child!,
              ),
              home: widget,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          tester.takeException(),
          isNull,
          reason: '$name failed in ${locale.languageCode} @ 360x640 1.3x',
        );
        expect(find.byType(GamePanel), findsNothing, reason: name);
      }
    }
  });
}
