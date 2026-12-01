import 'package:flutter_test/flutter_test.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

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
  const notice = HangupNotice();

  group('a cause the server named', () {
    test('on an unanswered outgoing call says the funds are short', () {
      final said = notice.of(402, cause: CallRefusalCause.paymentRequired, call: _call());
      expect(said, isA<CallPaymentRequiredNotification>());
    });

    test('on an unanswered outgoing call says the number is outside the tariff', () {
      final said = notice.of(499, cause: CallRefusalCause.destinationNotCovered, call: _call());
      expect(said, isA<CallDestinationNotCoveredNotification>());
    });

    test('wins over the meaning the app has for the code', () {
      final said = notice.of(403, cause: CallRefusalCause.paymentRequired, call: _call());
      expect(said, isA<CallPaymentRequiredNotification>());
    });

    test('is not said for a call already answered', () {
      final answered = _call(acceptedTime: DateTime(2026, 11, 28, 0, 1));
      expect(notice.of(402, cause: CallRefusalCause.paymentRequired, call: answered), isNull);
    });

    test('is not said for an incoming call', () {
      final incoming = _call(direction: CallDirection.incoming);
      expect(notice.of(402, cause: CallRefusalCause.paymentRequired, call: incoming), isNull);
    });

    test('is not said for a call the app does not hold', () {
      expect(notice.of(402, cause: CallRefusalCause.paymentRequired), isNull);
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
      expect(notice.of(404, call: _call()), isA<CallUnableToCompleteNotification>());
      expect(notice.of(402, call: _call()), isA<CallUnableToCompleteNotification>());
    });

    test('says nothing below 400, on an answered call or on an incoming one', () {
      expect(notice.of(0, call: _call()), isNull);
      expect(notice.of(404, call: _call(acceptedTime: DateTime(2026, 11, 28, 0, 1))), isNull);
      expect(notice.of(404, call: _call(direction: CallDirection.incoming)), isNull);
    });
  });

  test('an ordinary end of a call says nothing', () {
    expect(notice.of(603), isNull);
    expect(notice.of(480), isNull);
    expect(notice.of(487), isNull);
  });

  test('a code the app does not know says nothing', () {
    expect(notice.of(402), isNull);
    expect(notice.of(0), isNull);
    expect(notice.lacksOwnMessage(402), isFalse);
  });

  test('a code with a message of its own names it', () {
    expect(notice.of(486), isA<CallBusyNotification>());
    expect(notice.of(600), isA<CallBusyNotification>());
    expect(notice.of(484), isA<CallInvalidNumberNotification>());
    expect(notice.of(604), isA<CallUserNotExistNotification>());
    expect(notice.of(607), isA<CallUnwantedNotification>());
    expect(notice.of(608), isA<CallRejectedNotification>());
    expect(notice.lacksOwnMessage(486), isFalse);
  });

  test('a 403 gets the neutral message and is not reported as lacking one', () {
    expect(notice.of(403), isA<CallUnableToCompleteNotification>());
    expect(notice.lacksOwnMessage(403), isFalse);
  });

  test('a known code without a message of its own gets the neutral one and is reported', () {
    expect(notice.of(488), isA<CallUnableToCompleteNotification>());
    expect(notice.lacksOwnMessage(488), isTrue);
  });
}
