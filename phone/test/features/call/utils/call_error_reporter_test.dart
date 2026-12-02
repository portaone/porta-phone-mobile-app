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

  test('an ordinary end of a call says nothing', () {
    expect(hangup(603), isEmpty);
    expect(hangup(480), isEmpty);
    expect(hangup(487), isEmpty);
  });

  test('a code the app does not know says nothing', () {
    expect(hangup(402), isEmpty);
    expect(hangup(0), isEmpty);
  });

  test('a code with a message of its own names it', () {
    expect(hangup(486).single, isA<CallBusyNotification>());
  });

  test('busy everywhere is busy too', () {
    expect(hangup(600).single, isA<CallBusyNotification>());
  });

  test('an invalid number, an unknown user, an unwanted and a rejected call get their messages', () {
    hangup(484);
    hangup(604);
    hangup(607);
    hangup(608);
    expect(shown, [
      isA<CallInvalidNumberNotification>(),
      isA<CallUserNotExistNotification>(),
      isA<CallUnwantedNotification>(),
      isA<CallRejectedNotification>(),
    ]);
  });

  test('a 403 gets the neutral message', () {
    expect(hangup(403).single, isA<CallUnableToCompleteNotification>());
  });

  test('a known code without a message of its own gets the neutral message', () {
    expect(hangup(488).single, isA<CallUnableToCompleteNotification>());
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
    test('on an unanswered outgoing call says the funds are short', () {
      final said = refused(402, cause: CallRefusalCause.paymentRequired, call: _call());
      expect(said.single, isA<CallPaymentRequiredNotification>());
    });

    test('on an unanswered outgoing call says the number is outside the tariff', () {
      final said = refused(499, cause: CallRefusalCause.destinationNotCovered, call: _call());
      expect(said.single, isA<CallDestinationNotCoveredNotification>());
    });

    test('wins over the meaning the app has for the code', () {
      final said = refused(403, cause: CallRefusalCause.paymentRequired, call: _call());
      expect(said.single, isA<CallPaymentRequiredNotification>());
    });

    test('is not said for a call already answered', () {
      final answered = _call(acceptedTime: DateTime(2026, 11, 28, 0, 1));
      expect(refused(402, cause: CallRefusalCause.paymentRequired, call: answered), isEmpty);
    });

    test('is not said for an incoming call', () {
      final incoming = _call(direction: CallDirection.incoming);
      expect(refused(402, cause: CallRefusalCause.paymentRequired, call: incoming), isEmpty);
    });

    test('is not said for a call the app does not hold', () {
      expect(refused(402, cause: CallRefusalCause.paymentRequired), isEmpty);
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
    test('map to the causes', () {
      expect(CallRefusalCause.named('payment_required'), CallRefusalCause.paymentRequired);
      expect(CallRefusalCause.named('destination_not_covered'), CallRefusalCause.destinationNotCovered);
    });

    test('an unknown or missing name is no cause', () {
      expect(CallRefusalCause.named('destination_barred'), isNull);
      expect(CallRefusalCause.named(''), isNull);
      expect(CallRefusalCause.named(null), isNull);
    });
  });

  group('a failure code the app has no meaning for', () {
    test('on an unanswered outgoing call gets the neutral message', () {
      expect(refused(404, call: _call()).single, isA<CallUnableToCompleteNotification>());
    });

    test('a 408 gets the neutral message too: the switch never answered the call', () {
      // On PortaSIP an unanswered call ends with 480 or goes to voicemail; a 408 is the timeout of an
      // INVITE nobody answered, so the call could not be made.
      expect(refused(408, call: _call()).single, isA<CallUnableToCompleteNotification>());
    });

    test('says nothing below 400, on an answered call or on an incoming one', () {
      refused(0, call: _call());
      refused(404, call: _call(acceptedTime: DateTime(2026, 11, 28, 0, 1)));
      refused(404, call: _call(direction: CallDirection.incoming));
      expect(shown, isEmpty);
    });
  });
}
