import 'package:bloc_test/bloc_test.dart';
import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/features/city/bloc/city_cubit.dart';
import 'package:fajr_andalus/features/city/data/social.dart';
import 'package:fajr_andalus/features/city/view/social_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../support/city_harness.dart';

class _MockCityCubit extends MockCubit<CityState> implements CityCubit {}

SocialPlayer player(int id, String name, {bool friend = false}) => SocialPlayer(
      id: id,
      name: name,
      power: 12000,
      palaceLevel: 10,
      lastSeen: 'today',
      isFriend: friend,
    );

void main() {
  for (final locale in const [Locale('ar'), Locale('en')]) {
    for (final size in const [Size(320, 568), Size(360, 640)]) {
      testWidgets(
          'friends screen shows requests and friends (${locale.languageCode} ${size.width.toInt()})',
          (tester) async {
        phone(tester, size);
        final s = AppStrings(locale);
        final cubit = _MockCityCubit();
        whenListen(cubit, const Stream<CityState>.empty(),
            initialState: CityState(city: testCity(), now: testNow));
        when(() => cubit.fetchFriends()).thenAnswer((_) async => FriendsData(
              accepted: [player(2, 'قلعة الشمال', friend: true)],
              incoming: [player(3, 'برج الجنوب')],
            ));
        when(() => cubit.fetchConversations())
            .thenAnswer((_) async => const []);

        await tester.pumpWidget(arabicApp(
          BlocProvider<CityCubit>.value(
            value: cubit,
            child: const SocialScreen(),
          ),
          locale: locale,
        ));
        await tester.pumpAndSettle();

        expect(find.text(s.socialTitle), findsOneWidget);
        expect(find.byKey(const ValueKey('social_player_3')), findsOneWidget);
        expect(find.byKey(const ValueKey('social_accept_3')), findsOneWidget);
        expect(find.byKey(const ValueKey('social_decline_3')), findsOneWidget);
        expect(find.byKey(const ValueKey('social_player_2')), findsOneWidget);
        expect(find.byKey(const ValueKey('social_message_2')), findsOneWidget);

        // The messages tab is empty on a fresh account.
        await tester.tap(find.text(s.socialMessages));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('social_no_messages')), findsOneWidget);

        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a player with no friends sees the empty line', (tester) async {
    phone(tester, const Size(360, 640));
    final s = const AppStrings(Locale('ar'));
    final cubit = _MockCityCubit();
    whenListen(cubit, const Stream<CityState>.empty(),
        initialState: CityState(city: testCity(), now: testNow));
    when(() => cubit.fetchFriends())
        .thenAnswer((_) async => const FriendsData());
    when(() => cubit.fetchConversations()).thenAnswer((_) async => const []);

    await tester.pumpWidget(arabicApp(
      BlocProvider<CityCubit>.value(
        value: cubit,
        child: const SocialScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('social_no_friends')), findsOneWidget);
    expect(find.text(s.socialNoFriends), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
