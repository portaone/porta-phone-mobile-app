import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/call.dart';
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

void main() {
  const notice = RefusedCallNotice(CallRejectCodesConfig());

  group('the agreed codes', () {
    test('402 on an unanswered outgoing call says the funds are short', () {
      expect(notice.reasonOf(402, _call()), isA<CallPaymentRequiredNotification>());
    });

    test('499 on an unanswered outgoing call says the number is outside the tariff', () {
      expect(notice.reasonOf(499, _call()), isA<CallDestinationNotCoveredNotification>());
    });

    test('codes the operator agreed otherwise are read from the configuration', () {
      const custom = RefusedCallNotice(CallRejectCodesConfig(paymentRequired: 466, destinationNotCovered: 0));

      expect(custom.reasonOf(466, _call()), isA<CallPaymentRequiredNotification>());
      expect(custom.reasonOf(402, _call()), isNull);
      expect(custom.reasonOf(499, _call()), isNull, reason: 'a reason turned off names nothing');
      expect(custom.reasonOf(0, _call()), isNull, reason: 'the 0 that turns a reason off is no code');
    });

    test('an incoming call or one already answered is not a refusal', () {
      expect(notice.reasonOf(402, _call(direction: CallDirection.incoming)), isNull);
      expect(notice.reasonOf(402, _call(acceptedTime: DateTime(2026, 11, 28))), isNull);
      expect(notice.reasonOf(402, null), isNull, reason: 'a call the bloc does not hold');
    });

    test('a code that is none of them names no reason', () {
      expect(notice.reasonOf(404, _call()), isNull);
    });
  });

  group('a refusal code the app has no meaning for', () {
    test('gets the neutral message on an unanswered outgoing call', () {
      expect(notice.unknownOf(404, _call()), isA<CallUnableToCompleteNotification>());
      expect(notice.unknownOf(503, _call()), isA<CallUnableToCompleteNotification>());
    });

    test('says nothing for a code that is no failure', () {
      expect(notice.unknownOf(200, _call()), isNull);
      expect(notice.unknownOf(null, _call()), isNull);
    });

    test('says nothing for an incoming call or one already answered', () {
      expect(notice.unknownOf(404, _call(direction: CallDirection.incoming)), isNull);
      expect(notice.unknownOf(404, _call(acceptedTime: DateTime(2026, 11, 28))), isNull);
    });
  });
}
