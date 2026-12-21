// QA B-4: screens show plain words, never "DioException [bad response] 403".
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/core/auth/api_error.dart';

DioException _dio(int status, [Object? data]) {
  final req = RequestOptions(path: '/x');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: req, statusCode: status, data: data),
  );
}

void main() {
  test('403 says the user has no access, in plain words', () {
    final text = friendlyError(_dio(403, {'message': 'Forbidden resource'}));
    expect(text, contains("don't have access"));
    expect(text, isNot(contains('Dio')));
  });

  test('server faults and odd errors hide the technical detail', () {
    expect(friendlyError(_dio(500)), 'The server had a problem. Try again in a moment.');
    expect(friendlyError(StateError('Bad state: null')), 'Something went wrong. Try again.');
  });

  test('a plain server message is shown as it is', () {
    expect(friendlyError(_dio(400, {'message': 'Name is required'})), 'Name is required');
  });

  test('no connection says so', () {
    final req = RequestOptions(path: '/x');
    final e = DioException(requestOptions: req, type: DioExceptionType.connectionError);
    expect(friendlyError(e), contains("Couldn't reach the server"));
  });

  test('validation lists never reach the screen as raw text', () {
    final unknown = friendlyError(_dio(400, {
      'message': ['property isActive should not exist'],
    }));
    expect(unknown, isNot(contains('isActive')));
    expect(unknown, isNot(contains('should not exist')));
    expect(unknown, contains("couldn't be saved"));

    final fields = friendlyError(_dio(400, {
      'message': ['price must not be less than 0', 'taxPercentage must be a number'],
    }));
    expect(fields, 'Check the price and tax percentage, then try again.');
  });
}
