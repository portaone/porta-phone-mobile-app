import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/app/session/session.dart';

class MockSessionVerifier extends Mock implements SessionVerifier {}

void main() {
  late MockSessionVerifier verifier;
  late List<SessionVerificationResult> logouts;
  late SessionInvalidationHandler handler;

  setUp(() {
    verifier = MockSessionVerifier();
    logouts = [];
    handler = SessionInvalidationHandler(verifier, performLogout: logouts.add);
  });

  void stubVerify(SessionVerificationResult result) {
    when(() => verifier.verify()).thenAnswer((_) async => result);
  }

  group('SessionInvalidationHandler', () {
    test('logs out on a missed session and on a required password change', () async {
      for (final result in const <SessionVerificationResult>[SessionMissed(), SessionPasswordChangeRequired()]) {
        logouts.clear();
        stubVerify(result);

        await handler.onSessionMissedReported();

        expect(logouts, [same(result)]);
      }
    });

    test('does not duplicate a logout the shell already dispatches', () async {
      stubVerify(const SessionLogoutDelegated());

      await handler.onSessionMissedReported();

      expect(logouts, isEmpty);
    });

    test('resolves a programming error without rethrowing', () async {
      when(() => verifier.verify()).thenAnswer((_) async => throw StateError('bug'));

      await handler.onSessionMissedReported();

      expect(logouts, isEmpty);
    });
  });
}
