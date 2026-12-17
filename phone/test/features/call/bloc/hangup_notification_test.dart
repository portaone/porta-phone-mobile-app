import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/models/models.dart';

import 'call_bloc_harness.dart';

/// A hangup the server sends goes to the call error reporter, which decides what the user is
/// told (call_error_reporter_test.dart). The bloc hands it over with the code, the reason and
/// the call it held.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a hangup is handed to the error reporter with its code, reason, call and cause', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    h.seedEstablishedCall('a');

    h.signaling.emit(
      const HangupEvent(line: 0, callId: 'a', code: 402, reason: 'Call Rejected', cause: 'payment_required'),
    );
    await pumpEventQueue();

    expect(h.errors.errors, [
      isA<CallHangup>()
          .having((e) => e.callId, 'callId', 'a')
          .having((e) => e.code, 'code', 402)
          .having((e) => e.reason, 'reason', 'Call Rejected')
          .having((e) => e.call?.callId, 'call', 'a')
          .having((e) => e.cause, 'cause', CallRefusalCause.paymentRequired),
    ]);
  });

  test('a cause this build does not know goes as none', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emit(
      const HangupEvent(line: 0, callId: 'call', code: 499, reason: 'Call Rejected', cause: 'destination_barred'),
    );
    await pumpEventQueue();

    expect(h.errors.errors.single, isA<CallHangup>().having((e) => e.cause, 'cause', isNull));
  });
}
