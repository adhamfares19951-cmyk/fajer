import 'dart:async';

import 'package:fajr_andalus/core/art/game_art.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/ui/game_kit2.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/data/mail.dart';
import 'package:fajr_andalus/features/city/data/reward.dart';
import 'package:fajr_andalus/features/city/view/battle_report_screen.dart';
import 'package:fajr_andalus/features/city/view/inventory_screen.dart';
import 'package:fajr_andalus/features/city/view/mail_screen.dart';
import 'package:fajr_andalus/features/city/view/reward_dialog.dart';
import 'package:fajr_andalus/features/city/view/scout_report_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

MailItem _battleMail(int id, {bool read = false, String opponent = 'حصن الريحان'}) =>
    MailItem(
      id: id,
      category: MailCategory.battle,
      title: opponent,
      battleReportId: 100 + id,
      readAt: read ? testNow.subtract(const Duration(hours: 1)) : null,
      createdAt: testNow.subtract(const Duration(minutes: 10)),
      expiresAt: testNow.add(const Duration(days: 14)),
      attachments: const Reward([]),
      hasAttachments: false,
      data: {
        'mode': 'pvp',
        'side': 'attacker',
        'outcome': 'victory',
        'attacker_name': 'مدينة ثائر',
        'defender_name': opponent,
        'attacker_hero_key': 'tariq_ibn_ziyad',
        'defender_hero_key': 'yusuf_ibn_tashfin',
        'attacker_coords': {'x': 210, 'y': 140},
        'defender_coords': {'x': 212, 'y': 148},
        'attacker': {
          'formation': 'spearhead',
          'initial_power': 60000,
          'remaining_power': 50600,
          'initial_total': 60000,
          'remaining_total': 51000,
          'wounded_total': 6700,
          'dead_total': 2300,
          'stacks': [
            {
              'type': 'infantry',
              'tier': 4,
              'initial': 25000,
              'remaining': 20000,
              'wounded': 3800,
              'dead': 1200,
            },
          ],
        },
        'defender': {
          'formation': 'shield_wall',
          'initial_power': 69300,
          'remaining_power': 11000,
          'initial_total': 48000,
          'remaining_total': 11000,
          'wounded_total': 18700,
          'dead_total': 18300,
          'stacks': [
            {
              'type': 'archer',
              'tier': 3,
              'initial': 14000,
              'remaining': 3500,
              'wounded': 5500,
              'dead': 5000,
            },
          ],
        },
        'loot': {
          'wheat': 1200000,
          'wood': 950000,
          'stone': 400000,
          'dinar': 180000,
          'iron': 60000,
        },
        'reasons': [
          {'code': 'type_counter', 'favored': 'attacker', 'dominant_type': 'infantry'},
          {'code': 'formation', 'favored': 'attacker', 'formation': 'spearhead'},
        ],
        'round_log': [
          {'round': 1, 'attacker_power': 58000, 'defender_power': 42000},
          {'round': 2, 'attacker_power': 50600, 'defender_power': 11000},
        ],
      },
    );

MailItem _scoutMail() => MailItem(
      id: 50,
      category: MailCategory.scout,
      title: 'حصن الريحان',
      createdAt: testNow.subtract(const Duration(minutes: 2)),
      expiresAt: testNow.add(const Duration(days: 14)),
      attachments: const Reward([]),
      hasAttachments: false,
      data: {
        'city_name': 'حصن الريحان',
        'palace_level': 20,
        'x': 212,
        'y': 148,
        'power': 1400000,
        'total_troops': 48000,
        'reinforcement_troops': 6000,
        'resources': {
          'wheat': 2100000,
          'wood': 1400000,
          'stone': 800000,
          'dinar': 300000,
          'iron': 90000,
        },
        'troops_detail': [
          {'type': 'infantry', 'tier': 3, 'count': 22000},
          {'type': 'archer', 'tier': 3, 'count': 14000},
          {'type': 'cavalry', 'tier': 2, 'count': 8000},
          {'type': 'siege', 'tier': 2, 'count': 4000},
        ],
      },
    );

