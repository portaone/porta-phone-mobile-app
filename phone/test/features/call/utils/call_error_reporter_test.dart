import 'package:flutter_test/flutter_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/app/notifications/models/notification.dart';
import 'package:webtrit_phone/features/call/models/models.dart';
import 'package:webtrit_phone/features/call/utils/utils.dart';
import 'package:webtrit_phone/models/models.dart';

ActiveCall _call({CallDirection direction = CallDirection.outgoing, DateTime? acceptedTime}) => ActiveCall(
  direction: direction,
  line: 0,
  callId: 'call',
  handle: const CallkeepHandle.number('380441234567'),
  createdTime: DateTime(2026, 11, 28),
  video: false,
  processingStatus: CallProcessingStatus.outgoingRinging,
  acceptedTime: acceptedTime,
);

/// What the user is told for each response code a hangup may carry, and for the cause the
/// server may name with it.
void main() {
  late List<Notification> shown;
  late DefaultCallErrorReporter reporter;

  setUp(() {
    shown = [];
    reporter = DefaultCallErrorReporter(shown.add);
  });

  List<Notification> hangup(int code) {
    reporter.handle(CallHangup(callId: 'call', code: code, reason: 'reason'), null, 'test');
    return shown;
  }

  test('an ordinary end of a call and a code the app does not know say nothing', () {
    for (final code in [603, 480, 487, 402, 0]) {
      expect(hangup(code), isEmpty, reason: '$code');
    }
  });

  test('each code gets its message, a known code without one the neutral message', () {
    final expected = <int, Matcher>{
      486: isA<CallBusyNotification>(),
      600: isA<CallBusyNotification>(),
      484: isA<CallInvalidNumberNotification>(),
      604: isA<CallUserNotExistNotification>(),
      607: isA<CallUnwantedNotification>(),
      608: isA<CallRejectedNotification>(),
      403: isA<CallUnableToCompleteNotification>(),
      488: isA<CallUnableToCompleteNotification>(),
    };
    for (final MapEntry(key: code, value: matcher) in expected.entries) {
      shown.clear();
      expect(hangup(code).single, matcher, reason: '$code');
    }
  });

  List<Notification> refused(int code, {CallRefusalCause? cause, ActiveCall? call}) {
    reporter.handle(
      CallHangup(callId: 'call', code: code, reason: 'Call Rejected', cause: cause, call: call),
      null,
      'test',
    );
    return shown;
  }

  group('a cause the server named', () {
    test('on an unanswered outgoing call says what the server named', () {
      final expected = <(int, CallRefusalCause), Matcher>{
        (402, CallRefusalCause.paymentRequired): isA<CallPaymentRequiredNotification>(),
        (499, CallRefusalCause.destinationNotCovered): isA<CallDestinationNotCoveredNotification>(),
      };
      for (final MapEntry(key: (code, cause), value: matcher) in expected.entries) {
        shown.clear();
        expect(
          refused(code, cause: cause, call: _call()).single,
          matcher,
          reason: '$cause',
        );
      }
    });

    test('wins over the meaning the app has for the code', () {
      final said = refused(403, cause: CallRefusalCause.paymentRequired, call: _call());
      expect(said.single, isA<CallPaymentRequiredNotification>());
    });

    test('is not said for a call already answered, an incoming call or a call the app does not hold', () {
      final calls = <ActiveCall?>[
        _call(acceptedTime: DateTime(2026, 11, 28, 0, 1)),
        _call(direction: CallDirection.incoming),
        null,
      ];
      for (final call in calls) {
        expect(refused(402, cause: CallRefusalCause.paymentRequired, call: call), isEmpty);
      }
    });
  });

  group('a hangup the server marks service unreachable', () {
    List<Notification> unreachable({CallRefusalCause? cause, ActiveCall? call}) {
      reporter.handle(
        CallHangup(
          callId: 'call',
          code: 408,
          reason: 'Request Timeout',
          cause: cause,
          serviceUnreachable: true,
          call: call,
        ),
        null,
        'test',
      );
      return shown;
    }

    test('says the service is unavailable', () {
      expect(unreachable(call: _call()).single, isA<CallServiceUnavailableNotification>());
    });

    test('wins over a cause and over the meaning of the code', () {
      expect(
        unreachable(cause: CallRefusalCause.paymentRequired, call: _call()).single,
        isA<CallServiceUnavailableNotification>(),
      );
    });

    test('says nothing for a call the user already hung up', () {
      final hungUp = _call().copyWith(hungUpTime: DateTime(2026, 11, 28, 0, 1));
      expect(unreachable(call: hungUp), isEmpty);
    });

    test('says nothing for a call the app does not hold', () {
      expect(unreachable(), isEmpty);
    });
  });

  group('the names the server sends', () {
    test('map to the causes; an unknown or missing name is no cause', () {
      expect(CallRefusalCause.named('payment_required'), CallRefusalCause.paymentRequired);
      expect(CallRefusalCause.named('destination_not_covered'), CallRefusalCause.destinationNotCovered);
      expect(CallRefusalCause.named('destination_barred'), isNull);
      expect(CallRefusalCause.named(''), isNull);
      expect(CallRefusalCause.named(null), isNull);
    });
  });

  group('a failure code the app has no meaning for', () {
    test('on an unanswered outgoing call gets the neutral message, a 408 too', () {
      // On PortaSIP an unanswered call ends with 480 or goes to voicemail; a 408 is the timeout of an
      // INVITE nobody answered, so the call could not be made.
      for (final code in [404, 408]) {
        shown.clear();
        expect(refused(code, call: _call()).single, isA<CallUnableToCompleteNotification>(), reason: '$code');
      }
    });

    test('says nothing below 400, on an answered call or on an incoming one', () {
      refused(0, call: _call());
      refused(404, call: _call(acceptedTime: DateTime(2026, 11, 28, 0, 1)));
      refused(404, call: _call(direction: CallDirection.incoming));
      expect(shown, isEmpty);
    });
  });
}
