import '../../../core/api/api_client.dart';
import '../../../core/auth/device_id.dart';
import '../../../core/auth/token_storage.dart';
import 'user.dart';

/// Talks to /auth/* and keeps the token.
class AuthRepository {
  AuthRepository({
    required ApiClient api,
    required TokenStorage tokenStorage,
    DeviceId? deviceId,
  })  : _api = api,
        _tokenStorage = tokenStorage,
        _deviceId = deviceId ?? DeviceId();

  final ApiClient _api;
  final TokenStorage _tokenStorage;
  final DeviceId _deviceId;

  static const deviceName = 'fajr-andalus-app';

  Future<bool> hasToken() async => (await _tokenStorage.read()) != null;

  Future<User> register({
    required String name,
    required String email,
    required String password,
    String? cityName,
  }) async {
    final json = await _api.post('/auth/register', {
      'name': name,
      'email': email,
      'password': password,
      if (cityName != null && cityName.trim().isNotEmpty)
        'city_name': cityName.trim(),
      'device_name': deviceName,
      'device_id': await _deviceId.read(),
    });
    return _saveSession(json);
  }

  Future<User> login({required String email, required String password}) async {
    final json = await _api.post('/auth/login', {
      'email': email,
      'password': password,
      'device_name': deviceName,
      'device_id': await _deviceId.read(),
    });
    return _saveSession(json);
  }

  Future<User> me() async => User.fromJson(await _api.get('/me'));

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout');
    } finally {
      await _tokenStorage.clear();
    }
  }

  Future<void> forgetToken() => _tokenStorage.clear();

  Future<User> _saveSession(Map<String, dynamic> json) async {
    await _tokenStorage.write(json['token'] as String);
    return User.fromJson(json['user'] as Map<String, dynamic>);
  }
}
