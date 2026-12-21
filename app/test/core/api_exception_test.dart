import 'package:dio/dio.dart';
import 'package:fajr_andalus/core/api/api_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final request = RequestOptions(path: '/auth/register');

  test('no response means a network error', () {
    final e = ApiException.fromDio(DioException(requestOptions: request));
    expect(e.isNetwork, isTrue);
  });

  test('reads Laravel validation errors', () {
    final e = ApiException.fromDio(
      DioException(
        requestOptions: request,
        response: Response(
          requestOptions: request,
          statusCode: 422,
          data: {
            'message': 'The email has already been taken.',
            'errors': {
              'email': ['The email has already been taken.'],
            },
          },
        ),
      ),
    );

    expect(e.statusCode, 422);
    expect(e.fieldErrors['email'], 'The email has already been taken.');
  });

  test('reads the game error code', () {
    final e = ApiException.fromDio(
      DioException(
        requestOptions: request,
        response: Response(
          requestOptions: request,
          statusCode: 503,
          data: {'message': 'No kingdom is open for new players.', 'code': 'no_kingdom'},
        ),
      ),
    );

    expect(e.code, 'no_kingdom');
  });
}
