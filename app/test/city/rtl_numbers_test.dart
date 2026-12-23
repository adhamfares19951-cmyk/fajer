import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ar = AppStrings(Locale('ar'));
  const en = AppStrings(Locale('en'));

  test('signed numbers are isolated from the Arabic sentence around them', () {
    expect(AppStrings.ltr('+5%'), '\u2066+5%\u2069');
  });

  test('the arrow follows the reading direction', () {
    expect(ar.arrow, '←');
    expect(en.arrow, '→');
  });

  test('a reward line counts materials and gems without the tab names', () {
    expect(ar.materialsCount(3), 'مواد \u2066×3\u2069');
    expect(ar.gemsCount(1), 'أحجار \u2066×1\u2069');
    expect(en.materialsCount(3), 'Materials ×3');
  });
}
