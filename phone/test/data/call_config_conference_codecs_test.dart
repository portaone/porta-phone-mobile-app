import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webtrit_phone/data/data.dart';
import 'package:webtrit_phone/models/models.dart';

import '../helpers/feature_access_factories.dart';

/// The conference mixer's codecs as the build names them.
EncodingConfig _encodingFor(List<String>? names) {
  final appConfig = createMockAppConfig();
  final encoding = appConfig.callConfig.encoding;
  when(() => encoding.conferenceAudioCodecs).thenReturn(names);
  return CallMapper.map(appConfig, const FeatureOverrides(), null).encoding;
}

void main() {
  test('conference codecs are the voice codecs the build names, case aside, the default otherwise', () {
    for (final (names, expected, why) in <(List<String>?, Set<RTPCodec>, String)>[
      (null, {RTPCodec.opus, RTPCodec.pcma, RTPCodec.pcmu}, 'the build names none'),
      (['PCMU', 'g722'], {RTPCodec.pcmu, RTPCodec.g722}, 'the ones the build names, case aside'),
      (['amr', 'telephone-event', 'CN', 'red', 'pcma'], {RTPCodec.pcma}, 'unknown and non-voice names left out'),
      (['amr', 'telephone-event'], EncodingConfig.defaultConferenceAudioCodecs, 'nothing named is a voice codec'),
      (const [], EncodingConfig.defaultConferenceAudioCodecs, 'an empty list'),
    ]) {
      expect(_encodingFor(names).conferenceAudioCodecs, expected, reason: why);
    }
  });

  group('the list a person orders them from', () {
    EncodingConfig config(Set<RTPCodec> codecs) => EncodingConfig(
      bypassConfig: false,
      configurationAllowed: true,
      defaultPresetOverride: const DefaultPresetOverride(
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
      ),
      conferenceAudioCodecs: codecs,
    );

    test('is the default order of the mixer\'s codecs', () {
      final profiles = config(EncodingConfig.defaultConferenceAudioCodecs).conferenceAudioProfilesToChoose;

      expect(profiles.map((p) => p.option), [RTPCodecProfile.opus, RTPCodecProfile.pcmu, RTPCodecProfile.pcma]);
      expect(profiles.every((p) => p.enabled), isTrue);
    });

    test('holds only what the mixer speaks, and a codec the default does not name after the rest', () {
      final profiles = config({RTPCodec.g722, RTPCodec.pcma}).conferenceAudioProfilesToChoose;

      expect(profiles.map((p) => p.option), [RTPCodecProfile.pcma, RTPCodecProfile.g722]);
    });
  });
}
