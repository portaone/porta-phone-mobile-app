import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:api/api.dart';

// The device limits of an account are met by the calls that end in a session,
// and only by them. One of the two refusals can be answered: it lists the
// sessions of the account and leaves the login waiting under a token, and
// revoking one of them finishes it. These pin what each call reads out of the
// refusal.
void main() {
  const authority = 'demo.webtrit.com';
  const pendingLoginToken = 'pending-login-token';

  Map<String, dynamic> session(String id, {String userAgent = 'PortaPhone/1.17.0 (Pixel 9; Android: 17)'}) => {
    'id': id,
    'current': false,
    'status': 'active',
    'user_agent': userAgent,
    'location': 'UA',
    'app_type': 'android',
    'app_identifier': 'identifier-of-$id',
    'app_bundle_id': 'com.webtrit.phone',
    'created_at': '2026-10-01T10:00:00Z',
    'last_activity_at': '2026-10-08T18:30:00Z',
  };

  Map<String, dynamic> deviceLimitReached({List<Object?>? sessions, String? pendingLoginToken = pendingLoginToken}) => {
    'code': 'device_limit_reached',
    'sessions': sessions ?? [session('session-1'), session('session-2')],
    'pending_login_token': ?pendingLoginToken,
  };

  WebtritApiClient clientAnswering(int status, Map<String, dynamic>? body) {
    return WebtritApiClient.inner(
      Uri.https(authority),
      '',
      httpClient: MockClient((request) async {
        return Response(
          body == null ? '' : jsonEncode(body),
          status,
          request: request,
          headers: const {'content-type': 'application/json'},
        );
      }),
    );
  }

  // Every call that ends in a session, by the name a failing test should show.
  final logins = <String, Future<Object?> Function(WebtritApiClient)>{
    'createSession': (client) => client.createSession(
      const SessionLoginCredential(type: AppType.android, identifier: 'device', login: 'user', password: 'secret'),
    ),
    'verifySessionOtp': (client) => client.verifySessionOtp(const SessionOtpProvisional(otpId: 'otp-1'), '123456'),
    'createSessionAutoProvision': (client) => client.createSessionAutoProvision(
      const SessionAutoProvisionCredential(type: AppType.android, identifier: 'device', configToken: 'config-token'),
    ),
    'createUser': (client) =>
        client.createUser(const SessionUserCredential(type: AppType.android, identifier: 'device')),
    'completeSession': (client) =>
        client.completeSession(pendingLoginToken: pendingLoginToken, revokeSessionId: 'session-1'),
  };

  group('a login refused for the device limit', () {
    for (final MapEntry(key: name, value: login) in logins.entries) {
      test('$name hands back the sessions and the token of the waiting login', () async {
        final apiClient = clientAnswering(409, deviceLimitReached());

        await expectLater(
          login(apiClient),
          throwsA(
            isA<DeviceLimitReachedException>()
                .having((e) => e.statusCode, 'statusCode', 409)
                .having((e) => e.errorCode, 'errorCode', 'device_limit_reached')
                .having((e) => e.sessions.map((s) => s.id), 'sessions', ['session-1', 'session-2'])
                .having((e) => e.pendingLoginToken, 'pendingLoginToken', pendingLoginToken)
                .having((e) => e.canBeCompleted, 'canBeCompleted', isTrue),
          ),
        );
      });
    }

    test('without a token, or with an empty one, there is nothing to complete', () async {
      // The limit is taken by other accounts of the customer: no session of
      // this account to revoke, so the backend sends no token.
      await expectLater(
        logins['createSession']!(clientAnswering(409, deviceLimitReached(sessions: [], pendingLoginToken: null))),
        throwsA(
          isA<DeviceLimitReachedException>()
              .having((e) => e.sessions, 'sessions', isEmpty)
              .having((e) => e.pendingLoginToken, 'pendingLoginToken', isNull)
              .having((e) => e.canBeCompleted, 'canBeCompleted', isFalse),
        ),
      );

      await expectLater(
        logins['createSession']!(clientAnswering(409, deviceLimitReached(pendingLoginToken: ''))),
        throwsA(isA<DeviceLimitReachedException>().having((e) => e.canBeCompleted, 'canBeCompleted', isFalse)),
      );
    });

    test('a session it cannot read is left out and the rest are kept', () async {
      final apiClient = clientAnswering(
        409,
        deviceLimitReached(
          sessions: [
            session('session-1'),
            {'user_agent': 'no id, no status'},
            'not an object',
            null,
            session('session-2'),
          ],
        ),
      );

      await expectLater(
        logins['createSession']!(apiClient),
        throwsA(
          isA<DeviceLimitReachedException>()
              .having((e) => e.sessions.map((s) => s.id), 'sessions', ['session-1', 'session-2'])
              .having((e) => e.pendingLoginToken, 'pendingLoginToken', pendingLoginToken),
        ),
      );
    });

    test(
      'a field added to a session later, or an app type this build does not know, does not hide the session',
      () async {
        final apiClient = clientAnswering(
          409,
          deviceLimitReached(
            sessions: [
              {
                ...session('session-1'),
                'device_name': 'Pixel 9',
                'status': 'a status of the future',
                'app_type': 'a_type_of_the_future',
              },
            ],
          ),
        );

        await expectLater(
          logins['createSession']!(apiClient),
          throwsA(
            isA<DeviceLimitReachedException>()
                .having((e) => e.sessions.single.id, 'session', 'session-1')
                .having((e) => e.sessions.single.status, 'status', UserSessionStatus.unknown)
                .having((e) => e.sessions.single.appType, 'appType', isNull)
                .having((e) => e.canBeCompleted, 'canBeCompleted', isTrue),
          ),
        );
      },
    );

    test('sessions in a shape it does not know leave an empty list, not a parse error', () async {
      final apiClient = clientAnswering(409, {
        'code': 'device_limit_reached',
        'sessions': {'items': []},
        'pending_login_token': pendingLoginToken,
      });

      await expectLater(
        logins['createSession']!(apiClient),
        throwsA(
          isA<DeviceLimitReachedException>()
              .having((e) => e.sessions, 'sessions', isEmpty)
              .having((e) => e.canBeCompleted, 'canBeCompleted', isTrue),
        ),
      );
    });

    test('the token is not printed with the refusal', () async {
      final apiClient = clientAnswering(409, deviceLimitReached());

      await expectLater(
        logins['createSession']!(apiClient),
        throwsA(isA<DeviceLimitReachedException>().having((e) => '$e', 'toString', isNot(contains(pendingLoginToken)))),
      );
    });
  });

  group('a login refused for the device switch limit', () {
    for (final MapEntry(key: name, value: login) in logins.entries) {
      test('$name names it', () async {
        final apiClient = clientAnswering(403, {'code': 'device_switch_limit_reached'});

        await expectLater(
          login(apiClient),
          throwsA(
            isA<DeviceSwitchLimitReachedException>()
                .having((e) => e.statusCode, 'statusCode', 403)
                .having((e) => e.errorCode, 'errorCode', 'device_switch_limit_reached'),
          ),
        );
      });
    }
  });

  group('completing a waiting login', () {
    test('a token that ran out or was used means the login starts over', () async {
      final apiClient = clientAnswering(404, {'code': 'pending_login_not_found'});

      await expectLater(logins['completeSession']!(apiClient), throwsA(isA<PendingLoginNotFoundException>()));
    });

    test('a session that is already gone is told apart from a login that is', () async {
      final apiClient = clientAnswering(404, {'code': 'session_not_found'});

      await expectLater(
        logins['completeSession']!(apiClient),
        throwsA(allOf(isA<PendingLoginSessionNotFoundException>(), isNot(isA<PendingLoginNotFoundException>()))),
      );
    });
  });
}