Widget _scaledApp(
  Widget home, {
  required Locale locale,
  double textScale = 1.3,
  MockCityCubit? cubit,
}) {
  return arabicApp(
    locale: locale,
    cubit: cubit,
    Builder(
      builder: (context) => MediaQuery(
        // Test Ahem glyphs are ~2x wider than real fonts; 0.65 simulates 1.3x real text.
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale * 0.5)),
        child: home,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every GameArt UI-1 path exists in the app asset bundle', () async {
    final paths = <String>[
      for (final p in [
        'header_bar',
        'hero_platform',
        'list_card',
        'round_button',
        'section_ribbon',
        'victory_glow',
        'vs_badge',
      ])
        GameArt.kit2(p),
      for (final r in GameRarity.values) GameArt.rarityTile(r),
      for (final p in ['welcome', 'point', 'celebrate']) GameArt.advisor(p),
      for (final k in [
        'alliance',
        'army',
        'bag',
        'builder',
        'chat',
        'city',
        'events',
        'gifts',
        'heroes',
        'mail',
        'map',
        'power',
        'quests',
        'ranking',
        'search',
        'settings',
        'shop',
        'speedup',
      ])
        GameArt.menu(k),
      for (final k in [
        'bundle',
        'crown',
        'gift',
        'gold_1',
        'gold_2',
        'gold_3',
        'gold_4',
        'gold_5',
        'pass',
      ])
        GameArt.shop(k),
      for (final k in [
        'caravan',
        'challenge',
        'compensation',
        'epic',
        'hero_season',
        'journey',
        'league',
        'market',
        'welcome_back',
      ])
        GameArt.eventIcon(k),
      for (final k in [
        'attack',
        'defense',
        'energy',
        'gather',
        'load',
        'march_cap',
        'march_speed',
        'promote',
        'rally',
      ])
        GameArt.war(k),
      for (final k in [
        'commander',
        'medal_1',
        'medal_2',
        'medal_3',
        'r1',
        'r2',
        'r3',
        'r4',
        'r5',
      ])
        GameArt.rank(k),
      for (final k in [
        'castle',
        'crescent',
        'falcon',
        'horse',
        'lion',
        'palm',
        'ship',
        'star',
        'sword',
      ])
        GameArt.emblem(k),
      for (final k in [
        'brotherhood_pillar',
        'forge_master',
        'hero_commander',
        'lord_of_hosts',
        'medal_bronze',
        'medal_gold',
        'medal_silver',
        'palace_builder',
        'wisdom_seeker',
      ])
        GameArt.achievement(k),
      for (final k in [
        'ally_of_honor',
        'architect_of_zahra',
        'banner_bearer',
        'master_smith',
        'plate_bronze',
        'plate_gold',
        'plate_silver',
        'scholar_of_cordoba',
        'sword_of_andalus',
      ])
        GameArt.title(k),
      for (final r in ['wheat', 'wood', 'stone', 'dinar', 'iron'])
        GameArt.resource(r),
      for (final k in ['gold', 'crystal', 'hero_shard', 'summon_scroll', 'chest_royal_open'])
        GameArt.itemPicture(k),
      GameArt.castle,
      GameArt.goldCoin,
      GameArt.dinar,
      GameArt.iron,
      GameArt.emir,
      GameArt.summonSeal,
    ];

    for (final path in paths) {
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(0), reason: 'Missing asset: $path');
    }
  });

  testWidgets('Kit2Header centers title horizontally with or without gold balance',
      (tester) async {
    phone(tester, const Size(360, 640));

    for (final locale in const [Locale('ar'), Locale('en')]) {
      final title = locale.languageCode == 'ar' ? 'الحقيبة' : 'Inventory';
      for (final withGold in const [false, true]) {
        await tester.pumpWidget(
          arabicApp(
            locale: locale,
            Scaffold(
              body: Kit2Header(
                title: title,
                trailing: withGold ? const Kit2GoldBalance(gold: 28368) : null,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final headerRect = tester.getRect(find.byType(Kit2Header));
        final titleRect = tester.getRect(find.text(title));
        expect(
          (titleRect.center.dx - headerRect.center.dx).abs(),
          lessThanOrEqualTo(1.0),
          reason: 'locale=${locale.languageCode} withGold=$withGold',
        );

        final backRect = tester.getRect(find.byType(Kit2RoundButton));
        expect(titleRect.overlaps(backRect), isFalse);
        if (withGold) {
          final goldRect = tester.getRect(find.byType(Kit2GoldBalance));
          expect(titleRect.overlaps(goldRect), isFalse);
        }
      }
    }
  });

  testWidgets('all 6 UI-1 screens fit 360x640 at 1.3x text scale in AR and EN',
      (tester) async {
    phone(tester, const Size(360, 640));

    final bagItems = const [
      BagItem(
        itemKey: 'chest_wheat_50k',
        category: 'resource_chest',
        nameAr: 'صندوق قمح 50 ألف',
        nameEn: 'Wheat Chest 50K',
        quantity: 35,
      ),
      BagItem(
        itemKey: 'speedup_60m',
        category: 'speedup',
        nameAr: 'تسريع ساعة',
        nameEn: '60m Speedup',
        quantity: 21,
        minutes: 60,
      ),
      BagItem(
        itemKey: 'shield_3d',
        category: 'shield',
        nameAr: 'درع 3 أيام',
        nameEn: '3d Shield',
        quantity: 1,
        hours: 72,
      ),
    ];

    final mailbox = MailboxData(
      mails: [_battleMail(1), _scoutMail()],
      unread: const MailUnreadCounts(total: 2, battle: 1, scout: 1, system: 0),
      unclaimedCount: 0,
    );

    for (final locale in const [Locale('ar'), Locale('en')]) {
      final s = AppStrings(locale);
      final cubit = mockCity(testCity({'gold': 28368}));
      when(() => cubit.fetchMail(category: any(named: 'category')))
          .thenAnswer((_) async => mailbox);
      when(() => cubit.fetchInventory()).thenAnswer((_) async => bagItems);

      // Screens 1 & 2 (Summary, Armies, Rounds)
      await tester.pumpWidget(_scaledApp(
        BattleReportScreen(
          mail: _battleMail(1),
          now: testNow,
          onDelete: () {},
          onShowOnMap: () {},
        ),
        locale: locale,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(s.get('report_tab_armies')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(s.get('report_tab_rounds')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Screen 3 (Battle Log / MailScreen)
      await tester.pumpWidget(_scaledApp(
        const MailScreen(),
        locale: locale,
        cubit: cubit,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Screen 5 (InventoryScreen with tile open)
      await tester.pumpWidget(_scaledApp(
        const InventoryScreen(),
        locale: locale,
        cubit: cubit,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ItemTile).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Screen 23 (ScoutReportScreen)
      await tester.pumpWidget(_scaledApp(
        ScoutReportScreen(
          mail: _scoutMail(),
          now: testNow,
          onDelete: () {},
          onShowOnMap: () {},
        ),
        locale: locale,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Screen 30 (RewardDialog)
      await tester.pumpWidget(_scaledApp(
        Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showRewardDialog(
                ctx,
                const Reward([
                  RewardLine(RewardKind.gold, 100),
                  RewardLine(RewardKind.item, 5, key: 'speedup_60m'),
                  RewardLine(RewardKind.item, 2, key: 'chest_wood_50k'),
                  RewardLine(RewardKind.item, 1, key: 'shield_8h'),
                ]),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        locale: locale,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  group('MailScreen bulk selection, progress, and single reload at end', () {
    testWidgets('bulk delete shows progress (X of N) and reloads list once at the end',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      var fetchCount = 0;
      var remaining = [
        _battleMail(1, opponent: 'أول'),
        _battleMail(2, opponent: 'ثاني'),
        _battleMail(3, opponent: 'ثالث'),
      ];
      when(() => cubit.fetchMail(
              category: any(named: 'category'),
              battleReportId: any(named: 'battleReportId')))
          .thenAnswer((_) async {
        fetchCount++;
        return MailboxData(
          mails: List.of(remaining),
          unread: MailUnreadCounts(
            total: remaining.length,
            battle: remaining.length,
          ),
          unclaimedCount: 0,
        );
      });

      final deleteCompleters = <int, Completer<MailUnreadCounts?>>{};
      when(() => cubit.deleteMail(any())).thenAnswer((inv) {
        final id = inv.positionalArguments.first as int;
        final c = Completer<MailUnreadCounts?>();
        deleteCompleters[id] = c;
        return c.future;
      });

      await tester.pumpWidget(arabicApp(const MailScreen(), cubit: cubit));
      await tester.pumpAndSettle();
      expect(fetchCount, 1);

      // Select all 3 mails via bottom bar.
      await tester.tap(find.text(ar.get('log_select_all')));
      await tester.pumpAndSettle();
      expect(find.text(ar.get('log_unselect')), findsOneWidget);

      // Tap Delete -> confirmation dialog appears with count 3.
      await tester.tap(find.text(ar.mailDelete));
      await tester.pumpAndSettle();
      expect(find.text(ar.get('log_delete_many_title')), findsOneWidget);
      expect(find.text(ar.fill('log_delete_many_body', 3)), findsOneWidget);

      // Confirm deletion.
      await tester.tap(find.text(ar.mailDelete).last);
      await tester.pump();

      // Progress starts at 0 of 3 while item 1 is in flight; fetchMail NOT called again yet.
      expect(find.byKey(const ValueKey('mail_bulk_progress')), findsOneWidget);
      expect(find.text('جاري حذف الرسائل: 0 من 3'), findsOneWidget);
      expect(fetchCount, 1);

      // Finish #1 -> shows 1 of 3, still no reload.
      remaining.removeWhere((m) => m.id == 1);
      deleteCompleters[1]!.complete(const MailUnreadCounts(total: 2, battle: 2));
      await tester.pump();
      expect(find.text('جاري حذف الرسائل: 1 من 3'), findsOneWidget);
      expect(fetchCount, 1);

      // Finish #2 -> shows 2 of 3, still no reload.
      remaining.removeWhere((m) => m.id == 2);
      deleteCompleters[2]!.complete(const MailUnreadCounts(total: 1, battle: 1));
      await tester.pump();
      expect(find.text('جاري حذف الرسائل: 2 من 3'), findsOneWidget);
      expect(fetchCount, 1);

      // Finish #3 -> reloads ONCE at the end and clears progress.
      remaining.removeWhere((m) => m.id == 3);
      deleteCompleters[3]!.complete(const MailUnreadCounts());
      await tester.pumpAndSettle();

      expect(fetchCount, 2);
      expect(find.byKey(const ValueKey('mail_bulk_progress')), findsNothing);
      expect(find.text(ar.mailEmpty), findsOneWidget);
    });

    testWidgets(
        'bulk mark-read skips already-read items, shows progress, and reloads once at end',
        (tester) async {
      phone(tester, const Size(360, 640));
      final cubit = mockCity(testCity());
      var fetchCount = 0;
      when(() => cubit.fetchMail(
              category: any(named: 'category'),
              battleReportId: any(named: 'battleReportId')))
          .thenAnswer((_) async {
        fetchCount++;
        return MailboxData(
          mails: [
            _battleMail(10, read: false, opponent: 'أول'),
            _battleMail(11, read: true, opponent: 'ثاني'),
            _battleMail(12, read: false, opponent: 'ثالث'),
          ],
          unread: const MailUnreadCounts(total: 2, battle: 2),
          unclaimedCount: 0,
        );
      });

      final readCompleters = <int, Completer<MailUnreadCounts?>>{};
      when(() => cubit.markMailRead(any())).thenAnswer((inv) {
        final id = inv.positionalArguments.first as int;
        final c = Completer<MailUnreadCounts?>();
        readCompleters[id] = c;
        return c.future;
      });

      await tester.pumpWidget(arabicApp(const MailScreen(), cubit: cubit));
      await tester.pumpAndSettle();
      expect(fetchCount, 1);

      // Select all 3 (2 unread + 1 already read).
      await tester.tap(find.text(ar.get('log_select_all')));
      await tester.pumpAndSettle();

      // Tap Mark Read.
      await tester.tap(find.text(ar.get('log_mark_read')));
      await tester.pump();

      // Progress counts only the 2 unread items (skips #11).
      expect(find.text('جاري تعليم القراءة: 0 من 2'), findsOneWidget);
      expect(readCompleters.keys, [10]);
      expect(fetchCount, 1);

      readCompleters[10]!.complete(const MailUnreadCounts(total: 1, battle: 1));
      await tester.pump();
      expect(find.text('جاري تعليم القراءة: 1 من 2'), findsOneWidget);
      expect(readCompleters.keys, [10, 12]);
      expect(fetchCount, 1);

      readCompleters[12]!.complete(const MailUnreadCounts());
      await tester.pumpAndSettle();

      // Only 1 reload after all individual markMailRead requests finished.
      expect(fetchCount, 2);
      verifyNever(() => cubit.markMailRead(11));
      expect(find.byKey(const ValueKey('mail_bulk_progress')), findsNothing);
    });
  });
}
