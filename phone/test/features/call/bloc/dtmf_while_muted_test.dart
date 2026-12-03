import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'call_bloc_harness.dart';

/// A key pressed on a muted call still reaches the far end.
///
/// Mute takes the microphone off the call's audio sender, so that sender no
/// longer carries a track to be recognised by. An IVR menu is often dialled
/// with the call muted, and its digits travel on that same sender.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a key pressed on a call that sends is sent on its audio sender', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    final peer = h.seedEstablishedCall('call', line: 0);

    await h.bloc.performSendDTMF('call', '5');
    await pumpEventQueue();

    expect(peer.fakeSenders.single.dtmf.tones, ['5']);
  });

  test('a key pressed on a muted call is sent on its audio sender', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    final peer = h.seedEstablishedCall('call', line: 0);

    await h.bloc.performSetMuted('call', true);
    await pumpEventQueue();
    expect(peer.fakeSenders.single.track, isNull, reason: 'mute took the microphone off the sender');

    for (final key in ['2', '3', '7', '6', '#']) {
      await h.bloc.performSendDTMF('call', key);
      await pumpEventQueue();
    }

    expect(peer.fakeSenders.single.dtmf.tones, ['2', '3', '7', '6', '#']);
  });

  test('a key pressed on a muted call does not put the microphone back', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    final peer = h.seedEstablishedCall('call', line: 0);

    await h.bloc.performSetMuted('call', true);
    await pumpEventQueue();
    await h.bloc.performSendDTMF('call', '1');
    await pumpEventQueue();

    expect(peer.fakeSenders.single.track, isNull, reason: 'the far end still hears nothing but the key');
    expect(peer.fakeSenders.single.replaced, [null]);
  });

  test('a key the plugin refuses is dropped and the next key is still sent', () async {
    final h = CallBlocHarness();
    addTearDown(h.close);
    final peer = h.seedEstablishedCall('call', line: 0);
    final dtmf = peer.fakeSenders.single.dtmf;

    dtmf.failNext = PlatformException(code: 'sendDtmf', message: 'the sender cannot send DTMF');
    await h.bloc.performSendDTMF('call', '1');
    await pumpEventQueue();
    await h.bloc.performSendDTMF('call', '2');
    await pumpEventQueue();

    expect(dtmf.tones, ['2']);
  });
}
