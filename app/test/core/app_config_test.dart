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
