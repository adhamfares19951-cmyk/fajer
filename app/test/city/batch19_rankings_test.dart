import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:fajr_andalus/features/city/view/rankings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

void main() {
  const ar = AppStrings(Locale('ar'));

  testWidgets('RankingsScreen displays cities and alliances tabs and pins out-of-list player rank', (tester) async {
    phone(tester);
    final cubit = mockCity(testCity());

    when(() => cubit.fetchRankings(type: 'cities')).thenAnswer(
      (_) async => const RankingBoard(
        type: 'cities',
        limit: 2,
        entries: [
          RankingEntry(rank: 1, id: 10, name: 'قرطبة الكبرى', power: 15000),
          RankingEntry(rank: 2, id: 11, name: 'إشبيلية', power: 12000),
        ],
        myEntry: RankingEntry(
          rank: 42,
          id: 99,
          name: 'مدينتي',
          power: 1800,
          isMine: true,
        ),
      ),
    );

    when(() => cubit.fetchRankings(type: 'alliances')).thenAnswer(
      (_) async => const RankingBoard(
        type: 'alliances',
        limit: 100,
        entries: [
          RankingEntry(
            rank: 1,
            id: 5,
            name: 'صقور الأندلس',
            tag: 'FAL',
            power: 45000,
            membersCount: 12,
            isMine: true,
          ),
        ],
        myEntry: RankingEntry(
          rank: 1,
          id: 5,
          name: 'صقور الأندلس',
          tag: 'FAL',
          power: 45000,
          membersCount: 12,
          isMine: true,
        ),
      ),
    );

    await tester.pumpWidget(arabicApp(const RankingsScreen(), cubit: cubit));
    await tester.pumpAndSettle();

    // Cities tab shows top entries + sticky bottom row for out-of-list player city.
    expect(find.text('قرطبة الكبرى'), findsOneWidget);
    expect(find.text('إشبيلية'), findsOneWidget);
    expect(find.text(ar.rankingsYourRank), findsOneWidget);
    expect(find.text('مدينتي'), findsOneWidget);
    expect(find.text(AppStrings.ltr('#42')), findsOneWidget);

    // Switch to Alliances tab.
    await tester.tap(find.text(ar.rankingsAlliances));
    await tester.pumpAndSettle();

    expect(find.text('[FAL] صقور الأندلس'), findsOneWidget);
    expect(find.text('45,000'), findsOneWidget);
  });
}
