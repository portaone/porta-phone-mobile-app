import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/models/models.dart';

import 'call_contract_harness.dart';

/// The contract of the queues that are not sequential: a restartable one and
/// a debounced one.
///
/// What the contract is here is the shape of the rule, not the handler behind
/// it: the decomposition that follows may move a handler into a component of
/// its own, and the queue it runs in stays the queue.
///
/// Not every transformer of the bloc is visible from the outside, and this
/// file says where it is not rather than pretending otherwise: a rule that
/// cannot be seen cannot be kept, and the next step of the decomposition has
/// to know which rules those are.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CallContractHarness h;
  tearDown(() => h.close());

  test('the client-event queue keeps the connection the last event reported', () async {
    h = await CallContractHarness.start();

    await h.signalingDisconnected();

    expect(h.bloc.state.callServiceState.signalingClientStatus, SignalingClientStatus.disconnect);

    await h.signalingConnected();

    expect(h.bloc.state.callServiceState.signalingClientStatus, SignalingClientStatus.connect);
    expect(h.bloc.state.callServiceState.lastSignalingClientConnectError, isNull);
  });
}
