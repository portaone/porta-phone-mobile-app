import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/models/models.dart';
import 'package:webtrit_phone/features/call/utils/utils.dart';

/// What the user is told for each response code a hangup may carry.
void main() {
  const notice = HangupNotice();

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
