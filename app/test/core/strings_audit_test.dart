import 'dart:io';

import 'package:fajr_andalus/core/l10n/app_strings.dart';
import 'package:flutter_test/flutter_test.dart';

/// Night 1 / stage 4: both languages stay in step, placeholders match, and every
/// rule code the server can throw has a text the player can read.
void main() {
  final ar = AppStrings.rawValues('ar');
  final en = AppStrings.rawValues('en');

  /// Arabic-only plural forms are allowed when they have a sibling `_one`/`_many`.
  bool pluralAllowed(String key) {
    if (!key.endsWith('_two') && !key.endsWith('_few')) return false;
    final stem = key.substring(0, key.length - 4);
    return ar.containsKey('${stem}_one') ||
        ar.containsKey('${stem}_many') ||
        en.containsKey('${stem}_one') ||
        en.containsKey('${stem}_many');
  }

  test('every text exists in both languages', () {
    final arOnly = ar.keys.where((k) => !en.containsKey(k)).toList();
    final enOnly = en.keys.where((k) => !ar.containsKey(k)).toList();

    expect(arOnly.where((k) => !pluralAllowed(k)).toList(), isEmpty,
        reason: 'Arabic-only keys');
    expect(enOnly, isEmpty, reason: 'English-only keys');
  });

  test('no text is empty', () {
    for (final map in [ar, en]) {
      final empty = map.entries
          .where((e) => e.value.trim().isEmpty)
          .map((e) => e.key)
          .toList();
      expect(empty, isEmpty);
    }
  });

  test('the same placeholders appear in both languages', () {
    final placeholders = RegExp(r'\{[a-zA-Z_]+\}');
    final mismatched = <String>[];
    for (final key in ar.keys) {
      if (!en.containsKey(key)) continue;
      final a = placeholders
          .allMatches(ar[key]!)
          .map((m) => m.group(0))
          .toSet();
      final b = placeholders
          .allMatches(en[key]!)
          .map((m) => m.group(0))
          .toSet();
      if (a.length != b.length || !a.containsAll(b)) {
        mismatched.add(key);
      }
    }
    expect(mismatched, isEmpty, reason: 'placeholder mismatch');
  });

  test('every rule code the server throws has a text in both languages', () {
    final serverApp = Directory('../server/app');
    if (!serverApp.existsSync()) {
      return; // Not every checkout has the server next to the app.
    }

    final pattern = RegExp(r"GameRuleViolation\(\s*'([a-z0-9_]+)'");
    final codes = <String>{};
    for (final entity in serverApp.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.php')) continue;
      final text = entity.readAsStringSync();
      for (final match in pattern.allMatches(text)) {
        codes.add(match.group(1)!);
      }
    }

    final missing = <String>[];
    for (final code in codes) {
      final key = 'err_$code';
      if (!ar.containsKey(key) || !en.containsKey(key)) {
        missing.add(code);
      }
    }

    expect(missing..sort(), isEmpty, reason: 'rule codes with no text');
  });
}
