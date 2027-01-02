import 'dart:async';

import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/view/title_sheet_body.dart';
import 'package:fajr_andalus/features/city/view/emir_forge_screen.dart';
import 'package:fajr_andalus/features/city/view/heroes_screen.dart';
import 'package:fajr_andalus/features/city/view/events_screen.dart';
import 'package:fajr_andalus/features/city/view/quality_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

/// UI-7: the emir screen and the heroes roster, checked against what the server says.
/// Each of these fails on the screen as it was before the fix it guards.

Map<String, dynamic> _gear(int id, String slot, {List<Map<String, dynamic>> gems = const []}) => {
      'id': id,
      'set_key': 'zahra_builders',
      'slot_type': slot,
      'quality': 'green',
      'equipped_slot': slot,
      'stats': {'construction_speed': 0.015},
      'power': 400,
      'gems': gems,
    };

Map<String, dynamic> _gem(int socket, int grade) => {
      'socket': socket,
      'gem_key': 'ruby_infantry',
      'grade': grade,
      'stat': 'infantry_attack',
      'bonus': 0.01 * grade,
    };

Map<String, dynamic> _skillNode(String key, int stage, int level) => {
      'key': key,
      'stage': stage,
      'level': level,
      'max_level': 5,
      'stat': 'construction_speed',
      'per_level': 0.02,
    };

Map<String, dynamic> _emir({
  Map<String, int> setCounts = const {},
  List<Map<String, dynamic>> items = const [],
  List<Map<String, dynamic>> nodes = const [],
}) =>
    {
      'level': 42,
      'xp': 7400,
      'xp_next': 10000,
      'set_counts': setCounts,
      'items': items,
      'loadout_slots': 2,
      'loadout_max_slots': 4,
      'skills': {
        'available_points': 6,
        'spent_points': 4,
        'stage_requirements': {'1': 0, '2': 5, '3': 10},
        'nodes': nodes,
        'active': [],
      },
    };

/// The forge sets the client receives, with the server's own thresholds.
final _forge = {
  'level': 6,
  'sets': [
    {
      'key': 'zahra_builders',
      'enemy': 'caravan_events',
      'recipe_materials': {},
      // server/config/game/forge.php, zahra_builders, copied and not invented.
      'set_bonuses': {
        '2': {'construction_speed': 0.04},
        '4': {'stone_production': 0.05, 'wood_production': 0.05},
        '6': {'construction_speed': 0.08},
      },
    },
  ],
};

Map<String, dynamic> _hero(String key, String rarity, int level, int stars) => {
      'id': key.hashCode.abs() % 1000,
      'key': key,
      'rarity': rarity,
      'troop_type': 'infantry',
      'specialty': 'infantry_attack',
      'scope': 'march',
      'recruited': true,
      'level': level,
      'stars': stars,
      'shards': 0,
      'recruit_shards': 10,
      'next_star_shards': 20,
      'level_up_dinar': 1500,
      'stats': {'attack': 100, 'defense': 100, 'leadership': 100, 'power': 3000},
      'skills': [],
    };

