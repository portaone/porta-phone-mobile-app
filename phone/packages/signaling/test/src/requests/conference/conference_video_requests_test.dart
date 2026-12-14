import 'package:test/test.dart';

import 'package:signaling/signaling.dart';

void main() {
  const offer = {'type': 'offer', 'sdp': 'v=0'};
  const answer = {'type': 'answer', 'sdp': 'v=0'};

  group('requests written in their wire shape', () {
    final cases = <SessionRequest, Map<String, Object?>>{
      const ConferenceVideoSubscribeRequest(transaction: 'v1'): {
        Request.typeKey: 'conference_video_subscribe',
        'transaction': 'v1',
      },
      const ConferenceVideoUnpublishRequest(transaction: 'v1'): {
        Request.typeKey: 'conference_video_unpublish',
        'transaction': 'v1',
      },
      const ConferenceVideoRestartRequest(transaction: 'v1'): {
        Request.typeKey: 'conference_video_restart',
        'transaction': 'v1',
      },
      const ConferenceVideoLeaveRequest(transaction: 'v1'): {
        Request.typeKey: 'conference_video_leave',
        'transaction': 'v1',
      },
      const ConferenceVideoAnswerRequest(transaction: 'v2', jsep: answer): {
        Request.typeKey: 'conference_video_answer',
        'transaction': 'v2',
        'jsep': answer,
      },
      const ConferenceVideoAnswerRequest(transaction: 'v3', jsep: answer, offerSession: '1797597199400179'): {
        Request.typeKey: 'conference_video_answer',
        'transaction': 'v3',
        'offer_session': '1797597199400179',
        'jsep': answer,
      },
      // The candidate is tagged with its PeerConnection.
      const ConferenceVideoIceTrickleRequest(
        transaction: 'v5',
        pc: ConferenceVideoPc.publisher,
        candidate: {'candidate': 'candidate:1', 'sdpMid': '0', 'sdpMLineIndex': 0},
      ): {
        Request.typeKey: 'conference_video_ice_trickle',
        'transaction': 'v5',
        'pc': 'publisher',
        'candidate': {'candidate': 'candidate:1', 'sdpMid': '0', 'sdpMLineIndex': 0},
      },
    };

    cases.forEach((request, wire) {
      test('${wire[Request.typeKey]} is written in its wire shape and decoded back', () {
        expect(request.toJson(), wire);
        expect(Request.fromJson(request.toJson()), equals(request));
      });
    });
  });

  group('$ConferenceVideoPublishRequest', () {
    test('names each m-line, as in the guide', () {
      const request = ConferenceVideoPublishRequest(
        transaction: 'v3',
        jsep: offer,
        descriptions: [
          ConferenceVideoDescription(mid: '0', kind: ConferenceVideoKind.camera),
          ConferenceVideoDescription(mid: '1', kind: ConferenceVideoKind.screen),
        ],
      );

      expect(request.toJson(), {
        Request.typeKey: 'conference_video_publish',
        'transaction': 'v3',
        'jsep': offer,
        'descriptions': [
          {'mid': '0', 'kind': 'camera'},
          {'mid': '1', 'kind': 'screen'},
        ],
      });
      expect(SessionRequest.fromJson(request.toJson()), equals(request));
    });

    test('without descriptions the field is left out, which Core reads as cameras', () {
      const request = ConferenceVideoPublishRequest(transaction: 'v3', jsep: offer);

      expect(request.toJson().containsKey('descriptions'), isFalse);
      expect(SessionRequest.fromJson(request.toJson()), equals(request));
    });
  });

  test('a description of an unknown kind is refused before the request is sent', () {
    const request = ConferenceVideoPublishRequest(
      transaction: 'v3',
      jsep: offer,
      descriptions: [ConferenceVideoDescription(mid: '0', kind: ConferenceVideoKind.unknown)],
    );

    expect(request.toJson, throwsArgumentError);
  });
}
