import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'call_bloc_harness.dart';

/// A PBX that completes an attended transfer on its own side tells the target
/// who it now talks to in an update of the same call (`identity_changed`). The
/// call then shows the new party, by its number when it has no name, here and
/// on the platform's call screen; nothing of the party before is kept.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late CallBlocHarness h;

  setUp(() => h = CallBlocHarness());
  tearDown(() => h.close());

  UpdatingCallEvent update({required bool identityChanged, String? displayName}) => UpdatingCallEvent(
    line: 0,
    callId: 'a',
    caller: '1001',
    callee: '1003',
    callerDisplayName: displayName,
    identityChanged: identityChanged,
    jsep: const {'type': 'offer', 'sdp': 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n'},
  );

  /// Feeds the update and lets the server take the answer, so the handler is done before
  /// the test looks.
  Future<void> answered(UpdatingCallEvent event) async {
    h.signaling.emit(event);
    await h.settle(() => h.signaling.requests.whereType<UpdateRequest>().isNotEmpty);
    final answer = h.signaling.requests.whereType<UpdateRequest>().single;
    h.signaling.emit(UpdatedEvent(line: 0, callId: 'a', transaction: answer.transaction));
    await pumpEventQueue();
  }

  test('a call connected to a party without a name shows its number', () async {
    h.seedEstablishedCall('a', number: '1002', displayName: 'Test 1002');

    await answered(update(identityChanged: true));

    final call = h.bloc.state.retrieveActiveCall('a')!;
    expect(call.handle.value, '1001');
    expect(call.displayName, isNull);
    expect(h.callkeep.identityUpdates.last, (callId: 'a', handle: '1001', displayName: '1001'));
  });

  test('a call connected to a party with a name shows that name', () async {
    h.seedEstablishedCall('a', number: '1002', displayName: 'Test 1002');

    await answered(update(identityChanged: true, displayName: 'Test 1001'));

    expect(h.bloc.state.retrieveActiveCall('a')!.displayName, 'Test 1001');
    expect(h.callkeep.identityUpdates.last.displayName, 'Test 1001');
  });

  test('an update of the same party without a name keeps the name shown', () async {
    h.seedEstablishedCall('a', number: '1002', displayName: 'Test 1002');

    await answered(update(identityChanged: false));

    expect(h.bloc.state.retrieveActiveCall('a')!.displayName, 'Test 1002');
    expect(h.callkeep.identityUpdates.last.displayName, 'Test 1002');
  });
}
