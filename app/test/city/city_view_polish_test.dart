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
    await tester.pumpAndSettle();
    expect(skipped, isFalse); // asks first
    await tester.tap(find.text('تخطي').last);
    await tester.pumpAndSettle();
    expect(skipped, isTrue);

    await tester.tap(find.byIcon(Icons.expand_less));
    await tester.pumpAndSettle();
    expect(tester.getSize(banner).height, lessThanOrEqualTo(56));
  });

  test('the palace opens under the top bars, on short and tall phones', () {
    final palace =
        CityLayout.slots.firstWhere((s) => s.type == 'palace');
    for (final screen in const [Size(360, 640), Size(360, 760), Size(412, 915)]) {
      const bars = 196.0;
      final scale = CityScene.startScaleFor(screen, safeTop: bars);
      expect((palace.center.dy - palace.width * 0.75) * scale,
          greaterThan(bars), reason: '$screen');
      expect(scale, lessThan(CityScene.namesScaleFor(screen, safeTop: bars)));
    }
    // Tall phones keep the widest view.
    const tall = Size(412, 1000);
    expect(CityScene.startScaleFor(tall, safeTop: 196),
        CityScene.minScaleFor(tall));
  });

  test('City fills the whole screen with zero empty void and enlarged buildings',
      () {
    const portrait = Size(360, 760);
    final s = CityScene.minScaleFor(portrait);
    expect(CityScene.canvasPadding(portrait), Offset.zero);
    expect(CityLayout.world.height * s, greaterThanOrEqualTo(portrait.height - 0.01));
    expect(CityLayout.world.width * s, greaterThanOrEqualTo(portrait.width - 0.01));
    expect(CityScene.startScaleFor(portrait), greaterThanOrEqualTo(s));
    expect(CityScene.buildingVisualScale, greaterThan(1.0));
  });
}
