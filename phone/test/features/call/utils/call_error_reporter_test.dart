import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/app/notifications/models/notification.dart';
import 'package:webtrit_phone/features/call/models/models.dart';
import 'package:webtrit_phone/features/call/utils/utils.dart';

/// What the user is told for each response code a hangup may carry.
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
}
