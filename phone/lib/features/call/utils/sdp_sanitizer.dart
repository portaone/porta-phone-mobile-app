import 'package:logging/logging.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:webtrit_phone/features/call/utils/utils.dart';
import 'package:webtrit_phone/models/enableble.dart';
import 'package:webtrit_phone/models/encoding_settings.dart';
import 'package:webtrit_phone/models/rtp_codec_profile.dart';

final _logger = Logger('SdpSanitizer');

abstract class SdpSanitizer {
  /// Cleans [description]. With [audioSettings] false the person's audio list
  /// is left out of it: the offer is for a call in a conference, whose codecs
  /// are the room's own list.
  void apply(RTCSessionDescription description, {bool audioSettings = true});

  /// Whether [description], an offer from the far end, offers a voice codec
  /// this side may take. True when it cannot tell (no SDP, no audio section).
  bool offersVoice(RTCSessionDescription description);
}

/// Cleans a description the far end sent before it is set.
///
/// Every description loses the codecs this app does not know. An offer also
/// loses the codecs the person disabled; the ones left keep the far end's
/// order. libwebrtc sends the first codec of the remote offer it shares and
/// answers in the offer's order, so the far end sends that same codec back and
/// both directions run the caller's codec. A codec removed only from the answer
/// would still be sent, since what is sent is taken from the offer.
///
/// An offer to a call in a conference that names a codec of the room keeps its
/// audio from the person's list: the room has a list of its own, and a codec
/// disabled for ordinary calls may be the one the room mixes.
///
/// A section turned off (port 0) is not touched, and one the settings would
/// leave with no codec of its own (only DTMF, comfort noise or redundancy) is
/// left as received: an m= line with nothing
/// to carry cannot be set.
///
/// Answers are not reordered either: this side sends the first codec of the far
/// end's answer, which is the one the far end chose to send as well.
class RemoteSdpSanitizer implements SdpSanitizer {
  RemoteSdpSanitizer({EncodingSettings? Function()? settings}) : _settings = settings;

  /// The encoding settings in force now; null when the deployment bypasses
  /// them, and then only the unknown codecs are removed.
  final EncodingSettings? Function()? _settings;

  @override
  void apply(RTCSessionDescription description, {bool audioSettings = true}) {
    final originalSdp = description.sdp;
    if (originalSdp == null) return;

    final builder = SDPModBuilder(sdp: originalSdp);
    builder.removeUnknownProfiles(RTPCodecKind.audio);
    builder.removeUnknownProfiles(RTPCodecKind.video);
    var sanitizedSdp = builder.sdp;

    if (description.type == 'offer') {
      final settings = _settings?.call();
      if (audioSettings) sanitizedSdp = _withProfiles(sanitizedSdp, settings?.audioProfiles, RTPCodecKind.audio);
      sanitizedSdp = _withProfiles(sanitizedSdp, settings?.videoProfiles, RTPCodecKind.video);
    }

    if (sanitizedSdp != originalSdp) {
      _logger.fine('Sdp sanitazer applied');
      description.sdp = sanitizedSdp;
    }
  }

  String _withProfiles(String sdp, List<Enableble<RTPCodecProfile>>? profiles, RTPCodecKind kind) {
    if (profiles == null) return sdp;
    final builder = SDPModBuilder(sdp: sdp);
    if (!builder.hasLiveSection(kind) || !builder.hasMediaCodec(kind)) return sdp;
    builder.applyProfiles(profiles, kind, reorder: false);
    if (!builder.hasMediaCodec(kind)) {
      _logger.info('Sdp sanitazer: no enabled ${kind.name} codec offered, the section is left as received');
      return sdp;
    }
    return builder.sdp;
  }

  /// Whether [description] offers a voice codec this app knows and the person
  /// has not disabled. A call whose offer has none cannot carry a voice: the
  /// app declines it with 488 rather than answer it with comfort noise and
  /// DTMF alone. True for a description with no SDP or no live audio section
  /// (none, or one turned off with port 0), which this does not judge.
  @override
  bool offersVoice(RTCSessionDescription description) {
    final sdp = description.sdp;
    if (sdp == null) return true;
    final builder = SDPModBuilder(sdp: sdp);
    if (!builder.hasLiveSection(RTPCodecKind.audio)) return true;
    builder.removeUnknownProfiles(RTPCodecKind.audio);
    final profiles = _settings?.call()?.audioProfiles;
    if (profiles != null) builder.applyProfiles(profiles, RTPCodecKind.audio, reorder: false);
    return builder.hasMediaCodec(RTPCodecKind.audio);
  }
}
