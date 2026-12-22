import 'package:flutter/foundation.dart';

/// App-wide settings.
///
/// Change the server address without editing code:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000/api/v1
///
/// In release builds (`kReleaseMode`), `API_BASE_URL` MUST use `https://`;
/// otherwise the app refuses to start with a clear security error.
class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  static const Duration requestTimeout = Duration(seconds: 15);

  /// Validates that `url` uses HTTPS in release builds (HTTP or HTTPS in debug/profile).
  static bool isApiBaseUrlAllowed({
    String url = apiBaseUrl,
    bool releaseMode = kReleaseMode,
  }) {
    final parsed = Uri.tryParse(url.trim());
    if (parsed == null || !parsed.hasAuthority || parsed.host.isEmpty) {
      return false;
    }

    final scheme = parsed.scheme.toLowerCase();
    if (releaseMode) {
      return scheme == 'https';
    }

    return scheme == 'https' || scheme == 'http';
  }
}
