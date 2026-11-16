import 'package:logging/logging.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'package:webtrit_phone/features/call/utils/utils.dart';
import 'package:webtrit_phone/models/enableble.dart';
import 'package:webtrit_phone/models/encoding_settings.dart';
import 'package:webtrit_phone/models/rtp_codec_profile.dart';

final _logger = Logger('SdpSanitizer');

abstract class SdpSanitizer {
  void apply(RTCSessionDescription description);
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
  void apply(RTCSessionDescription description) {
    final originalSdp = description.sdp;
    if (originalSdp == null) return;

    final builder = SDPModBuilder(sdp: originalSdp);
    builder.removeUnknownProfiles(RTPCodecKind.audio);
    builder.removeUnknownProfiles(RTPCodecKind.video);
    var sanitizedSdp = builder.sdp;

    if (description.type == 'offer') {
      final settings = _settings?.call();
      sanitizedSdp = _withProfiles(sanitizedSdp, settings?.audioProfiles, RTPCodecKind.audio);
      sanitizedSdp = _withProfiles(sanitizedSdp, settings?.videoProfiles, RTPCodecKind.video);
    }

    if (sanitizedSdp != originalSdp) {
      _logger.info('Sdp sanitazer applied');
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
}
