import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/call.dart';

import 'call_bloc_harness.dart';

/// The message shown when the server ends a call with an error response. A 403 from the switch
/// refuses one call (a destination outside the tariff, no funds, a blocked number) without saying
/// which; the account itself may still call other numbers, so the message must not send the user
/// to check the account.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a 403 hangup shows the neutral unable-to-complete message', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emit(const HangupEvent(line: 0, callId: 'call', code: 403, reason: 'Auth Failed'));
    await pumpEventQueue();

    expect(h.notifications, [isA<CallUnableToCompleteNotification>()]);
  });

  /// A places a call to [number] and the platform takes it; the call is outgoing, not answered.
  Future<String> placeCall(CallBlocHarness h, String number) async {
    h.bloc.add(CallControlEvent.started(number: number, video: false));
    await h.settle(() => h.callkeep.starts.isNotEmpty);
    return h.callkeep.starts.single.callId;
  }

  test('the agreed 402 on an unanswered outgoing call says the account has not enough funds', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    final callId = await placeCall(h, '555098');

    h.signaling.emit(HangupEvent(line: 0, callId: callId, code: 402, reason: 'Call Rejected'));
    await pumpEventQueue();

    expect(h.notifications, [isA<CallPaymentRequiredNotification>()]);
  });

  test('the agreed 499 on an unanswered outgoing call says the number is outside the tariff', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    final callId = await placeCall(h, '380441234567');

    h.signaling.emit(HangupEvent(line: 0, callId: callId, code: 499, reason: 'Call Rejected'));
    await pumpEventQueue();

    expect(h.notifications, [isA<CallDestinationNotCoveredNotification>()]);
  });

  test('an unknown refusal code on an unanswered outgoing call gets the neutral message', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    final callId = await placeCall(h, '380441234567');

    h.signaling.emit(HangupEvent(line: 0, callId: callId, code: 404, reason: 'Not Found'));
    await pumpEventQueue();

    expect(h.notifications, [isA<CallUnableToCompleteNotification>()]);
  });

  test('an agreed code ending a call already answered says nothing', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    h.seedEstablishedCall('a');

    h.signaling.emit(const HangupEvent(line: 0, callId: 'a', code: 402, reason: 'Call Rejected'));
    await pumpEventQueue();

    expect(h.notifications, isEmpty);
  });

  test('a busy hangup keeps its own message', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);

    h.signaling.emit(const HangupEvent(line: 0, callId: 'call', code: 486, reason: 'Busy Here'));
    await pumpEventQueue();

    expect(h.notifications, [isA<CallBusyNotification>()]);
  });
}