void main() {
  testWidgets('four pieces give the four-piece bonuses, added up like the server',
      (tester) async {
    phone(tester);
    final city = testCity({
      'gold': 28368,
      'emir': _emir(
        setCounts: {'zahra_builders': 4},
        items: [
          _gear(1, 'head'),
          _gear(2, 'chest'),
          _gear(3, 'weapon'),
          _gear(4, 'gloves'),
        ],
      ),
      'forge': _forge,
    });
    await tester.pumpWidget(arabicApp(const EmirForgeScreen(), cubit: mockCity(city)));
    await tester.pump();

    // forge.php: four pieces reach the two-piece bonus (construction 4%) and the
    // four-piece one (stone 5% and wood 5%). All three, not just the last threshold.
    expect(find.textContaining('+5%', skipOffstage: false), findsNWidgets(2));
    expect(find.textContaining('+4%', skipOffstage: false), findsWidgets);
    expect(find.textContaining('+12%', skipOffstage: false), findsNothing);
  });

  testWidgets('six pieces add the two-piece and six-piece construction bonuses',
      (tester) async {
    phone(tester);
    final city = testCity({
      'gold': 28368,
      'emir': _emir(
        setCounts: {'zahra_builders': 6},
        items: [
          for (final slot in ['head', 'chest', 'weapon', 'gloves', 'boots', 'accessory_1'])
            _gear(slot.hashCode.abs() % 900, slot),
        ],
      ),
      'forge': _forge,
    });
    await tester.pumpWidget(arabicApp(const EmirForgeScreen(), cubit: mockCity(city)));
    await tester.pump();

    // 4% at two pieces plus 8% at six: twelve, not eight.
    expect(find.textContaining('+12%', skipOffstage: false), findsWidgets);
    expect(find.textContaining('+8%', skipOffstage: false), findsNothing);
  });

  testWidgets('all four stones of a piece show, each in its grade colour',
      (tester) async {
    phone(tester);
    final city = testCity({
      'gold': 28368,
      'emir': _emir(
        setCounts: {'zahra_builders': 1},
        items: [
          _gear(1, 'head', gems: [
            _gem(0, 1),
            _gem(1, 2),
            _gem(2, 3),
            _gem(3, 4),
          ]),
        ],
      ),
      'forge': _forge,
    });
    await tester.pumpWidget(arabicApp(const EmirForgeScreen(), cubit: mockCity(city)));
    await tester.pump();

    for (final grade in [1, 2, 3, 4]) {
      expect(
        find.byWidgetPredicate((w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle &&
            (w.decoration as BoxDecoration).color == gradeColor(grade)),
        findsOneWidget,
        reason: 'the stone of grade $grade is missing its colour',
      );
    }
  });

  testWidgets('the first skill sits on the right in Arabic and the left in English',
      (tester) async {
    final nodes = [
      _skillNode('emir_construction', 1, 4),
      _skillNode('emir_research', 1, 3),
      _skillNode('emir_infantry', 1, 2),
    ];
    final city = testCity({
      'gold': 28368,
      'emir': _emir(nodes: nodes),
      'forge': _forge,
    });

    for (final (locale, firstIsRight) in [
      (const Locale('ar'), true),
      (const Locale('en'), false),
    ]) {
      phone(tester);
      await tester.pumpWidget(arabicApp(
        const EmirForgeScreen(initialTab: EmirForgeTab.skills),
        cubit: mockCity(city),
        locale: locale,
      ));
      await tester.pump();

      final strings = AppStrings(locale);
      final first = tester
          .getCenter(find.text(strings.emirSkillName('emir_construction')))
          .dx;
      final last =
          tester.getCenter(find.text(strings.emirSkillName('emir_infantry'))).dx;
      expect(first > last, firstIsRight,
          reason: 'skill order is mirrored the wrong way for $locale');
    }
  });

  testWidgets('the roster sorts by level, stars or rarity from the real chips',
      (tester) async {
    phone(tester, const Size(420, 900));
    final city = testCity({
      'gold': 28368,
      'heroes': {
        'hall_level': 10,
        'level_cap': 60,
        'recruit': {
          'advanced_pity': 22,
          'pity_threshold': 40,
          'summon_seals': 8,
          'universal_shards': 5,
          'legendary_universal_weekly_cap': 10,
          'legendary_universal_weekly_used': 2,
          'hero_of_the_month': 'tariq_ibn_ziyad',
          'banners': [],
        },
        'roster': [
          // Three different orders, so a screen that ignores the chip cannot pass:
          // rarity gives B, A, C — level gives A, C, B — stars give B, C, A.
          _hero('tariq_ibn_ziyad', 'rare', 30, 2),
          _hero('al_mansur', 'legendary', 12, 5),
          _hero('yusuf_ibn_tashfin', 'common', 20, 3),
        ],
      },
    });

    await tester.pumpWidget(arabicApp(const HeroesScreen(), cubit: mockCity(city)));
    await tester.pump();

    List<String> order() {
      final names = [
        ar.hero('tariq_ibn_ziyad'),
        ar.hero('al_mansur'),
        ar.hero('yusuf_ibn_tashfin'),
      ];
      // A four-column grid: same row shares a dy, so read the row first and then the
      // column, and in Arabic the first column is the rightmost one.
      int compare(String a, String b) {
        final pa = tester.getTopLeft(find.text(a));
        final pb = tester.getTopLeft(find.text(b));
        final row = pa.dy.compareTo(pb.dy);
        if (row.abs() > 8) return row;
        return pb.dx.compareTo(pa.dx);
      }

      names.sort(compare);
      return names;
    }

    expect(order(), [ar.hero('al_mansur'), ar.hero('tariq_ibn_ziyad'), ar.hero('yusuf_ibn_tashfin')],
        reason: 'the default order is rarity');

    await tester.tap(find.text(ar.sortByLevel));
    await tester.pump();
    expect(order(), [ar.hero('tariq_ibn_ziyad'), ar.hero('yusuf_ibn_tashfin'), ar.hero('al_mansur')]);

    await tester.tap(find.text(ar.sortByStars));
    await tester.pump();
    expect(order(), [ar.hero('al_mansur'), ar.hero('yusuf_ibn_tashfin'), ar.hero('tariq_ibn_ziyad')]);
  });

  group('titles', () {
    final titlesData = {
      'titles': [
        {'key': 'sword_of_andalus', 'unlocked': true, 'equipped': false},
        {'key': 'banner_bearer', 'unlocked': true, 'equipped': true},
        {'key': 'architect_of_zahra', 'unlocked': true, 'equipped': false},
        {'key': 'master_smith', 'unlocked': false, 'equipped': false},
      ],
      'achievements': [
        {
          'key': 'forge_master',
          'title': 'master_smith',
          'current': 0,
          'target': 1,
          'claimed': false,
          'ready': false,
          'reward': {'resources': {'dinar': 1500}},
        },
      ],
    };

    MockCityCubit titlesCubit() {
      final cubit = mockCity(testCity({'gold': 28368}));
      when(() => cubit.fetchEvents()).thenAnswer((_) async => titlesData);
      when(() => cubit.equipTitle(any())).thenAnswer((_) async => titlesData);
      when(() => cubit.claimAchievement(any()))
          .thenAnswer((_) async => titlesData);
      return cubit;
    }

    for (final locale in [const Locale('ar'), const Locale('en')]) {
      final strings = AppStrings(locale);

      testWidgets('a medal tap asks, it does not wear anything ($locale)',
          (tester) async {
        phone(tester);
        final cubit = titlesCubit();
        await tester.pumpWidget(arabicApp(
          const TasksScreen(initialTab: EventsTab.titles),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.text(strings.titleName('sword_of_andalus')));
        await tester.pumpAndSettle();

        verifyNever(() => cubit.equipTitle(any()));
        expect(find.text(strings.equip), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text(strings.equip));
        await tester.pumpAndSettle();
        verify(() => cubit.equipTitle('sword_of_andalus')).called(1);
      });

      testWidgets('taking a title off asks the server for none ($locale)',
          (tester) async {
        phone(tester);
        final cubit = titlesCubit();
        await tester.pumpWidget(arabicApp(
          const TasksScreen(initialTab: EventsTab.titles),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.text(strings.titleName('banner_bearer')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.unequip));
        await tester.pumpAndSettle();

        verify(() => cubit.equipTitle(null)).called(1);
      });

      testWidgets('a ready locked medal claims exactly once ($locale)',
          (tester) async {
        phone(tester);
        final ready = {
          'titles': [
            {'key': 'master_smith', 'unlocked': false, 'equipped': false},
          ],
          'achievements': [
            {
              'key': 'forge_master',
              'title': 'master_smith',
              'current': 1,
              'target': 1,
              'claimed': false,
              'ready': true,
              'reward': {'resources': {'dinar': 1500}},
            },
          ],
        };
        final cubit = mockCity(testCity({'gold': 100}));
        when(() => cubit.fetchEvents()).thenAnswer((_) async => ready);
        when(() => cubit.claimAchievement(any())).thenAnswer((_) async => ready);

        await tester.pumpWidget(arabicApp(
          const TasksScreen(initialTab: EventsTab.titles),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.text(strings.titleName('master_smith')));
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(
          of: find.byType(TitleSheetBody),
          matching: find.text(strings.claim),
        ));
        await tester.pumpAndSettle();

        verify(() => cubit.claimAchievement('forge_master')).called(1);
      });

      testWidgets('a second title asked for while the server answers sends nothing ($locale)',
          (tester) async {
        phone(tester);
        final cubit = titlesCubit();
        final answer = Completer<Map<String, dynamic>?>();
        when(() => cubit.equipTitle(any())).thenAnswer((_) => answer.future);

        await tester.pumpWidget(arabicApp(
          const TasksScreen(initialTab: EventsTab.titles),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pump();
        await tester.pump();

        Finder inPanel(Finder f) =>
            find.descendant(of: find.byType(TitleSheetBody), matching: f);

        // First title: the request is in flight, the panel is gone.
        await tester.tap(find.text(strings.titleName('sword_of_andalus')));
        await tester.pumpAndSettle();
        await tester.tap(inPanel(find.text(strings.equip)));
        await tester.pump();

        // Second title, while the first answer has not arrived yet.
        await tester.tap(find.text(strings.titleName('architect_of_zahra')));
        await tester.pumpAndSettle();
        await tester.tap(inPanel(find.text(strings.equip)));
        await tester.pump();

        verify(() => cubit.equipTitle('sword_of_andalus')).called(1);
        verifyNever(() => cubit.equipTitle('architect_of_zahra'));

        answer.complete(titlesData);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('the panel is as wide as the screen ($locale)', (tester) async {
        phone(tester, const Size(360, 640));
        final cubit = titlesCubit();
        await tester.pumpWidget(arabicApp(
          const TasksScreen(initialTab: EventsTab.titles),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pump();
        await tester.pump();

        for (final key in ['sword_of_andalus', 'master_smith']) {
          await tester.tap(find.text(strings.titleName(key)));
          await tester.pumpAndSettle();
          final sheet = tester.getRect(find.byType(BottomSheet));
          expect(sheet.width, 360,
              reason: 'the panel for $key is not the full screen width');
          expect(sheet.left, 0);
          await tester.tapAt(const Offset(180, 12));
          await tester.pumpAndSettle();
        }
      });

      testWidgets('closing the panel before the server answers stays safe ($locale)',
          (tester) async {
        phone(tester);
        final cubit = titlesCubit();
        final answer = Completer<Map<String, dynamic>?>();
        when(() => cubit.equipTitle(any())).thenAnswer((_) => answer.future);

        await tester.pumpWidget(arabicApp(
          const TasksScreen(initialTab: EventsTab.titles),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.text(strings.titleName('sword_of_andalus')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.equip));
        await tester.pump();

        // The panel is gone and the answer arrives afterwards.
        answer.complete(titlesData);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        verify(() => cubit.equipTitle('sword_of_andalus')).called(1);
      });

      testWidgets('a locked medal shows its lock and its progress ($locale)',
          (tester) async {
        phone(tester);
        final cubit = titlesCubit();
        await tester.pumpWidget(arabicApp(
          const TasksScreen(initialTab: EventsTab.titles),
          cubit: cubit,
          locale: locale,
        ));
        await tester.pump();
        await tester.pump();

        // The lock sits on the medal itself, not only inside a fallback picture.
        expect(
          find.byWidgetPredicate((w) =>
              w is Icon && w.icon == Icons.lock && w.size == 13),
          findsWidgets,
        );

        await tester.tap(find.text(strings.titleName('master_smith')));
        await tester.pumpAndSettle();

        // Twice: once in the panel that just opened, once in the achievements list
        // below it, which is where the same name already lived.
        expect(find.text(strings.achievementName('forge_master')),
            findsNWidgets(2));
        expect(
          find.text(AppStrings.ltr(
              '${strings.exactAmount(0)} / ${strings.exactAmount(1)}')),
          findsOneWidget,
        );
        expect(find.text(strings.equip), findsNothing);
        expect(find.text(strings.unequip), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}