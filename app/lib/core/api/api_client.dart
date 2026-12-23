import 'package:dio/dio.dart';

import '../auth/token_storage.dart';
import '../config.dart';
import 'api_exception.dart';

/// Thin wrapper around Dio: base URL, JSON headers, bearer token, and one error type.
class ApiClient {
  ApiClient({required TokenStorage tokenStorage, Dio? dio})
      : _tokenStorage = tokenStorage,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.apiBaseUrl,
                connectTimeout: AppConfig.requestTimeout,
                receiveTimeout: AppConfig.requestTimeout,
                headers: {'Accept': 'application/json'},
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _tokenStorage.read();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          options.headers['Accept-Language'] = language;
          handler.next(options);
        },
      ),
    );
  }

  final TokenStorage _tokenStorage;
  final Dio _dio;

  /// Language of the player's screens, sent with every request.
  String language = 'ar';

  Future<Map<String, dynamic>> get(String path) => _send(() => _dio.get(path));

  Future<Map<String, dynamic>> post(String path,
          [Map<String, dynamic>? body]) =>
      _send(() => _dio.post(path, data: body));

  Future<Map<String, dynamic>> put(String path,
          [Map<String, dynamic>? body]) =>
      _send(() => _dio.put(path, data: body));

  Future<Map<String, dynamic>> delete(String path,
          [Map<String, dynamic>? body]) =>
      _send(() => _dio.delete(path, data: body));

  Future<Map<String, dynamic>> _send(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      final response = await request();
      final data = response.data;
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}
