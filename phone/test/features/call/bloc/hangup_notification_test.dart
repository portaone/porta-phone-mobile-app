import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/models/models.dart';

import 'call_bloc_harness.dart';

/// A hangup the server sends goes to the call error reporter, which decides what the user is
/// told (call_error_reporter_test.dart). The bloc hands it over with the code, the reason and
/// the call it held.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a hangup is handed to the error reporter with its code and reason', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emit(const HangupEvent(line: 0, callId: 'call', code: 403, reason: 'Auth Failed'));
    await pumpEventQueue();

    expect(h.errors.errors, [
      isA<CallHangup>()
          .having((e) => e.callId, 'callId', 'call')
          .having((e) => e.code, 'code', 403)
          .having((e) => e.reason, 'reason', 'Auth Failed'),
    ]);
  });

  test('the call the bloc held goes with the hangup', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    h.seedEstablishedCall('a');

    h.signaling.emit(const HangupEvent(line: 0, callId: 'a', code: 486, reason: 'Busy Here'));
    await pumpEventQueue();

    expect(h.errors.errors.single, isA<CallHangup>().having((e) => e.call?.callId, 'call', 'a'));
  });

  test('the cause the server named goes with the hangup', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emit(
      const HangupEvent(line: 0, callId: 'call', code: 402, reason: 'Call Rejected', cause: 'payment_required'),
    );
    await pumpEventQueue();

    expect(h.errors.errors.single, isA<CallHangup>().having((e) => e.cause, 'cause', CallRefusalCause.paymentRequired));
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
