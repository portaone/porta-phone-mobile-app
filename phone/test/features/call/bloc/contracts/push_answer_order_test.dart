// The order a call started by a push reaches the bloc in: the push, the offer
// the server hands over after the restart, and the person's answer on the
// system's screen come on their own, in any order.
//
// Each test drives one order a phone was seen to take, through the flows that
// exist in production (CallContractHarness), and checks that the call is
// answered to the server at once.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';

import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';

import 'call_contract_harness.dart';

const _offer = {'type': 'offer', 'sdp': 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n'};

IncomingCallEvent _incoming(String callId) =>
    IncomingCallEvent(line: 0, callId: callId, caller: '100', callee: '200', jsep: _offer);

/// Resolves the first lookup only when the test lets it: the lookup the offer's
/// handler makes, while the push's own lookup goes through.
class _HeldFirstLookup implements ContactResolver {
  final release = Completer<void>();
  var _lookups = 0;

  @override
  Future<Contact?> resolve(String? number) async {
    if (_lookups++ == 0) await release.future;
    return null;
  }
}

void main() {
  late CallContractHarness h;

  tearDown(() => h.close());

  test(
    'a push call added while the offer waits for its contact gets the offer before an answer waits for it',
    () async {
      final lookups = _HeldFirstLookup();
      h = await CallContractHarness.start(contactResolver: lookups);

      // The server hands the call over with its offer while the bloc holds none;
      // the offer's handler waits for the caller's contact.
      h.signaling.emit(_incoming('c1'));
      await h.pump();

      // Meanwhile the push adds the call, and the person answers it.
      h.bloc.didPresentIncomingCall(const CallkeepHandle.number('100'), null, false, 'c1', null);
      await h.settle(() => h.call('c1') != null);
      expect(await h.bloc.performAnswerCall('c1'), isTrue);
      await h.pump();

      lookups.release.complete();

      await h.settle(() => h.signaling.requests.whereType<AcceptRequest>().isNotEmpty);
      expect(h.signaling.requests.whereType<AcceptRequest>(), hasLength(1));
    },
  );

  test('an answer the system performed before the bloc held the call answers it once the push adds it', () async {
    h = await CallContractHarness.start();

    // The system answers a call the push has not added yet.
    expect(await h.bloc.performAnswerCall('c1'), isTrue);
    await h.pump();

    h.bloc.didPresentIncomingCall(const CallkeepHandle.number('100'), null, false, 'c1', null);
    h.callkeep.incomingRegistrationError = CallkeepIncomingCallError.callIdAlreadyExistsAndAnswered;
    h.signaling.emit(_incoming('c1'));

    await h.settle(() => h.signaling.requests.whereType<AcceptRequest>().isNotEmpty);
    expect(h.signaling.requests.whereType<AcceptRequest>(), hasLength(1));
    expect(h.callkeep.answers, isEmpty, reason: 'the system answered already; one more answer would be refused');
  });
}
