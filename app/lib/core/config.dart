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

  /// The privacy policy link to show.
  ///
  /// The server sends it (`APP_URL`, or `GAME_PRIVACY_POLICY_URL`). A release build only
  /// accepts an `https://` link on a real domain. Anything else (localhost, a private
  /// address, a sample domain) is replaced by `/privacy` on the `API_BASE_URL` host.
  static String privacyPolicyUrl(
    String fromServer, {
    String baseUrl = apiBaseUrl,
    bool releaseMode = kReleaseMode,
  }) {
    final own = Uri.tryParse(baseUrl.trim());
    final fallback = own == null || !own.hasAuthority || own.host.isEmpty
        ? ''
        : '${own.scheme}://${own.authority}/privacy';

    for (final url in [fromServer.trim(), fallback]) {
      if (url.isEmpty) continue;
      if (!releaseMode || _isPublicHttps(url)) return url;
    }
    return '';
  }

  static bool _isPublicHttps(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;

    final host = uri.host.toLowerCase();
    // A real domain has a dot and ends in letters: this drops localhost and IP addresses.
    if (!RegExp(r'^[a-z0-9.-]+\.[a-z][a-z0-9-]+$').hasMatch(host)) return false;

    const notReal = [
      'localhost', 'local', 'test', 'invalid', 'example', //
      'example.com', 'example.net', 'example.org',
    ];
    return !notReal.any((d) => host == d || host.endsWith('.$d'));
  }
}
