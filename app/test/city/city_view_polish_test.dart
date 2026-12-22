import 'package:fajr_andalus/core/ui/game_ui_kit.dart';
import 'package:fajr_andalus/features/city/view/city_scene.dart';
import 'package:fajr_andalus/features/city/view/tutorial_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(Map<String, dynamic> tutorial, {VoidCallback? onSkip}) =>
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: TutorialBanner(
                tutorial: tutorial,
                busy: false,
                onClaim: (_) {},
                onSkip: onSkip ?? () {},
                onNavigateHint: (_) {},
              ),
            ),
          ),
        ),
      );

  final tutorial = {
    'active': true,
    'claimed_count': 1,
    'total_steps': 6,
    'skippable': true,
    'current_step': {
      'key': 'build_farm',
      'ready': false,
      'target_hint': 'heroes',
    },
  };

  testWidgets('Tutorial banner is one line (≤ 56dp) and expands on tap',
      (tester) async {
    var skipped = false;
    await tester.pumpWidget(host(tutorial, onSkip: () => skipped = true));

    final banner = find.byType(TutorialBanner);
    expect(tester.getSize(banner).height, lessThanOrEqualTo(56));
    expect(find.byType(TextButton), findsNothing); // actions hidden

    await tester.tap(banner);
    await tester.pumpAndSettle();
    expect(tester.getSize(banner).height, greaterThan(56));
    expect(find.byType(GameButton), findsOneWidget); // "اذهب"
    await tester.tap(find.byType(TextButton)); // "تخطي"
    expect(skipped, isTrue);

    await tester.tap(find.byIcon(Icons.expand_less));
    await tester.pumpAndSettle();
    expect(tester.getSize(banner).height, lessThanOrEqualTo(56));
  });

  test('City zoom-out fits the walled city width and pads the world', () {
    const portrait = Size(360, 760);
    final s = CityScene.minScaleFor(portrait);
    expect(s * 2600, closeTo(360, 0.01));

    final pad = CityScene.canvasPadding(portrait);
    expect(pad.dx, greaterThanOrEqualTo(CityLayout.world.width * 0.10));
    expect(pad.dy, greaterThanOrEqualTo(CityLayout.world.height * 0.10));
    // At the widest zoom the padded canvas still covers the whole screen.
    expect((CityLayout.world.height + pad.dy * 2) * s,
        greaterThanOrEqualTo(portrait.height - 0.01));
    expect((CityLayout.world.width + pad.dx * 2) * s,
        greaterThanOrEqualTo(portrait.width - 0.01));
  });
}
