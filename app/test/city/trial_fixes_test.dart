import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:fajr_andalus/core/theme/app_theme.dart';
import 'package:fajr_andalus/features/city/view/tutorial_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/city_harness.dart';

const _steps = [
  'upgrade_palace_2',
  'build_warehouse',
  'train_first_troops',
  'build_hero_hall',
  'recruit_first_hero',
  'upgrade_palace_3',
  'first_research',
  'first_bandit_battle',
  'open_mail',
  'claim_daily_quest',
];

void main() {
  test('Arabic nouns follow their number, and numbers carry commas', () {
    expect([1, 2, 3, 10, 11, 100, 103, 1200].map(ar.sealsReward), [
      'ختم استدعاء',
      'ختمين استدعاء',
      '3 أختام استدعاء',
      '10 أختام استدعاء',
      '11 ختم استدعاء',
      '100 ختم استدعاء',
      '103 أختام استدعاء',
      '1,200 ختم استدعاء',
    ]);
    expect([1, 2, 5, 20].map(ar.universalShardsReward), [
      'بطاقة شاملة',
      'بطاقتين شاملتين',
      '5 بطاقات شاملة',
      '20 بطاقة شاملة',
    ]);
    expect([1, 2, 7, 150].map(ar.pointsLabel),
        ['نقطة واحدة', 'نقطتين', '7 نقاط', '150 نقطة']);
    expect(ar.amountOf(50000, ar.resource('wheat')), '50,000 قمح');
    expect(ar.shopDays(3), '3 أيام');
    expect(ar.mailExpiresInDays(2), 'تنتهي خلال يومين');
    expect(ar.allianceHelpsWaiting(1), 'طلب واحد بيستنّى');
    const en = AppStrings(Locale('en'));
    expect([1, 5].map(en.sealsReward), ['1 summon seal', '5 summon seals']);
  });

  setUpAll(() async {
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Cairo-Black.ttf'));
    await font.load();
  });

  for (final locale in AppStrings.supportedLocales) {
    testWidgets(
        'the open guide says its step once and whole, 360 and 1.3 '
        '(${locale.languageCode})', (tester) async {
      phone(tester, const Size(360, 640));
      final s = AppStrings(locale);
      for (final step in _steps) {
        await tester.pumpWidget(arabicApp(
            locale: locale,
            MediaQuery(
              data: const MediaQueryData(
                  size: Size(360, 640), textScaler: TextScaler.linear(1.3)),
              child: Theme(
                  data: AppTheme.dark(),
                  child: Scaffold(
                    body: Align(
                      alignment: Alignment.topCenter,
                      child: TutorialBanner(
                        key: ValueKey(step),
                        tutorial: {
                          'active': true,
                          'claimed_count': 3,
                          'total_steps': 10,
                          'current_step': {
                            'key': step,
                            'ready': false,
                            'target_hint': 'palace',
                            'reward': {'wheat': 50000, 'summon_seals': 1},
                          },
                        },
                        busy: false,
                        onClaim: (_) {},
                        onSkip: () {},
                        onNavigateHint: (_) {},
                      ),
                    ),
                  )),
            )));
        await tester.pump();
        await tester.tap(find.byType(TutorialBanner));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(s.tutorialStepTitle(step)), findsOneWidget);
        final text = tester.renderObject<RenderParagraph>(
            find.byKey(const Key('tutorial_step_text')));
        expect(text.didExceedMaxLines, isFalse, reason: step);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
