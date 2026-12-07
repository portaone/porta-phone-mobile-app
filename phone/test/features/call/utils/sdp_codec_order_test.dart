import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:mocktail/mocktail.dart';

import 'package:webtrit_phone/features/call/utils/utils.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/encoding_preset/encoding_preset_repository.dart';
import 'package:webtrit_phone/repositories/encoding_settings/encoding_settings_repository.dart';

/// The codecs of a call in both directions. libwebrtc sends the first codec of
/// the remote offer it shares and answers in the offer's order, and the far
/// end sends the first codec of that answer. So the codecs the person disabled
/// come off an incoming offer before it is set (RemoteSdpSanitizer), the
/// caller's order stays, and an answer keeps the order of the offer it
/// answers (ModifyWithEncodingSettings): both directions run the caller's codec.
void main() {
  // A SIP caller listing G.722 first; G.729 is a codec this app does not have.
  final callerOffer = _sdp(
    audio: '9 111 0 18 101',
    audioLines: [
      'a=rtpmap:9 G722/8000',
      'a=rtpmap:111 opus/48000/2',
      'a=fmtp:111 minptime=10;useinbandfec=1',
      'a=rtpmap:0 PCMU/8000',
      'a=rtpmap:18 G729/8000',
      'a=rtpmap:101 telephone-event/8000',
      'a=fmtp:101 0-16',
    ],
  );

  List<Enableble<RTPCodecProfile>> profiles(Map<RTPCodecProfile, bool> enabled) => [
    for (final e in enabled.entries) (option: e.key, enabled: e.value),
  ];

  final defaults = EncodingSettings.defaultAudioProfilesOrder;

  group('RemoteSdpSanitizer on an offer', () {
    String sanitized(String sdp, {EncodingSettings? settings, String type = 'offer', bool bypass = false}) {
      final sanitizer = RemoteSdpSanitizer(settings: bypass ? () => null : () => settings);
      final description = RTCSessionDescription(sdp, type);
      sanitizer.apply(description);
      return description.sdp!;
    }

    test('keeps the caller\'s order, G.722 first, with the person\'s default order', () {
      final out = sanitized(callerOffer, settings: EncodingSettings(audioProfiles: defaults));
      expect(_payloads(out, 'audio'), '9 111 0 101');
    });

    test('keeps the caller\'s PCMU first', () {
      final pcmuFirst = callerOffer.replaceFirst(
        'm=audio 9 UDP/TLS/RTP/SAVPF 9 111 0 18 101',
        'm=audio 9 UDP/TLS/RTP/SAVPF 0 9 111 101',
      );
      final out = sanitized(pcmuFirst, settings: EncodingSettings(audioProfiles: defaults));
      expect(_payloads(out, 'audio'), '0 9 111 101');
    });

    test('does not follow a custom order on an offer', () {
      final custom = profiles({
        RTPCodecProfile.pcmu: true,
        RTPCodecProfile.g722: true,
        RTPCodecProfile.opus: true,
        RTPCodecProfile.telephoneEvent_8k: true,
      });
      final out = sanitized(callerOffer, settings: EncodingSettings(audioProfiles: custom));
      expect(_payloads(out, 'audio'), '9 111 0 101');
    });

    test('removes a disabled codec with its lines, so it is never sent', () {
      final noG722 = profiles({
        RTPCodecProfile.opus: true,
        RTPCodecProfile.g722: false,
        RTPCodecProfile.pcmu: true,
        RTPCodecProfile.telephoneEvent_8k: true,
      });
      final out = sanitized(callerOffer, settings: EncodingSettings(audioProfiles: noG722));
      expect(_payloads(out, 'audio'), '111 0 101');
      expect(out, isNot(contains('G722')));
    });

    test('removes a disabled codec offered by its static number without an rtpmap line', () {
      final bare = _sdp(audio: '9 0 8', audioLines: const []);
      final noG722 = profiles({RTPCodecProfile.g722: false, RTPCodecProfile.pcmu: true, RTPCodecProfile.pcma: true});
      final out = sanitized(bare, settings: EncodingSettings(audioProfiles: noG722));
      expect(_payloads(out, 'audio'), '0 8');
    });

    test('leaves the audio as received when no enabled voice codec is offered', () {
      final g722Only = _sdp(audio: '9 101', audioLines: ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']);
      final noG722 = profiles({
        RTPCodecProfile.opus: true,
        RTPCodecProfile.g722: false,
        RTPCodecProfile.telephoneEvent_8k: true,
      });
      final out = sanitized(g722Only, settings: EncodingSettings(audioProfiles: noG722));
      expect(_payloads(out, 'audio'), '9 101');
    });

    test('leaves the audio as received when the only codec offered is disabled, with no DTMF beside it', () {
      // Nothing is left to keep the section alive once G.722 is off it: an
      // emptied m= line cannot be set.
      final g722Alone = _sdp(audio: '9', audioLines: ['a=rtpmap:9 G722/8000']);
      final noG722 = profiles({RTPCodecProfile.opus: true, RTPCodecProfile.g722: false});
      final out = sanitized(g722Alone, settings: EncodingSettings(audioProfiles: noG722));
      expect(_payloads(out, 'audio'), '9');
      expect(out, contains('a=rtpmap:9 G722/8000'));
    });

    test('removes every payload of a disabled codec the offer lists twice', () {
      // H264 under one profile-level-id with both packetization modes, as
      // libwebrtc offers it; mid 2 so that the section is not taken for the
      // media server's video stub.
      final video = _sdp(
        audio: '111',
        audioLines: ['a=rtpmap:111 opus/48000/2'],
        video: '96 97 102 103 104 105',
        videoLines: [
          'a=rtpmap:96 VP8/90000',
          'a=rtpmap:97 rtx/90000',
          'a=fmtp:97 apt=96',
          'a=rtpmap:102 H264/90000',
          'a=fmtp:102 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f',
          'a=rtpmap:103 rtx/90000',
          'a=fmtp:103 apt=102',
          'a=rtpmap:104 H264/90000',
          'a=fmtp:104 level-asymmetry-allowed=1;packetization-mode=0;profile-level-id=42e01f',
          'a=rtpmap:105 rtx/90000',
          'a=fmtp:105 apt=104',
        ],
      ).replaceFirst('a=mid:1', 'a=mid:2');
      final noH264 = profiles({RTPCodecProfile.vp8: true, RTPCodecProfile.h264_42e01f: false});
      final out = sanitized(video, settings: EncodingSettings(videoProfiles: noH264));
      expect(_payloads(out, 'video'), '96');
      expect(out, isNot(contains('H264')));
      expect(out, isNot(contains('apt=102')));
      expect(out, isNot(contains('apt=104')));
    });

    test('knows both payloads of a codec the offer lists twice', () {
      final video = _sdp(
        audio: '111',
        audioLines: ['a=rtpmap:111 opus/48000/2'],
        video: '102 104',
        videoLines: [
          'a=rtpmap:102 H264/90000',
          'a=fmtp:102 packetization-mode=1;profile-level-id=42e01f',
          'a=rtpmap:104 H264/90000',
          'a=fmtp:104 packetization-mode=0;profile-level-id=42e01f',
        ],
      ).replaceFirst('a=mid:1', 'a=mid:2');
      final out = sanitized(video, bypass: true);
      expect(_payloads(out, 'video'), '102 104');
    });

    test('removes the redundancy and retransmission payloads of a disabled codec with it', () {
      // As this app offers it to another of its kind: red built of opus, and
      // an rtx whose apt has a parameter beside it.
      final withRed = _sdp(
        audio: '111 63 97 9 0 101',
        audioLines: [
          'a=rtpmap:111 opus/48000/2',
          'a=fmtp:111 minptime=10;useinbandfec=1',
          'a=rtpmap:63 red/48000/2',
          'a=fmtp:63 111/111',
          'a=rtpmap:97 rtx/48000/2',
          'a=fmtp:97 apt=111;rtx-time=3000',
          'a=rtpmap:9 G722/8000',
          'a=rtpmap:0 PCMU/8000',
          'a=rtpmap:101 telephone-event/8000',
        ],
      );
      final noOpus = profiles({
        RTPCodecProfile.opus: false,
        RTPCodecProfile.redundancy_audio: true,
        RTPCodecProfile.g722: true,
        RTPCodecProfile.pcmu: true,
      });
      final out = sanitized(withRed, settings: EncodingSettings(audioProfiles: noOpus));
      expect(_payloads(out, 'audio'), '9 0 101');
      expect(out, isNot(contains('red/48000')));
      expect(out, isNot(contains('111/111')));
      expect(out, isNot(contains('apt=111')));
    });

    test('keeps the redundancy payload of a codec that stays', () {
      final withRed = _sdp(
        audio: '111 63 9',
        audioLines: [
          'a=rtpmap:111 opus/48000/2',
          'a=rtpmap:63 red/48000/2',
          'a=fmtp:63 111/111',
          'a=rtpmap:9 G722/8000',
        ],
      );
      final noG722 = profiles({
        RTPCodecProfile.opus: true,
        RTPCodecProfile.redundancy_audio: true,
        RTPCodecProfile.g722: false,
      });
      final out = sanitized(withRed, settings: EncodingSettings(audioProfiles: noG722));
      expect(_payloads(out, 'audio'), '111 63');
    });

    test('knows a codec written with one channel, on a dynamic payload as well', () {
      final spelled = _sdp(
        audio: '96 9 18',
        audioLines: ['a=rtpmap:96 pcmu/8000/1', 'a=rtpmap:9 G722/8000/1', 'a=rtpmap:18 G729/8000'],
      );
      expect(_payloads(sanitized(spelled, bypass: true), 'audio'), '96 9');
      final noPcmu = profiles({RTPCodecProfile.pcmu: false, RTPCodecProfile.g722: true});
      final out = sanitized(spelled, settings: EncodingSettings(audioProfiles: noPcmu));
      expect(_payloads(out, 'audio'), '9');
    });

    test('knows an H264 profile written in upper case', () {
      final video = _sdp(
        audio: '111',
        audioLines: ['a=rtpmap:111 opus/48000/2'],
        video: '102',
        videoLines: ['a=rtpmap:102 H264/90000', 'a=fmtp:102 packetization-mode=1;profile-level-id=42E01F'],
      ).replaceFirst('a=mid:1', 'a=mid:2');
      expect(_payloads(sanitized(video, bypass: true), 'video'), '102');
    });

    test('keeps the person\'s audio list off an offer to a call in a conference', () {
      final noPcmu = profiles({RTPCodecProfile.g722: true, RTPCodecProfile.pcmu: false, RTPCodecProfile.opus: true});
      final description = RTCSessionDescription(callerOffer, 'offer');
      RemoteSdpSanitizer(settings: () => EncodingSettings(audioProfiles: noPcmu))
          .apply(description, audioSettings: false);
      // PCMU, disabled for ordinary calls, stays for the room; the codec this
      // app does not know still goes.
      expect(_payloads(description.sdp!, 'audio'), '9 111 0 101');
    });

    test('drops only the codecs this app does not know when the deployment bypasses the settings', () {
      final out = sanitized(callerOffer, bypass: true);
      expect(_payloads(out, 'audio'), '9 111 0 101');
    });

    test('keeps the caller\'s order when the person set no codec list', () {
      final out = sanitized(callerOffer, settings: EncodingSettings.blank());
      expect(_payloads(out, 'audio'), '9 111 0 101');
    });

    test('keeps the caller\'s video order and removes the disabled codecs', () {
      final video = _sdp(
        audio: '111',
        audioLines: ['a=rtpmap:111 opus/48000/2'],
        video: '96 97 98',
        videoLines: ['a=rtpmap:96 VP8/90000', 'a=rtpmap:97 VP9/90000', 'a=rtpmap:98 AV1/90000'],
      );
      final videoProfiles = profiles({
        RTPCodecProfile.vp9: true,
        RTPCodecProfile.vp8: true,
        RTPCodecProfile.av1: false,
      });
      final out = sanitized(video, settings: EncodingSettings(videoProfiles: videoProfiles));
      expect(_payloads(out, 'video'), '96 97');
    });

    test('leaves Janus\'s inactive video stub alone', () {
      final stub =
          '${_sdp(audio: '111', audioLines: ['a=rtpmap:111 opus/48000/2'])}'
          'm=video 0 UDP/TLS/RTP/SAVPF 0\r\nc=IN IP4 0.0.0.0\r\na=mid:1\r\na=inactive\r\n';
      final out = sanitized(
        stub,
        settings: EncodingSettings(videoProfiles: EncodingSettings.defaultVideoProfilesOrder),
      );
      expect(out, contains('m=video 0 UDP/TLS/RTP/SAVPF 0'));
    });

    test('knows a codec the far end names in another case', () {
      final ilbc = _sdp(
        audio: '97 0',
        audioLines: ['a=rtpmap:97 iLBC/8000', 'a=fmtp:97 mode=30', 'a=rtpmap:0 PCMU/8000'],
      );
      final out = sanitized(ilbc, settings: EncodingSettings(audioProfiles: defaults));
      expect(_payloads(out, 'audio'), '97 0');
    });

    test('leaves the media server\'s inactive video stub alone, a disabled video codec notwithstanding', () {
      final stub =
          '${_sdp(audio: '111', audioLines: ['a=rtpmap:111 opus/48000/2'])}'
          'm=video 0 UDP/TLS/RTP/SAVPF 0\r\nc=IN IP4 0.0.0.0\r\na=mid:1\r\na=inactive\r\n';
      final noVp8 = profiles({RTPCodecProfile.vp8: false, RTPCodecProfile.vp9: true});
      final description = RTCSessionDescription(stub, 'offer');
      RemoteSdpSanitizer(settings: () => EncodingSettings(videoProfiles: noVp8)).apply(description);
      expect(description.sdp, contains('m=video 0 UDP/TLS/RTP/SAVPF 0'));
    });

    test('does not reorder an answer, and still drops the codecs this app does not know', () {
      final out = sanitized(
        callerOffer,
        settings: EncodingSettings(audioProfiles: defaults),
        type: 'answer',
      );
      expect(_payloads(out, 'audio'), '9 111 0 101');
    });

    test('does not reorder a provisional answer of early media', () {
      final out = sanitized(
        callerOffer,
        settings: EncodingSettings(audioProfiles: defaults),
        type: 'pranswer',
      );
      expect(_payloads(out, 'audio'), '9 111 0 101');
    });
  });

  group('RemoteSdpSanitizer.offersVoice', () {
    final g722Only = _sdp(audio: '9 101', audioLines: ['a=rtpmap:9 G722/8000', 'a=rtpmap:101 telephone-event/8000']);
    final noG722 = profiles({RTPCodecProfile.opus: true, RTPCodecProfile.g722: false, RTPCodecProfile.pcmu: true});

    bool offers(String sdp, {EncodingSettings? settings, bool bypass = false}) =>
        RemoteSdpSanitizer(settings: bypass ? () => null : () => settings)
            .offersVoice(RTCSessionDescription(sdp, 'offer'));

    test('is true for an offer with an enabled voice codec', () {
      expect(offers(callerOffer, settings: EncodingSettings(audioProfiles: noG722)), isTrue);
    });

    test('is false when every voice codec offered is disabled, DTMF notwithstanding', () {
      expect(offers(g722Only, settings: EncodingSettings(audioProfiles: noG722)), isFalse);
    });

    test('is false for an offer of a codec this app does not have', () {
      final g729Only = _sdp(
        audio: '18 101',
        audioLines: ['a=rtpmap:18 G729/8000', 'a=rtpmap:101 telephone-event/8000'],
      );
      expect(offers(g729Only, bypass: true), isFalse);
    });

    test('is false when the only codec offered is disabled or unknown, with no DTMF beside it', () {
      // Nothing is left in the section then, which must not read as a codec.
      final g722Alone = _sdp(audio: '9', audioLines: ['a=rtpmap:9 G722/8000']);
      final g729Alone = _sdp(audio: '18', audioLines: ['a=rtpmap:18 G729/8000']);
      final bareG722 = _sdp(audio: '9', audioLines: const []);
      expect(offers(g722Alone, settings: EncodingSettings(audioProfiles: noG722)), isFalse);
      expect(offers(bareG722, settings: EncodingSettings(audioProfiles: noG722)), isFalse);
      expect(offers(g729Alone, settings: EncodingSettings(audioProfiles: noG722)), isFalse);
      expect(offers(g729Alone, bypass: true), isFalse);
    });

    test('is true when the deployment bypasses the settings and a known codec is offered', () {
      expect(offers(g722Only, bypass: true), isTrue);
    });

    test('does not judge an audio section turned off with port 0', () {
      final off = _sdp(audio: '9', audioLines: ['a=rtpmap:9 G722/8000']).replaceFirst('m=audio 9 ', 'm=audio 0 ');
      expect(offers(off, settings: EncodingSettings(audioProfiles: noG722)), isTrue);
    });

    test('does not judge an offer with no audio section', () {
      const videoOnly =
          'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\na=rtpmap:96 VP8/90000\r\n';
      expect(offers(videoOnly, settings: EncodingSettings(audioProfiles: noG722)), isTrue);
    });
  });

  group('ModifyWithEncodingSettings', () {
    // What libwebrtc answers to the sanitized offer: its order.
    final answer = _sdp(
      audio: '9 111 0 101',
      audioLines: [
        'a=rtpmap:9 G722/8000',
        'a=rtpmap:111 opus/48000/2',
        'a=rtpmap:0 PCMU/8000',
        'a=rtpmap:101 telephone-event/8000',
      ],
    );

    test('keeps the order of the offer in an answer', () {
      final description = RTCSessionDescription(answer, 'answer');
      munger(EncodingSettings(audioProfiles: defaults)).apply(description);
      expect(_payloads(description.sdp!, 'audio'), '9 111 0 101');
    });

    test('still removes a disabled codec from an answer', () {
      final noG722 = profiles({
        RTPCodecProfile.opus: true,
        RTPCodecProfile.g722: false,
        RTPCodecProfile.pcmu: true,
        RTPCodecProfile.telephoneEvent_8k: true,
      });
      final description = RTCSessionDescription(answer, 'answer');
      munger(EncodingSettings(audioProfiles: noG722)).apply(description);
      expect(_payloads(description.sdp!, 'audio'), '111 0 101');
    });

    test('puts an offer in the person\'s order', () {
      final description = RTCSessionDescription(answer, 'offer');
      munger(EncodingSettings(audioProfiles: defaults)).apply(description);
      expect(_payloads(description.sdp!, 'audio'), '111 9 0 101');
    });
  });

  group('an incoming call end to end', () {
    // The sanitizer on the caller's offer, then the answer libwebrtc builds in
    // that order, then the munger: the first codec of the offer as set (what
    // this side sends) and of the answer (what the caller sends) are one.
    for (final (name, offerPayloads, first) in [
      ('G.722 first', '9 111 0 101', '9'),
      ('PCMU first', '0 9 111 101', '0'),
      ('opus first', '111 9 0 101', '111'),
    ]) {
      test('the caller with $name gets the same codec in both directions', () {
        final offer = RTCSessionDescription(
          callerOffer.replaceFirst(
            'm=audio 9 UDP/TLS/RTP/SAVPF 9 111 0 18 101',
            'm=audio 9 UDP/TLS/RTP/SAVPF $offerPayloads',
          ),
          'offer',
        );
        RemoteSdpSanitizer(settings: () => EncodingSettings(audioProfiles: defaults)).apply(offer);
        final sent = _payloads(offer.sdp!, 'audio').split(' ').first;

        final answer = RTCSessionDescription(offer.sdp, 'answer');
        munger(EncodingSettings(audioProfiles: defaults)).apply(answer);
        final received = _payloads(answer.sdp!, 'audio').split(' ').first;

        expect(sent, first);
        expect(received, sent);
      });
    }
  });
}

ModifyWithEncodingSettings munger(EncodingSettings settings) {
  final presets = _MockEncodingPresetRepository();
  final custom = _MockEncodingSettingsRepository();
  when(() => presets.getEncodingPreset()).thenReturn(EncodingPreset.custom);
  when(() => custom.getEncodingSettings()).thenReturn(settings);
  return ModifyWithEncodingSettings(
    custom,
    const EncodingConfig(bypassConfig: false, configurationAllowed: true, defaultPresetOverride: _override),
    presets,
  );
}

class _MockEncodingPresetRepository extends Mock implements EncodingPresetRepository {}

class _MockEncodingSettingsRepository extends Mock implements EncodingSettingsRepository {}

const _override = DefaultPresetOverride(
  audioBitrate: null,
  videoBitrate: null,
  ptime: null,
  maxptime: null,
  opusSamplingRate: null,
  opusBitrate: null,
  opusStereo: null,
  opusDtx: null,
  removeStaticAudioRtpMaps: null,
  remapTE8payloadTo101: null,
);

String _sdp({
  required String audio,
  required List<String> audioLines,
  String? video,
  List<String> videoLines = const [],
}) {
  final b = StringBuffer()
    ..write('v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n')
    ..write('m=audio 9 UDP/TLS/RTP/SAVPF $audio\r\nc=IN IP4 0.0.0.0\r\na=mid:0\r\na=sendrecv\r\n');
  for (final l in audioLines) {
    b.write('$l\r\n');
  }
  if (video != null) {
    b.write('m=video 9 UDP/TLS/RTP/SAVPF $video\r\nc=IN IP4 0.0.0.0\r\na=mid:1\r\na=sendrecv\r\n');
    for (final l in videoLines) {
      b.write('$l\r\n');
    }
  }
  return b.toString();
}

String _payloads(String sdp, String kind) =>
    RegExp('m=$kind \\S+ \\S+ ([\\d ]+)').firstMatch(sdp)?.group(1)?.trim() ?? '';
