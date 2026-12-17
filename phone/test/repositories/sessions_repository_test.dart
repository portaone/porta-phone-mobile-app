import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:api/api.dart';

import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class _MockWebtritApiClient extends Mock implements WebtritApiClient {}

void main() {
  const token = 'token_1';

  late _MockWebtritApiClient apiClient;
  late SessionsRepositoryApiImpl repository;

  setUp(() {
    apiClient = _MockWebtritApiClient();
    repository = SessionsRepositoryApiImpl(apiClient, token);
  });

  RequestFailure failure(int status, String? code) => RequestFailure(
    url: Uri.parse('https://core/api/v1/user/sessions/settings'),
    statusCode: status,
    requestId: 'r1',
    error: code == null ? null : ErrorResponse(code: code),
  );

  SessionAutoTerminateLimitExceededException limitExceeded() => SessionAutoTerminateLimitExceededException(
    url: Uri.parse('https://core/api/v1/user/sessions/settings'),
    statusCode: 422,
    requestId: 'r1',
    error: const ErrorResponse(code: 'exceeds_installation_limit'),
  );

  SessionAutoTerminateNotSupportedException notSupported() => SessionAutoTerminateNotSupportedException(
    url: Uri.parse('https://core/api/v1/user/sessions/settings'),
    statusCode: 501,
    requestId: 'r1',
    error: const ErrorResponse(code: 'functionality_not_implemented'),
  );

  void answer(Object error) {
    when(() => apiClient.updateUserSessionsSettings(token, inactivityTimeoutDays: any(named: 'inactivityTimeoutDays')))
        .thenThrow(error);
  }

  group('setInactivityTimeout', () {
    for (final (error, reason) in [
      (limitExceeded(), SessionAutoTerminateRefusal.exceedsInstallationLimit),
      (notSupported(), SessionAutoTerminateRefusal.notSupported),
    ]) {
      test('${error.runtimeType} is the refusal $reason', () async {
        answer(error);

        await expectLater(
          repository.setInactivityTimeout(120),
          throwsA(isA<SessionAutoTerminateRefusedException>().having((e) => e.reason, 'reason', reason)),
        );
      });
    }

    test('a 422 with another code is no refusal of the period and comes as it was', () async {
      final error = failure(422, 'validation_error');
      answer(error);

      await expectLater(repository.setInactivityTimeout(120), throwsA(same(error)));
    });
  });
}
