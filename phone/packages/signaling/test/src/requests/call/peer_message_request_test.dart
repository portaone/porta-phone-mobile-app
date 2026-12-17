import 'package:test/test.dart';

import 'package:signaling/src/requests/call/call_requests.dart';
import 'package:signaling/src/requests/call_request.dart';
import 'package:signaling/src/requests/request.dart';

void main() {
  test('each peer message request is written in its wire shape and read back through the registries', () {
    final cases = <PeerMessageRequest, Map<String, Object?>>{
      const MediaStatePeerMessageRequest(transaction: 'transaction 1', line: 0, callId: 'qwerty', video: false): {
        Request.typeKey: 'peer_message',
        'transaction': 'transaction 1',
        'line': 0,
        'call_id': 'qwerty',
        'type': 'media_state',
        'data': {'video': false},
      },
      const ConferenceMutePeerMessageRequest(transaction: 't-1', line: 1, callId: 'qwerty', muted: true): {
        Request.typeKey: 'peer_message',
        'transaction': 't-1',
        'line': 1,
        'call_id': 'qwerty',
        'type': 'conference_mute_state',
        'data': {'muted': true},
      },
      const ConferenceHostAwayPeerMessageRequest(transaction: 't-1', line: 1, callId: 'qwerty', away: true): {
        Request.typeKey: 'peer_message',
        'transaction': 't-1',
        'line': 1,
        'call_id': 'qwerty',
        'type': 'conference_host_away',
        'data': {'away': true},
      },
    };

    for (final MapEntry(key: request, value: wire) in cases.entries) {
      expect(request.toJson(), wire);
      expect(CallRequest.fromJson(request.toJson()), equals(request));
      expect(PeerMessageRequest.fromJson(request.toJson()), equals(request));
    }
  });

  test('PeerMessageRequest: unknown type throws', () {
    expect(
      () => PeerMessageRequest.fromJson({
        Request.typeKey: 'peer_message',
        'transaction': 'transaction 1',
        'line': 0,
        'call_id': 'qwerty',
        'type': 'something_new',
        'data': {'foo': 'bar'},
      }),
      throwsArgumentError,
    );
  });
}
