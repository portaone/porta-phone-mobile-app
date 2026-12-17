import 'package:test/test.dart';

import 'package:signaling/src/requests/conference/conference_requests.dart';
import 'package:signaling/src/requests/request.dart';
import 'package:signaling/src/requests/session_request.dart';

void main() {
  test('each conference request is written in its wire shape and read back through the registries', () {
    final cases = <SessionRequest, Map<String, Object?>>{
      const MergeRequest(transaction: 't1', lines: [0, 1]): {
        Request.typeKey: 'merge',
        'transaction': 't1',
        'lines': [0, 1],
      },
      // The line is a parameter, not an address.
      const ConferenceAddRequest(transaction: 't2', line: 2): {
        Request.typeKey: 'conference_add',
        'transaction': 't2',
        'line': 2,
      },
      const ConferenceAnswerRequest(transaction: 't3', jsep: {'type': 'answer', 'sdp': 'v=0'}): {
        Request.typeKey: 'conference_answer',
        'transaction': 't3',
        'jsep': {'type': 'answer', 'sdp': 'v=0'},
      },
      const ConferenceIceTrickleRequest(transaction: 't4', candidate: {'candidate': 'a=1', 'sdpMid': '0'}): {
        Request.typeKey: 'conference_ice_trickle',
        'transaction': 't4',
        'candidate': {'candidate': 'a=1', 'sdpMid': '0'},
      },
      // A null candidate is sent as the completed marker, like the line path.
      const ConferenceIceTrickleRequest(transaction: 't5'): {
        Request.typeKey: 'conference_ice_trickle',
        'transaction': 't5',
        'candidate': {'completed': true},
      },
      // Muted is carried explicitly, both ways.
      const ConferenceMuteRequest(transaction: 't6', line: 1, muted: true): {
        Request.typeKey: 'conference_mute',
        'transaction': 't6',
        'line': 1,
        'muted': true,
      },
      const ConferenceMuteRequest(transaction: 't7', line: 1, muted: false): {
        Request.typeKey: 'conference_mute',
        'transaction': 't7',
        'line': 1,
        'muted': false,
      },
      const ConferenceRemoveRequest(transaction: 't8', line: 0): {
        Request.typeKey: 'conference_remove',
        'transaction': 't8',
        'line': 0,
      },
      // Rejoin and hangup have no line and no call_id.
      const ConferenceRejoinRequest(transaction: 't8'): {Request.typeKey: 'conference_rejoin', 'transaction': 't8'},
      const ConferenceHangupRequest(transaction: 't9'): {Request.typeKey: 'conference_hangup', 'transaction': 't9'},
    };

    for (final MapEntry(key: request, value: wire) in cases.entries) {
      expect(request.toJson(), wire);
      expect(SessionRequest.fromJson(request.toJson()), equals(request));
      // Decoded through the base request too, as the Android service isolate does.
      expect(Request.fromJson(request.toJson()), equals(request));
    }
  });
}
