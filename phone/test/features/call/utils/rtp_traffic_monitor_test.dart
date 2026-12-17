import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:webtrit_phone/features/call/utils/utils.dart';

class MockRTCPeerConnection extends Mock implements RTCPeerConnection {}

void main() {
  late MockRTCPeerConnection mockPeerConnection;

  setUp(() {
    mockPeerConnection = MockRTCPeerConnection();

    when(() => mockPeerConnection.getStats()).thenAnswer((_) async => []);
    when(() => mockPeerConnection.connectionState).thenReturn(RTCPeerConnectionState.RTCPeerConnectionStateConnected);
  });

  test('does not start timer and never calls getStats when checkInterval is zero or negative', () {
    for (final interval in [Duration.zero, const Duration(seconds: -5)]) {
      fakeAsync((async) {
        final monitor = RtpTrafficMonitor(peerConnection: mockPeerConnection, checkInterval: interval);

        monitor.start();
        async.elapse(const Duration(milliseconds: 50));

        verifyNever(() => mockPeerConnection.getStats());
        verifyNever(() => mockPeerConnection.connectionState);

        monitor.stop();
      });
    }
  });

  test('stops monitoring automatically if peer connection is closed', () {
    when(() => mockPeerConnection.connectionState).thenReturn(RTCPeerConnectionState.RTCPeerConnectionStateClosed);

    fakeAsync((async) {
      final monitor = RtpTrafficMonitor(
        peerConnection: mockPeerConnection,
        checkInterval: const Duration(milliseconds: 10),
      );

      monitor.start();
      async.elapse(const Duration(milliseconds: 35));

      verify(() => mockPeerConnection.connectionState).called(greaterThanOrEqualTo(1));
      verifyNever(() => mockPeerConnection.getStats());

      monitor.stop();
    });
  });
}
