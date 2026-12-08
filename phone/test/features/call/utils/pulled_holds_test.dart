import 'package:flutter_test/flutter_test.dart';

import 'package:webtrit_phone/features/call/utils/pulled_call_resumer.dart';
import 'package:webtrit_phone/features/call/utils/pulled_holds.dart';

String _offer(String audio, {String? session}) => [
  'v=0',
  'o=- 1 1 IN IP4 192.0.2.1',
  's=-',
  't=0 0',
  ?session,
  'm=audio 40000 UDP/TLS/RTP/SAVPF 0',
  'a=rtpmap:0 PCMU/8000',
  if (audio.isNotEmpty) audio,
  'm=video 0 UDP/TLS/RTP/SAVPF 96',
  'a=inactive',
].join('\r\n');

void main() {
  group('PulledCallResumer.offersRecvOnly', () {
    test('is true only for an audio section that receives and does not send', () {
      expect(PulledCallResumer.offersRecvOnly(_offer('a=recvonly')), isTrue);
      expect(PulledCallResumer.offersRecvOnly(_offer('a=sendonly')), isFalse);
      expect(PulledCallResumer.offersRecvOnly(_offer('a=inactive')), isFalse);
      expect(PulledCallResumer.offersRecvOnly(_offer('a=sendrecv')), isFalse);
    });

    test('takes the session direction when the audio section names none', () {
      expect(PulledCallResumer.offersRecvOnly(_offer('', session: 'a=recvonly')), isTrue);
      expect(PulledCallResumer.offersRecvOnly(_offer('a=sendrecv', session: 'a=recvonly')), isFalse);
    });

    test('is false with no direction and with no offer', () {
      expect(PulledCallResumer.offersRecvOnly(_offer('')), isFalse);
      expect(PulledCallResumer.offersRecvOnly(null), isFalse);
    });

    test('leaves offersSendRecv as it was', () {
      expect(PulledCallResumer.offersSendRecv(_offer('')), isTrue);
      expect(PulledCallResumer.offersSendRecv(_offer('a=sendrecv')), isTrue);
      expect(PulledCallResumer.offersSendRecv(_offer('a=recvonly')), isFalse);
      expect(PulledCallResumer.offersSendRecv(null), isTrue);
    });
  });

  group('PulledHolds', () {
    test('gives the mark of a call out once', () {
      final holds = PulledHolds()..heldAfterPull('a');
      expect(holds.takeMark('b'), isFalse);
      expect(holds.takeMark('a'), isTrue);
      expect(holds.takeMark('a'), isFalse);
    });

    test('drops the mark of a hold the platform refused', () {
      final holds = PulledHolds()
        ..heldAfterPull('a')
        ..holdRefused('a');
      expect(holds.takeMark('a'), isFalse);
    });

    test('forgets a call that was removed', () {
      final holds = PulledHolds()
        ..heldAfterPull('a')
        ..callRemoved('a');
      expect(holds.takeMark('a'), isFalse);
    });
  });
}
