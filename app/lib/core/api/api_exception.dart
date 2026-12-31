import 'package:dio/dio.dart';

/// One error type for the whole app, built from any Dio failure.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.fieldErrors = const {},
    this.code,
  });

  factory ApiException.fromDio(DioException error) {
    final response = error.response;

    if (response == null) {
      return const ApiException(message: 'network');
    }

    final data = response.data;
    final fieldErrors = <String, String>{};
    String message = 'unknown';
    String? code;

    if (data is Map) {
      message = (data['message'] as String?) ?? message;
      code = data['code'] as String?;
      final errors = data['errors'];
      if (errors is Map) {
        errors.forEach((key, value) {
          if (value is List && value.isNotEmpty) {
            fieldErrors[key.toString()] = value.first.toString();
          }
        });
      }
    }

    return ApiException(
      message: message,
      statusCode: response.statusCode,
      fieldErrors: fieldErrors,
      code: code,
    );
  }

  /// Any failure as an [ApiException]: an answer that can't be read is `unknown`.
  factory ApiException.of(Object error) => error is ApiException
      ? error
      : const ApiException(message: 'unknown');

  /// `network` when the server could not be reached at all.
  final String message;
  final int? statusCode;

  /// Laravel validation errors: field name → first message.
  final Map<String, String> fieldErrors;

  /// Game error code from the server, for example `no_kingdom`.
  final String? code;

  bool get isNetwork => message == 'network';
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode, $message)';
}
