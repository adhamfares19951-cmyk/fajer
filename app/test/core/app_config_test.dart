import 'package:fajr_andalus/core/config.dart';
import 'package:fajr_andalus/core/insecure_config_app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig.isApiBaseUrlAllowed', () {
    test('release mode strictly requires https://', () {
      expect(
        AppConfig.isApiBaseUrlAllowed(
          url: 'https://api.fajr-andalus.com/api/v1',
          releaseMode: true,
        ),
        isTrue,
      );
      expect(
        AppConfig.isApiBaseUrlAllowed(
          url: 'http://10.0.2.2:8000/api/v1',
          releaseMode: true,
        ),
        isFalse,
      );
      expect(
        AppConfig.isApiBaseUrlAllowed(
          url: 'http://api.fajr-andalus.com/api/v1',
          releaseMode: true,
        ),
        isFalse,
      );
      expect(
        AppConfig.isApiBaseUrlAllowed(url: '', releaseMode: true),
        isFalse,
      );
      expect(
        AppConfig.isApiBaseUrlAllowed(url: 'not-a-url', releaseMode: true),
        isFalse,
      );
    });

    test('debug mode allows both http:// and https://', () {
      expect(
        AppConfig.isApiBaseUrlAllowed(
          url: 'http://10.0.2.2:8000/api/v1',
          releaseMode: false,
        ),
        isTrue,
      );
      expect(
        AppConfig.isApiBaseUrlAllowed(
          url: 'https://api.fajr-andalus.com/api/v1',
          releaseMode: false,
        ),
        isTrue,
      );
      expect(
        AppConfig.isApiBaseUrlAllowed(
          url: 'ftp://example.com/api',
          releaseMode: false,
        ),
        isFalse,
      );
    });
  });

  group('AppConfig.privacyPolicyUrl', () {
    String link(String fromServer, {bool release = true, String? base}) =>
        AppConfig.privacyPolicyUrl(
          fromServer,
          baseUrl: base ?? 'https://api.fajr-andalus.com/api/v1',
          releaseMode: release,
        );

    test('uses the link the server sends when it is public https', () {
      expect(link('https://fajr-andalus.com/privacy'),
          'https://fajr-andalus.com/privacy');
    });

    test('release never shows a local, http or sample link', () {
      for (final bad in [
        '',
        'http://localhost:8000/privacy',
        'https://localhost/privacy',
        'https://127.0.0.1/privacy',
        'https://192.168.1.10/privacy',
        'https://[::1]/privacy',
        'http://fajr-andalus.com/privacy',
        'https://api.example.com/privacy',
        'https://fajr-andalus.example/privacy',
      ]) {
        expect(link(bad), 'https://api.fajr-andalus.com/privacy', reason: bad);
      }
    });

    test('release shows nothing when the app itself points at a local server',
        () {
      expect(
          link('http://localhost:8000/privacy',
              base: 'https://localhost/api/v1'),
          '');
    });

    test('debug keeps the local link', () {
      expect(link('http://localhost:8000/privacy', release: false),
          'http://localhost:8000/privacy');
    });
  });

  testWidgets('InsecureApiConfigApp renders a clear HTTPS refusal message',
      (tester) async {
    await tester.pumpWidget(
      const InsecureApiConfigApp(
        configuredUrl: 'http://10.0.2.2:8000/api/v1',
      ),
    );

    expect(find.textContaining('https://'), findsWidgets);
    expect(
      find.text('Release builds require an HTTPS API_BASE_URL.'),
      findsOneWidget,
    );
    expect(find.text('http://10.0.2.2:8000/api/v1'), findsOneWidget);
  });
}
