import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Night-blue and gold, the colours of the city mock-up.
class AppTheme {
  const AppTheme._();

  static const fontFamily = 'Cairo';
  static bool _licensesRegistered = false;

  /// Registers bundled font licenses (Cairo — SIL OFL 1.1) on Flutter's license page.
  static void registerFontLicenses() {
    if (_licensesRegistered) return;
    _licensesRegistered = true;
    LicenseRegistry.addLicense(() async* {
      final license = await rootBundle.loadString('assets/fonts/OFL.txt');
      yield LicenseEntryWithLineBreaks(const ['Cairo'], license);
    });
  }

  static const gold = Color(0xFFD9A441);
  static const ink = Color(0xFF14181F);
  static const panel = Color(0xFF1E2430);
  static const line = Color(0xFF2E3646);
  static const ivory = Color(0xFFF1E9D8);
  static const sand = Color(0xFFB9AE98);
  static const good = Color(0xFF8FCB92);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: gold,
      brightness: Brightness.dark,
    ).copyWith(
      primary: gold,
      onPrimary: const Color(0xFF1A1408),
      surface: panel,
      onSurface: ivory,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: ink,
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: panel,
        contentTextStyle: TextStyle(color: ivory, fontSize: 14),
        actionTextColor: gold,
      ),
    );
  }
}
