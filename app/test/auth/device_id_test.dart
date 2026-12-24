import 'package:fajr_andalus/core/api/api_client.dart';
import 'package:fajr_andalus/core/auth/device_id.dart';
import 'package:fajr_andalus/core/auth/token_storage.dart';
import 'package:fajr_andalus/features/auth/data/auth_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApi extends Mock implements ApiClient {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('one random UUID is made, saved and used again after a restart',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    final first = await DeviceId().read();
    expect(
      first,
      matches(RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
    );
    expect(await DeviceId().read(), first);
    expect(DeviceId.uuidV4(), isNot(DeviceId.uuidV4()));
  });

  test('sign-up and login both send the device id', () async {
    FlutterSecureStorage.setMockInitialValues({'device_id': 'phone-1'});
    final api = _MockApi();
    when(() => api.post(any(), any())).thenAnswer((_) async => {
          'token': 't',
          'user': {
            'id': 1,
            'name': 'ثائر',
            'email': 'a@b.c',
            'gold': 0,
            'vip_level': 0,
          },
        });
    final auth = AuthRepository(api: api, tokenStorage: MemoryTokenStorage());

    await auth.register(name: 'ثائر', email: 'a@b.c', password: 'password1');
    await auth.login(email: 'a@b.c', password: 'password1');

    for (final path in ['/auth/register', '/auth/login']) {
      final body = verify(() => api.post(path, captureAny())).captured.single;
      expect((body as Map)['device_id'], 'phone-1');
    }
  });
}
