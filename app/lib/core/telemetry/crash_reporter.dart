import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Crashlytics-ready telemetry hook (CLAUDE.md §19c).
///
/// Captures uncaught Flutter & platform errors in one place. When `firebase_core` and
/// `firebase_crashlytics` are added for Google Play release, forward `recordError` to
/// `FirebaseCrashlytics.instance.recordError`.
class CrashReporter {
  const CrashReporter._();

  static void install() {
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      recordError(details.exception, details.stack, fatal: true);
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      recordError(error, stack, fatal: true);
      return true;
    };
  }

  static void recordError(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
  }) {
    if (kDebugMode) {
      debugPrint('[CrashReporter${fatal ? ' FATAL' : ''}] $error');
    }
  }
}
