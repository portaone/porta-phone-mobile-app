import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:api/api.dart' hide Balance, Numbers, UserInfo;

import 'package:webtrit_phone/app/session/session.dart';
import 'package:webtrit_phone/repositories/repositories.dart';

class MockUserRepository extends Mock implements UserRepository {}

final _url = Uri.parse('https://core.example.com/api/v1/user');

final _testUser = UserInfo(
  numbers: Numbers(main: '1000', additional: []),
  balance: Balance(amount: 0, currency: 'USD'),
);

void main() {
  late MockUserRepository userRepository;
  late SessionVerifier verifier;

  setUp(() {
    userRepository = MockUserRepository();
    verifier = SessionVerifier(userRepository);
  });

  void stubVerifyError(Object error) {
    when(() => userRepository.getRemoteInfo()).thenAnswer((_) async => throw error);
  }

  group('SessionVerifier', () {
    test('maps what the user request ends with to a resolution', () async {
      for (final (error, matcher, why) in [
        (null, isA<SessionMissed>(), 'the request succeeds'),
        (
          PasswordChangeRequiredException(url: _url, requestId: 'r1', statusCode: 403),
          isA<SessionPasswordChangeRequired>(),
          'password change required',
        ),
        (UnauthorizedException(url: _url, requestId: 'r1', statusCode: 401), isA<SessionLogoutDelegated>(), '401'),
        (UserNotFoundException(url: _url, requestId: 'r1', statusCode: 404), isA<SessionLogoutDelegated>(), 'no user'),
        (
          SessionMissingException(url: _url, requestId: 'r1', statusCode: 404),
          isA<SessionLogoutDelegated>(),
          'no session',
        ),
        (
          RequestFailure(
            url: _url,
            requestId: 'r1',
            statusCode: 422,
            error: const ErrorResponse(code: 'some_code'),
          ),
          isA<SessionMissed>(),
          'unmapped 4xx',
        ),
        (
          RequestFailure(
            url: _url,
            requestId: 'r1',
            statusCode: 500,
            error: const ErrorResponse(code: 'external_api_issue'),
          ),
          isA<SessionMissed>(),
          '5xx',
        ),
        (RequestFailure(url: _url, requestId: 'r1', statusCode: null), isA<SessionMissed>(), 'no status code'),
        (const SocketException('connection refused'), isA<SessionMissed>(), 'socket failure'),
        (TimeoutException('request timed out'), isA<SessionMissed>(), 'timeout'),
      ]) {
        if (error == null) {
          when(() => userRepository.getRemoteInfo()).thenAnswer((_) async => _testUser);
        } else {
          stubVerifyError(error);
        }

        expect(await verifier.verify(), matcher, reason: why);
      }
    });

    test('propagates a programming error instead of resolving it', () async {
      stubVerifyError(StateError('bug'));

      expect(verifier.verify(), throwsStateError);
    });
  });
}
