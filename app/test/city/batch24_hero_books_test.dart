import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/hero_books_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  const heroKey = 'tariq_ibn_ziyad';

  BagItem book(String key, int quantity) => BagItem(
        itemKey: key,
        category: 'hero_book',
        nameAr: 'كتاب $key',
        nameEn: 'Book $key',
        quantity: quantity,
      );

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets(
        'training books: preview first, then spend (${locale.languageCode})',
        (tester) async {
      phone(tester, const Size(360, 640));
      final s = AppStrings(locale);
      final cubit = mockCity(testCity());
      when(() => cubit.fetchInventory()).thenAnswer(
        (_) async => [book('hero_book_small', 3), book('hero_book_medium', 1)],
      );
      when(() => cubit.previewHeroBooks(heroKey, {'hero_book_small': 2}))
          .thenAnswer((_) async => {
                'level_before': 12,
                'level_after': 15,
                'xp': 4000,
                'xp_needed': 9000,
                'power_before': 1000,
                'power_after': 1600,
                'books_used': {'hero_book_small': 2},
              });
      when(() => cubit.useHeroBooks(heroKey, {'hero_book_small': 2}))
          .thenAnswer((_) async {});

      await tester.pumpWidget(arabicApp(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(0.65),
          ),
          child: Scaffold(body: HeroBooksSheet(heroKey: heroKey)),
        ),
        cubit: cubit,
        locale: locale,
      ));
      await tester.pumpAndSettle();

      expect(find.text(s.heroBooks), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('hero_book_plus_hero_book_small')));
      await tester.tap(find.byKey(const ValueKey('hero_book_plus_hero_book_small')));
      await tester.pump();

      // No preview yet: the confirm button must be disabled.
      final confirm = tester.widget<FilledButton>(
        find.byKey(const ValueKey('hero_books_confirm')),
      );
      expect(confirm.onPressed, isNull);

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('hero_books_preview')), findsOneWidget);
      expect(find.textContaining(s.heroBooksResult(12, 15)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('hero_books_confirm')));
      await tester.pumpAndSettle();

      verify(() => cubit.useHeroBooks(heroKey, {'hero_book_small': 2})).called(1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('no books in the bag: says where they come from', (tester) async {
    phone(tester, const Size(360, 640));
    const s = AppStrings(Locale('ar'));
    final cubit = mockCity(testCity());
    when(() => cubit.fetchInventory()).thenAnswer((_) async => []);

    await tester.pumpWidget(arabicApp(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(0.65),
        ),
        child: Scaffold(body: HeroBooksSheet(heroKey: heroKey)),
      ),
      cubit: cubit,
      locale: const Locale('ar'),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('hero_books_empty')), findsOneWidget);
    expect(find.text(s.heroBooksHint), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('hero json carries xp and xp_needed', () {
    final hero = HeroInfo.fromJson({
      'key': heroKey,
      'rarity': 'epic',
      'troop_type': 'cavalry',
      'specialty': 'charge',
      'scope': 'march',
      'recruited': true,
      'level': 12,
      'stars': 3,
      'shards': 0,
      'recruit_shards': 10,
      'xp': 4000,
      'xp_needed': 9000,
      'stats': {
        'attack': 250,
        'defense': 200,
        'leadership': 230,
        'power': 340,
      },
      'skills': <dynamic>[],
    });
    expect(hero.xp, 4000);
    expect(hero.xpNeeded, 9000);
  });
}
