import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:api/api.dart';

import 'package:webtrit_phone/repositories/repositories.dart';

class _MockWebtritApiClient extends Mock implements WebtritApiClient {}

void main() {
  const token = 'token_1';
  final url = Uri.parse('https://core/api/v1/app/push-tokens/test');

  late _MockWebtritApiClient apiClient;
  late PushTokensRepository repository;

  setUp(() {
    apiClient = _MockWebtritApiClient();
    repository = PushTokensRepository(webtritApiClient: apiClient, token: token);
  });

  group('requestTestPush', () {
    test('asks Core with the session token and the nonce', () async {
      when(() => apiClient.createAppPushTest(any(), any())).thenAnswer((_) async {});

      await repository.requestTestPush('nonce-1');

      verify(() => apiClient.createAppPushTest(token, 'nonce-1')).called(1);
    });

    test('a Core without the endpoint is told apart as not supported', () async {
      when(() => apiClient.createAppPushTest(any(), any())).thenThrow(
        EndpointNotSupportedException(
          url: url,
          requestId: 'r1',
          statusCode: 404,
          recognizedNotSupportedCodes: const [],
        ),
      );

      expect(() => repository.requestTestPush('nonce-1'), throwsA(isA<PushTestUnsupported>()));
    });

    test('a Core that holds no push token of the app is told apart', () async {
      when(() => apiClient.createAppPushTest(any(), any())).thenThrow(
        RequestFailure(
          url: url,
          statusCode: 422,
          requestId: 'r1',
          error: ErrorResponse(code: 'push_token_not_found'),
        ),
      );

      expect(() => repository.requestTestPush('nonce-1'), throwsA(isA<PushTestTokenMissing>()));
    });

    test('a refusal of the live endpoint stays the failure Core gave', () async {
      final refusal = RequestFailure(
        url: url,
        statusCode: 502,
        requestId: 'r1',
        error: ErrorResponse(code: 'push_send_issue'),
      );
      when(() => apiClient.createAppPushTest(any(), any())).thenThrow(refusal);

      expect(() => repository.requestTestPush('nonce-1'), throwsA(same(refusal)));
    });
  });
}
