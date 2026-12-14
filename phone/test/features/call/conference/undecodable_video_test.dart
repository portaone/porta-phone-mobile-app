import 'package:flutter_test/flutter_test.dart';
import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/features/call/conference/undecodable_video.dart';

String _sdp(List<(String mid, int port)> sections) =>
    'v=0\r\n${sections.map((s) => 'm=video ${s.$2} UDP/TLS/RTP/SAVPF 96\r\na=mid:${s.$1}\r\n').join()}';

const _streams = [
  ConferenceVideoStream(mid: '0', feed: 2, kind: ConferenceVideoKind.camera),
  ConferenceVideoStream(mid: '1', feed: 3, kind: ConferenceVideoKind.camera),
];

const _publishers = [
  ConferenceVideoPublisher(feed: 1, kinds: [ConferenceVideoKind.camera]),
  ConferenceVideoPublisher(feed: 2, kinds: [ConferenceVideoKind.camera]),
  ConferenceVideoPublisher(feed: 3, kinds: [ConferenceVideoKind.camera]),
];

void main() {
  late UndecodableVideo undecodable;

  setUp(() => undecodable = UndecodableVideo());

  Set<int> feeds() => undecodable.feeds(streams: _streams, publishers: _publishers);

  test('nothing is undecodable before an answer', () {
    expect(feeds(), isEmpty);
  });

  test('a stream the answer declines is its participant\'s', () {
    undecodable.answered(offerSdp: _sdp([('0', 9), ('1', 9)]), answerSdp: _sdp([('0', 9), ('1', 0)]));

    expect(feeds(), {3});
  });

  test('a stream the room itself took out says nothing of decoding', () {
    // Janus offers a removed stream with port 0, and the answer declines it too.
    undecodable.answered(offerSdp: _sdp([('0', 9), ('1', 0)]), answerSdp: _sdp([('0', 9), ('1', 0)]));

    expect(feeds(), isEmpty);
  });

  test('a refused subscription makes its participants undecodable, until the next answer', () {
    undecodable.answered(offerSdp: _sdp([('0', 9), ('1', 9)]), answerSdp: _sdp([('0', 0), ('1', 0)]));
    undecodable.rejected({2, 3});

    expect(undecodable.feeds(streams: const [], publishers: _publishers), {
      2,
      3,
    }, reason: 'the room lists no streams once it dropped the subscription');

    undecodable.answered(offerSdp: _sdp([('0', 9)]), answerSdp: _sdp([('0', 9)]));
    expect(feeds(), isEmpty);
  });

  test('after a refusal, who starts publishing is not undecodable, and who stops is gone', () {
    // The room lists a new publisher before it offers his video: nothing says yet whether this
    // phone decodes it.
    undecodable.rejected({2, 3});

    expect(
      undecodable.feeds(
        streams: const [],
        publishers: const [
          ConferenceVideoPublisher(feed: 3, kinds: [ConferenceVideoKind.camera]),
          ConferenceVideoPublisher(feed: 4, kinds: [ConferenceVideoKind.camera]),
        ],
      ),
      {3},
    );
  });

  test('cleared, nothing is known', () {
    undecodable.answered(offerSdp: _sdp([('0', 9)]), answerSdp: _sdp([('0', 0)]));
    undecodable.rejected({2});

    undecodable.clear();

    expect(feeds(), isEmpty);
  });

  test('a section without a mid is named by its index, and only video counts', () {
    const offer = 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n';
    const answer = 'v=0\r\nm=audio 0 UDP/TLS/RTP/SAVPF 111\r\nm=video 0 UDP/TLS/RTP/SAVPF 96\r\n';

    expect(UndecodableVideo.declinedMids(offer: offer, answer: answer), {'1'});
  });
}
