import 'package:test/test.dart';

import 'package:api/api.dart';

void main() {
  const authority = 'core.webtrit.com';
  const token = 'qwerty';
  const baseUri = 'https://$authority';

  group('RequestFailure', () {
    test('toString names what is known of the failure, and leaves out what is not', () {
      final cases = {
        'null statusCode with error': (
          RequestFailure(
            url: Uri.parse('$baseUri/login'),
            statusCode: null,
            requestId: 'req-null-status',
            token: token,
            error: ErrorResponse(
              code: 'network_error',
              details: ErrorDetail(path: 'connection', reason: 'timeout reached'),
            ),
          ),
          ['statusCode: null', 'req-null-status', 'network_error', 'connection', 'timeout reached'],
          <String>[],
        ),
        'error is null': (
          RequestFailure(
            url: Uri.parse('$baseUri/noerror'),
            statusCode: 400,
            requestId: 'req-no-error',
            token: null,
            error: null,
          ),
          ['statusCode: 400', 'req-no-error'],
          ['code'],
        ),
        '404 without error.details': (
          RequestFailure(
            url: Uri.parse('$baseUri/user'),
            statusCode: 404,
            requestId: 'req-404-user',
            token: null,
            error: ErrorResponse(code: 'not_found', details: null),
          ),
          ['404', 'not_found', 'req-404-user'],
          ['path', 'reason'],
        ),
      };

      for (final MapEntry(key: description, value: (failure, present, absent)) in cases.entries) {
        final logString = failure.toString();

        expect(logString, contains('RequestFailure'), reason: description);
        for (final part in present) {
          expect(logString, contains(part), reason: description);
        }
        for (final part in absent) {
          expect(logString, isNot(contains(part)), reason: description);
        }
      }
    });

    group('classification getters', () {
      RequestFailure failure({int? statusCode, String? code}) => RequestFailure(
        url: Uri.parse('$baseUri/user'),
        statusCode: statusCode,
        requestId: 'req-classification',
        error: code != null ? ErrorResponse(code: code) : null,
      );

      test('isClientError is true only for 4xx', () {
        expect(failure(statusCode: 400).isClientError, isTrue);
        expect(failure(statusCode: 499).isClientError, isTrue);
        expect(failure(statusCode: 399).isClientError, isFalse);
        expect(failure(statusCode: 500).isClientError, isFalse);
        expect(failure(statusCode: null).isClientError, isFalse);
      });

      test('isServerError is true only for 5xx', () {
        expect(failure(statusCode: 500).isServerError, isTrue);
        expect(failure(statusCode: 599).isServerError, isTrue);
        expect(failure(statusCode: 499).isServerError, isFalse);
        expect(failure(statusCode: null).isServerError, isFalse);
      });

      test('isTransient is true only for 408, 425 and 429', () {
        expect(failure(statusCode: 408).isTransient, isTrue);
        expect(failure(statusCode: 425).isTransient, isTrue);
        expect(failure(statusCode: 429).isTransient, isTrue);
        expect(failure(statusCode: 422).isTransient, isFalse);
        expect(failure(statusCode: 503).isTransient, isFalse);
        expect(failure(statusCode: null).isTransient, isFalse);
      });
    });
  });
}
