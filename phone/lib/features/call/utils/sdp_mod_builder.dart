import 'package:sdp_transform/sdp_transform.dart' as sdp_transform;
import 'package:webtrit_phone/extensions/iterable.dart';
import 'package:webtrit_phone/models/enableble.dart';
import 'package:webtrit_phone/models/rtp_codec_profile.dart';

// TODO: cover with tests

class SDPModBuilder {
  SDPModBuilder({required String sdp}) : data = sdp_transform.parse(sdp);
  final Map<String, dynamic> data;

  /// Get the modified SDP string.
  String get sdp => sdp_transform.write(data, null);

  /// Sets the packetization-time for the audio codec.
  /// [ptime] is in milliseconds, range `10-120ms`
  /// Attects the packet size for transporting layer used to avoud MTU fitting issues.
  void setPtime(int? ptime, int? maxptime) {
    final audioMedia = _getMedia(RTPCodecKind.audio);

    if (ptime != null) {
      ptime = ptime.clamp(10, 120);
      audioMedia?['ptime'] = ptime;
    }

    if (maxptime != null) {
      maxptime = maxptime.clamp(10, 120);
      if (ptime != null && ptime > maxptime) maxptime = ptime;
      audioMedia?['maxptime'] = maxptime;
    }
  }

  /// Sets the target bitrate for audio and video media sections in the SDP (in kbps).
  /// [audio] in range of `8-256` kbps.
  /// [video] in range of `32-4000` kbps.
  /// Pass `null` to skip setting bitrate for either media kind.
  void setBitrate(int? audio, int? video) {
    if (audio != null) {
      audio = audio.clamp(8, 256);
      final media = _getMedia(RTPCodecKind.audio);
      if (media != null) _setBandwidth(media, audio);
    }

    if (video != null) {
      video = video.clamp(32, 4000);
      final media = _getMedia(RTPCodecKind.video);
      if (media != null) _setBandwidth(media, video);
    }
  }

  /// Set opus specific parameters
  /// [bandWidthLimit] limit maximum bandwidth in hz, range `8000-48000`.
  /// [bitrateLimit] limit maximum bitrate in kbps, range `6-500`.
  /// [stereo] stereo support on/off.
  /// [dtx] DTX support on/off.
  void setOpusParams(int? bandWidthLimit, int? bitrateLimit, bool? stereo, bool? dtx) {
    final profileId = _getProfileId(RTPCodecProfile.opus);
    if (profileId == null) return;

    final media = _getMedia(RTPCodecKind.audio);
    if (media == null) return;

    final fmtps = media['fmtp'] as List<dynamic>;

    for (var fmtp in fmtps) {
      if (fmtp['payload'] == profileId) {
        final config = fmtp['config'];
        if (config is! String) return;

        final configList = config.split(';');
        final configMap = <String, String>{};
        for (var item in configList) {
          final kv = item.split('=');
          if (kv.length == 2) configMap[kv[0]] = kv[1];
        }

        if (stereo != null) {
          configMap['stereo'] = stereo ? '1' : '0';
          configMap['sprop-stereo'] = stereo ? '1' : '0';
        }

        if (bandWidthLimit != null) {
          bandWidthLimit = bandWidthLimit.clamp(8000, 48000);
          configMap['maxplaybackrate'] = bandWidthLimit.toStringAsFixed(0);
          configMap['sprop-maxcapturerate'] = bandWidthLimit.toStringAsFixed(0);
        }

        if (bitrateLimit != null) {
          bitrateLimit = bitrateLimit.clamp(6, 500);
          configMap['maxaveragebitrate'] = (bitrateLimit * 1000).toStringAsFixed(0);
        }

        if (dtx != null) {
          configMap['usedtx'] = dtx ? '1' : '0';
        }

        String newConfig = '';
        for (var item in configMap.entries) {
          newConfig += '${item.key}=${item.value}';
          final hasNext = item.key != configMap.entries.last.key;
          if (hasNext) newConfig += ';';
        }

        fmtp['config'] = newConfig;
      }
    }
  }

  /// Removes the codec profile and all associated records e.g. fmtp, rtcp-fb, rtx etc.
  ///
  /// Every payload of the profile goes, not only the first: a description may
  /// list one codec more than once (H264 with packetization-mode 0 and 1 under
  /// one profile-level-id, as libwebrtc offers it), and a payload left behind
  /// would keep the codec in the description.
  Null removeProfile(RTPCodecProfile profile) {
    final media = _getMedia(profile.kind);
    if (media == null) return null;

    final profileIds = _getProfileIds(profile).map((id) => id.toString()).toSet();
    if (profileIds.isEmpty) return null;

    final payloads = switch (media['payloads']) {
      String p => p.split(' '),
      int p => [p.toString()],
      _ => const <String>[],
    };
    final rtpMaps = media['rtp'] is List<dynamic> ? media['rtp'] as List<dynamic> : const [];
    final fmtps = media['fmtp'] is List<dynamic> ? media['fmtp'] as List<dynamic> : const [];
    final rtcpFbs = media['rtcpFb'] is List<dynamic> ? media['rtcpFb'] as List<dynamic> : const [];

    final removed = _withDependents(profileIds, fmtps);
    bool isKept(dynamic record) => !removed.contains(record['payload'].toString());

    media['payloads'] = payloads.where((p) => !removed.contains(p)).join(' ');
    media['rtp'] = rtpMaps.where(isKept).toList();
    media['fmtp'] = fmtps.where(isKept).toList();
    media['rtcpFb'] = rtcpFbs.where(isKept).toList();
  }

  /// Reorder the media codecs by the given order.
  /// [profiles] is a list of RTPCodecProfile.
  /// [kind] is the kind of media profiles to reorder.
  /// Used to prioritize the codecs in the SDP negotiation.
  void reorderProfiles(List<RTPCodecProfile> profiles, RTPCodecKind kind) {
    final media = _getMedia(kind);

    if (profiles.isNotEmpty && media != null) {
      final originalPayloads = [];
      final originalRtpMaps = [];
      final originalFmtps = [];
      final originalRtcpFbs = [];

      if (media['payloads'] is int) originalPayloads.add(media['payloads'].toString());
      if (media['payloads'] is String) originalPayloads.addAll((media['payloads'] as String).split(' '));
      if (media['rtp'] is List<dynamic>) originalRtpMaps.addAll(media['rtp'] as List<dynamic>);
      if (media['fmtp'] is List<dynamic>) originalFmtps.addAll(media['fmtp'] as List<dynamic>);
      if (media['rtcpFb'] is List<dynamic>) originalRtcpFbs.addAll(media['rtcpFb'] as List<dynamic>);

      final newPayloads = <String>[];
      final reorderedRtpMaps = [];
      final reorderedFmtps = [];
      final reorderedRtcpFbs = [];

      for (var profile in profiles) {
        final profileId = _getProfileId(profile);

        final rtpMap = originalRtpMaps.firstWhereOrNull((r) => r['payload'] == profileId);
        final fmtp = originalFmtps.firstWhereOrNull((f) => f['payload'] == profileId);
        final rtcpFb = originalRtcpFbs.firstWhereOrNull((f) => f['payload'] == profileId);

        final rtxFmtp = originalFmtps.firstWhereOrNull((f) => f['config'] == 'apt=$profileId');
        final rtxProfileId = rtxFmtp != null ? rtxFmtp['payload'] : null;
        final rtxRtpMap = originalRtpMaps.firstWhereOrNull((r) => r['payload'] == rtxProfileId);

        if (profileId != null) {
          newPayloads.add(profileId.toString());
          originalPayloads.remove(profileId.toString());
        }

        if (rtxProfileId != null) {
          newPayloads.add(rtxProfileId.toString());
          originalPayloads.remove(rtxProfileId.toString());
        }

        if (rtpMap != null) {
          reorderedRtpMaps.add(rtpMap);
          originalRtpMaps.remove(rtpMap);
        }

        if (fmtp != null) {
          reorderedFmtps.add(fmtp);
          originalFmtps.remove(fmtp);
        }
        if (rtcpFb != null) {
          reorderedRtcpFbs.add(rtcpFb);
          originalRtcpFbs.remove(rtcpFb);
        }

        if (rtxRtpMap != null) {
          reorderedRtpMaps.add(rtxRtpMap);
          originalRtpMaps.remove(rtxRtpMap);
        }
        if (rtxFmtp != null) {
          reorderedFmtps.add(rtxFmtp);
          originalFmtps.remove(rtxFmtp);
        }

        // Mix the reordered and rest of original records for the media that are not in the known profiles list.
        media['payloads'] = [...newPayloads, ...originalPayloads].join(' ');
        media['rtp'] = [...reorderedRtpMaps, ...originalRtpMaps];
        media['fmtp'] = [...reorderedFmtps, ...originalFmtps];
        media['rtcpFb'] = [...reorderedRtcpFbs, ...originalRtcpFbs];
      }
    }
  }

  /// Leaves in the audio section only the payloads of the [allowed] codecs,
  /// and those that carry no voice of their own - DTMF (`telephone-event`) and
  /// comfort noise (`CN`) - dropping with every other payload what is tied to
  /// it: its rtpmap, fmtp and rtcp-fb lines and an rtx payload pointing at it.
  ///
  /// A payload is named by its rtpmap, or by its RFC 3551 static number when
  /// the rtpmap line has been left out (see [removeStaticAudioRtpMaps]); a
  /// dynamic one with neither is unknown and kept.
  ///
  /// Changes nothing when none of the [allowed] codecs is offered: an audio
  /// section left with no voice codec cannot carry a call at all, which is
  /// worse than one the far end may answer on another codec.
  ///
  /// Returns whether anything was removed.
  bool keepAudioCodecs(Set<RTPCodec> allowed) {
    final media = _getMedia(RTPCodecKind.audio);
    if (media == null) return false;

    final names = _payloadNames(media);
    final payloads = names.keys.toList();
    final rtpMaps = media['rtp'] is List<dynamic> ? media['rtp'] as List<dynamic> : const [];
    final fmtps = media['fmtp'] is List<dynamic> ? media['fmtp'] as List<dynamic> : const [];
    final rtcpFbs = media['rtcpFb'] is List<dynamic> ? media['rtcpFb'] as List<dynamic> : const [];

    final voice = allowed.map((c) => c.sdpKey.toLowerCase()).toSet();
    final service = {RTPCodec.telephoneEvent, RTPCodec.cn}.map((c) => c.sdpKey.toLowerCase()).toSet();
    if (!names.values.any(voice.contains)) return false;

    final removed = _withDependents({
      for (final MapEntry(key: payload, value: name) in names.entries)
        if (name != null && name != 'rtx' && !voice.contains(name) && !service.contains(name)) payload,
    }, fmtps);
    if (removed.isEmpty) return false;

    bool isKept(dynamic record) => !removed.contains(record['payload'].toString());
    media['payloads'] = payloads.where((p) => !removed.contains(p)).join(' ');
    media['rtp'] = rtpMaps.where(isKept).toList();
    media['fmtp'] = fmtps.where(isKept).toList();
    media['rtcpFb'] = rtcpFbs.where(isKept).toList();
    return true;
  }

  /// Whether the audio section names one of [codecs].
  bool offersAudioCodec(Set<RTPCodec> codecs) {
    final media = _getMedia(RTPCodecKind.audio);
    if (media == null) return false;
    final wanted = codecs.map((c) => c.sdpKey.toLowerCase()).toSet();
    return _payloadNames(media).values.any(wanted.contains);
  }

  /// Removes the disabled [profiles] of [kind] and, with [reorder], puts the
  /// enabled ones first in the order [profiles] lists them; payloads no
  /// profile names keep their relative order after them.
  ///
  /// [profiles] is the person's codec list from the encoding settings.
  void applyProfiles(List<Enableble<RTPCodecProfile>> profiles, RTPCodecKind kind, {bool reorder = true}) {
    final ofKind = profiles.where((p) => p.option.kind == kind);
    for (final profile in ofKind.where((p) => !p.enabled)) {
      removeProfile(profile.option);
    }
    if (reorder) {
      reorderProfiles(ofKind.where((p) => p.enabled).map((p) => p.option).toList(), kind);
    }
  }

  /// Whether the section of [kind] still holds a payload that carries media
  /// of its own: anything but redundancy, retransmission, FEC, DTMF and
  /// comfort noise. A payload this cannot name (a dynamic one without its
  /// rtpmap line) counts, since it may be a codec.
  ///
  /// False when there is no section of [kind].
  bool hasMediaCodec(RTPCodecKind kind) {
    final media = _getMedia(kind);
    if (media == null) return false;
    const notMedia = {'red', 'rtx', 'ulpfec', 'flexfec-03', 'telephone-event', 'cn'};
    return _payloadNames(media).values.any((name) => !notMedia.contains(name));
  }

  /// Whether the section of [kind] is there and not turned off: port 0 marks
  /// a section refused or disabled, such as the media server's inactive video
  /// stub for a far end with no video.
  bool hasLiveSection(RTPCodecKind kind) {
    final media = _getMedia(kind);
    return media != null && media['port'] != 0;
  }

  /// The voice codec an answer settled on: the first audio payload that
  /// carries voice, as [RTPCodec.sdpKey] in lower case. Redundancy, rtx, DTMF
  /// and comfort noise wrap or sit beside the voice and are passed over.
  ///
  /// Null when the description has no audio, or names no voice payload this
  /// can recognise - a dynamic payload without its rtpmap line.
  String? audioCodecInUse() {
    final media = _getMedia(RTPCodecKind.audio);
    if (media == null) return null;
    const notVoice = {'red', 'rtx', 'ulpfec', 'telephone-event', 'cn'};
    for (final name in _payloadNames(media).values) {
      if (name == null) return null;
      if (!notVoice.contains(name)) return name;
    }
    return null;
  }

  /// [removed] with the payloads that cannot stand without one of them: a
  /// retransmission payload pointing at it (`apt=96`, alone or among other
  /// parameters) and a redundancy payload built of it (`111/111`, RFC 2198).
  /// Left behind, such a payload names a codec the section no longer has.
  static Set<String> _withDependents(Set<String> removed, List<dynamic> fmtps) {
    final all = {...removed};
    for (final fmtp in fmtps) {
      final config = '${fmtp['config']}'.trim();
      final apt = RegExp(r'(?:^|;)\s*apt=(\d+)').firstMatch(config)?.group(1);
      final redundant = RegExp(r'^\d+(/\d+)+$').hasMatch(config) ? config.split('/') : const <String>[];
      if ((apt != null && removed.contains(apt)) || redundant.any(removed.contains)) {
        all.add(fmtp['payload'].toString());
      }
    }
    return all;
  }

  /// The payloads of [media] in their order, each with its encoding name in
  /// lower case: from its rtpmap line, or for a static audio payload whose line
  /// was left out (see [removeStaticAudioRtpMaps]) from RFC 3551; null for a
  /// payload that is neither. The RFC 3551 table is audio's: payload 0 of the
  /// media server's inactive video stub names nothing.
  static Map<String, String?> _payloadNames(Map<String, dynamic> media) {
    // A section emptied of its payloads writes them as an empty string, which
    // must not read back as one nameless payload.
    final payloads = switch (media['payloads']) {
      String p => p.split(' ').where((payload) => payload.isNotEmpty).toList(),
      int p => [p.toString()],
      _ => <String>[],
    };
    final rtpMaps = media['rtp'] is List<dynamic> ? media['rtp'] as List<dynamic> : const [];
    return {
      for (final payload in payloads)
        payload:
            (rtpMaps.firstWhereOrNull((r) => r['payload'].toString() == payload)?['codec'] as String?)?.toLowerCase() ??
            (media['type'] == RTPCodecKind.audio.name ? _staticPayloadNames[payload] : null),
    };
  }

  /// The audio payload types RFC 3551 assigns statically, by encoding name in
  /// lower case. Wider than [RTPCodecProfile.staticPayload], which holds only
  /// the codecs this app offers: a far end may send any of these without its
  /// rtpmap line.
  static const _staticPayloadNames = {
    '0': 'pcmu',
    '3': 'gsm',
    '4': 'g723',
    '5': 'dvi4',
    '6': 'dvi4',
    '7': 'lpc',
    '8': 'pcma',
    '9': 'g722',
    '10': 'l16',
    '11': 'l16',
    '12': 'qcelp',
    '13': 'cn',
    '14': 'mpa',
    '15': 'g728',
    '16': 'dvi4',
    '17': 'dvi4',
    '18': 'g729',
  };

  /// Removes all audio extmaps from the SDP.
  /// Used to reduce the SDP size and avoid issues with some endpoints.
  void removeAudioExtmaps() {
    final media = _getMedia(RTPCodecKind.audio);
    if (media == null) return;
    media.remove('ext');
  }

  /// Removes static audio RTP maps from the SDP.
  /// Used to reduce the SDP size and avoid issues with some endpoints.
  void removeStaticAudioRtpMaps() {
    final media = _getMedia(RTPCodecKind.audio);
    if (media == null) return;

    final originalPayloads = [];
    final originalRtpMaps = [];
    final originalFmtps = [];
    final originalRtcpFbs = [];

    if (media['payloads'] is int) originalPayloads.add(media['payloads'].toString());
    if (media['payloads'] is String) originalPayloads.addAll((media['payloads'] as String).split(' '));
    if (media['rtp'] is List<dynamic>) originalRtpMaps.addAll(media['rtp'] as List<dynamic>);
    if (media['fmtp'] is List<dynamic>) originalFmtps.addAll(media['fmtp'] as List<dynamic>);
    if (media['rtcpFb'] is List<dynamic>) originalRtcpFbs.addAll(media['rtcpFb'] as List<dynamic>);

    final staticPayloads = RTPCodecProfile.values
        .where((p) => p.staticPayload != null)
        .map((p) => p.staticPayload.toString())
        .toSet();

    final modedRtpMaps = originalRtpMaps.where((r) => !staticPayloads.contains(r['payload'].toString()));
    final modedFmtps = originalFmtps.where((f) => !staticPayloads.contains(f['payload'].toString()));
    final modedRtcpFbs = originalRtcpFbs.where((f) => !staticPayloads.contains(f['payload'].toString()));

    media['rtp'] = modedRtpMaps.toList();
    media['fmtp'] = modedFmtps.toList();
    media['rtcpFb'] = modedRtcpFbs.toList();
  }

  /// Remap the Telephone event 8k payload to 101 for compatibility with some endpoints.
  void remapTE8payloadTo101() {
    final media = _getMedia(RTPCodecKind.audio);
    if (media == null) return;

    final originalPayloads = [];
    final originalRtpMaps = [];
    final originalFmtps = [];
    final originalRtcpFbs = [];

    if (media['payloads'] is int) originalPayloads.add(media['payloads'].toString());
    if (media['payloads'] is String) originalPayloads.addAll((media['payloads'] as String).split(' '));
    if (media['rtp'] is List<dynamic>) originalRtpMaps.addAll(media['rtp'] as List<dynamic>);
    if (media['fmtp'] is List<dynamic>) originalFmtps.addAll(media['fmtp'] as List<dynamic>);
    if (media['rtcpFb'] is List<dynamic>) originalRtcpFbs.addAll(media['rtcpFb'] as List<dynamic>);

    final te8Rtp = originalRtpMaps.firstWhereOrNull((r) => r['codec'] == 'telephone-event' && r['rate'] == 8000);
    if (te8Rtp == null) return;

    final te8Payload = te8Rtp['payload'];
    if (te8Payload == 101) return; // already remapped

    // Check if payload 101 is already used
    final payload101Used = originalRtpMaps.any((r) => r['payload'] == 101);
    if (payload101Used) return; // cannot remap

    // Remap payload
    te8Rtp['payload'] = 101;

    for (var fmtp in originalFmtps) {
      if (fmtp['payload'] == te8Payload) {
        fmtp['payload'] = 101;
      }
    }

    for (var rtcpFb in originalRtcpFbs) {
      if (rtcpFb['payload'] == te8Payload) {
        rtcpFb['payload'] = 101;
      }
    }

    final modedPayloads = originalPayloads.map((p) {
      if (p == te8Payload.toString()) return '101';
      return p;
    });

    media['payloads'] = modedPayloads.join(' ');
    media['rtp'] = originalRtpMaps;
    media['fmtp'] = originalFmtps;
    media['rtcpFb'] = originalRtcpFbs;
  }

  /// Removes all `goog-remb` RTCP feedback entries from every media section.
  /// Some endpoints reject or misbehave on `a=rtcp-fb:* goog-remb` lines.
  void removeREMBFeedbacks() {
    final mediaList = data['media'] as List<dynamic>;
    for (final media in mediaList) {
      if (media['rtcpFb'] is List<dynamic>) {
        media['rtcpFb'] = (media['rtcpFb'] as List<dynamic>).where((fb) => fb['type'] != 'goog-remb').toList();
      }
    }
  }

  /// Removes all `transport-cc` RTCP feedback entries from every media section.
  /// Some endpoints reject or misbehave on `a=rtcp-fb:* transport-cc` lines.
  void removeTWCCFeedbacks() {
    final mediaList = data['media'] as List<dynamic>;
    for (final media in mediaList) {
      if (media['rtcpFb'] is List<dynamic>) {
        media['rtcpFb'] = (media['rtcpFb'] as List<dynamic>).where((fb) => fb['type'] != 'transport-cc').toList();
      }
    }
  }

  /// Removes the transport-wide congestion control extmap (`draft-holmer-rmcat-transport-wide-cc-extensions-01`)
  /// from every media section.
  void removeTWCCExtmap() {
    const uri = 'http://www.ietf.org/id/draft-holmer-rmcat-transport-wide-cc-extensions-01';
    _removeExtmapByUri(uri);
  }

  /// Removes the absolute send time extmap (`abs-send-time`) from every media section.
  void removeAbsSendTimeExtmap() {
    const uri = 'http://www.webrtc.org/experiments/rtp-hdrext/abs-send-time';
    _removeExtmapByUri(uri);
  }

  /// Removes the playout delay extmap (`playout-delay`) from every media section.
  void removePlayoutDelayExtmap() {
    const uri = 'http://www.webrtc.org/experiments/rtp-hdrext/playout-delay';
    _removeExtmapByUri(uri);
  }

  /// Removes the video content type extmap (`video-content-type`) from every media section.
  void removeVideoContentTypeExtmap() {
    const uri = 'http://www.webrtc.org/experiments/rtp-hdrext/video-content-type';
    _removeExtmapByUri(uri);
  }

  /// Removes the video timing extmap (`video-timing`) from every media section.
  void removeVideoTimingExtmap() {
    const uri = 'http://www.webrtc.org/experiments/rtp-hdrext/video-timing';
    _removeExtmapByUri(uri);
  }

  /// Removes the color space extmap (`color-space`) from every media section.
  void removeColorSpaceExtmap() {
    const uri = 'http://www.webrtc.org/experiments/rtp-hdrext/color-space';
    _removeExtmapByUri(uri);
  }

  /// Removes the audio level extmap (`ssrc-audio-level`, RFC 6464) from every media section.
  void removeAudioLevelExtmap() {
    const uri = 'urn:ietf:params:rtp-hdrext:ssrc-audio-level';
    _removeExtmapByUri(uri);
  }

  /// Removes the transmission offset extmap (`toffset`, RFC 5450) from every media section.
  void removeTOffsetExtmap() {
    const uri = 'urn:ietf:params:rtp-hdrext:toffset';
    _removeExtmapByUri(uri);
  }

  /// Removes the video orientation extmap (`urn:3gpp:video-orientation`) from every media section.
  void removeVideoOrientationExtmap() {
    const uri = 'urn:3gpp:video-orientation';
    _removeExtmapByUri(uri);
  }

  /// Removes the RTP stream ID extmap (`sdes:rtp-stream-id`) from every media section.
  void removeRtpStreamIdExtmap() {
    const uri = 'urn:ietf:params:rtp-hdrext:sdes:rtp-stream-id';
    _removeExtmapByUri(uri);
  }

  /// Removes the repaired RTP stream ID extmap (`sdes:repaired-rtp-stream-id`) from every media section.
  void removeRepairedRtpStreamIdExtmap() {
    const uri = 'urn:ietf:params:rtp-hdrext:sdes:repaired-rtp-stream-id';
    _removeExtmapByUri(uri);
  }

  /// Removes the extmap with the given [uri] from every media section, or only from [kind] if provided.
  void removeExtmapByUri(String uri, {RTPCodecKind? kind}) {
    final mediaList = data['media'] as List<dynamic>;
    for (final media in mediaList) {
      if (kind != null && media['type'] != kind.name) continue;
      if (media['ext'] is List<dynamic>) {
        media['ext'] = (media['ext'] as List<dynamic>).where((e) => e['uri'] != uri).toList();
      }
    }
  }

  void _removeExtmapByUri(String uri) => removeExtmapByUri(uri);

  /// Removes unknown rtp profiles declarations from the SDP
  /// because some of them causes Webrtc crash when setting it as remote description.
  ///
  /// For example sdp's from Linksys942 that causes crash on Webrtc 0.12.11:
  /// ```v=0
  /// o=- 74097 74097 IN IP4 1.2.3.4
  /// s=-
  /// c=IN IP4 1.2.3.4
  /// t=0 0
  /// m=audio 16442 RTP/AVP 0 8 18 101
  /// a=rtpmap:0 PCMU/8000
  /// a=rtpmap:8 PCMA/8000
  /// a=rtpmap:18 G729a/8000
  /// a=rtpmap:101 telephone-event/8000
  /// a=fmtp:101 0-15
  /// a=ptime:20
  /// a=sendrecv
  /// ```
  /// or
  /// ```v=0
  /// o=- 84645 84645 IN IP4 1.2.3.4
  /// s=-
  /// c=IN IP4 1.2.3.4
  /// t=0 0
  /// m=audio 16444 RTP/AVP 0 8 2 101
  /// a=rtpmap:0 PCMU/8000
  /// a=rtpmap:8 PCMA/8000
  /// a=rtpmap:2 G726-32/8000
  /// a=rtpmap:101 telephone-event/8000
  /// a=fmtp:101 0-15
  /// a=ptime:20
  /// a=sendrecv
  /// ```
  void removeUnknownProfiles(RTPCodecKind kind) {
    final media = _getMedia(kind);
    if (media == null) return;

    if (kind == RTPCodecKind.video) {
      final mid = media['mid'];
      final payloads = media['payloads'];
      final port = media['port'];
      final direction = media['direction'];
      if (mid == 1 || payloads == 0 || port == 0 || direction == 'inactive') {
        // Special condition for janus video stub.
        // If for example user call by video to voicemail service that does not support video, janus creates video m-line with mid=1, payloads=0, port=0 and direction=inactive;
        //
        // TODO: if it happens again maybe will be enough to check only payloads=0 and direction=inactive without checking mid and port
        return;
      }
    }

    final originalPayloads = [];
    final originalRtpMaps = [];
    final originalFmtps = [];
    final originalRtcpFbs = [];

    if (media['payloads'] is int) originalPayloads.add(media['payloads'].toString());
    if (media['payloads'] is String) originalPayloads.addAll((media['payloads'] as String).split(' '));
    if (media['rtp'] is List<dynamic>) originalRtpMaps.addAll(media['rtp'] as List<dynamic>);
    if (media['fmtp'] is List<dynamic>) originalFmtps.addAll(media['fmtp'] as List<dynamic>);
    if (media['rtcpFb'] is List<dynamic>) originalRtcpFbs.addAll(media['rtcpFb'] as List<dynamic>);

    final knownProfilePayloads = RTPCodecProfile.values
        .where((p) => p.kind == kind)
        .expand((p) => _getProfileIds(p))
        .whereType<int>()
        .map((id) => id.toString())
        .toSet();

    final modedPayloads = originalPayloads.where((p) => knownProfilePayloads.contains(p));
    final modedRtpMaps = originalRtpMaps.where((r) => knownProfilePayloads.contains(r['payload'].toString()));
    final modedFmtps = originalFmtps.where((f) => knownProfilePayloads.contains(f['payload'].toString()));
    final modedRtcpFbs = originalRtcpFbs.where((f) => knownProfilePayloads.contains(f['payload'].toString()));

    media['payloads'] = modedPayloads.join(' ');
    media['rtp'] = modedRtpMaps.toList();
    media['fmtp'] = modedFmtps.toList();
    media['rtcpFb'] = modedRtcpFbs.toList();
  }

  /// The payload of [profile] in its section: the first of [_getProfileIds],
  /// null when the section does not list the profile.
  dynamic _getProfileId(RTPCodecProfile profile) => _getProfileIds(profile).firstOrNull;

  /// Every payload of [profile] in its section, in the section's order.
  ///
  /// H264 is told apart by its `profile-level-id` (42e01f, 42e034, 640c34...),
  /// and one of them may come more than once, with another packetization mode.
  /// Any other codec is found by its rtpmap line (name, rate, channels), or by
  /// its static number when the line was left out.
  List<dynamic> _getProfileIds(RTPCodecProfile profile) {
    final media = _getMedia(profile.kind);
    if (media == null) return const [];

    final payloads = switch (media['payloads']) {
      String p => p.split(' '),
      int p => [p.toString()],
      _ => const <String>[],
    };
    final rtps = media['rtp'] is List<dynamic> ? media['rtp'] as List<dynamic> : const [];
    final fmtps = media['fmtp'] is List<dynamic> ? media['fmtp'] as List<dynamic> : const [];

    if (profile.codec == RTPCodec.h264) {
      final levelId = profile.levelId;
      if (levelId == null) return const [];
      return [
        for (final f in fmtps)
          // Hex digits are written in either case (`42E01F`).
          if (f['config'] case final String config when config.toLowerCase().contains(levelId.toLowerCase()))
            f['payload'],
      ];
    }

    final static = profile.staticPayload;
    return [
      if (static != null && payloads.contains(static.toString())) static,
      for (final r in rtps)
        // Encoding names are case-insensitive (RFC 4855): a SIP far end writes
        // `iLBC` where libwebrtc writes `ILBC`. One channel may be written out
        // or left off (`PCMU/8000/1`, RFC 4566), and a codec with a static
        // number may also ride a dynamic one.
        if (r['payload'] != static &&
            '${r['codec']}'.toLowerCase() == profile.codec.sdpKey.toLowerCase() &&
            r['rate'] == profile.rate &&
            '${r['encoding'] ?? 1}' == '${profile.channels ?? 1}')
          r['payload'],
    ];
  }

  Map<String, dynamic>? _getMedia(RTPCodecKind kind) {
    return (data['media'] as List<dynamic>).firstWhereOrNull((m) => m['type'] == kind.name);
  }

  /// Sets the bandwidth information (`AS` and `TIAS`) for the given media section.
  ///
  /// This method calculates two bandwidth values based on the provided bitrate:
  /// - `AS` (Application Specific): includes RTP overhead, calculated as `bitrate * 1.2`
  /// - `TIAS` (Transport Independent Application Specific): exact bitrate in bits per second
  ///
  /// These values help browsers and endpoints interpret media constraints more accurately,
  /// and are particularly useful to avoid excessive or insufficient resource allocation.
  ///
  /// [media] is the media section (`audio` or `video`) to update in the parsed SDP map.
  /// [bitrateKbps] is the desired bitrate in kilobits per second (kbps).
  void _setBandwidth(Map<String, dynamic> media, int bitrateKbps) {
    const rtpBitrateOverhead = 1.2;

    final as = (bitrateKbps * rtpBitrateOverhead).toStringAsFixed(0);
    final tias = (bitrateKbps * 1000).toStringAsFixed(0);

    media['bandwidth'] = [
      {'type': 'AS', 'limit': as},
      {'type': 'TIAS', 'limit': tias},
    ];
  }
}

// Example of SDPs

// asus zf9
// v=0
// o=- 4775102109986320379 2 IN IP4 127.0.0.1
// s=-
// t=0 0
// a=group:BUNDLE 0 1
// a=extmap-allow-mixed
// a=msid-semantic: WMS 7df20cb1-0140-4448-b70d-94170778b25e

// m=audio 9 UDP/TLS/RTP/SAVPF 111 63 9 102 0 8 13 110 126
// c=IN IP4 0.0.0.0
// a=rtcp:9 IN IP4 0.0.0.0
// a=ice-ufrag:ClwD
// a=ice-pwd:UX6oNMEASmmfPDsFdxPis67H
// a=ice-options:trickle renomination
// a=fingerprint:sha-256 7B:BB:DB:AA:62:63:11:14:C6:C1:BA:DC:59:52:D7:2C:E3:E5:A7:81:E1:91:96:F2:DE:5C:04:43:9A:07:A4:19
// a=setup:actpass
// a=mid:0
// a=extmap:1 urn:ietf:params:rtp-hdrext:ssrc-audio-level
// a=extmap:2 http://www.webrtc.org/experiments/rtp-hdrext/abs-send-time
// a=extmap:3 http://www.ietf.org/id/draft-holmer-rmcat-transport-wide-cc-extensions-01
// a=extmap:4 urn:ietf:params:rtp-hdrext:sdes:mid
// a=sendrecv
// a=msid:7df20cb1-0140-4448-b70d-94170778b25e dacf0c99-908a-40b5-89ad-2f95ae0ec6cc
// a=rtcp-mux
// a=rtpmap:111 opus/48000/2
// a=rtcp-fb:111 transport-cc
// a=fmtp:111 minptime=10;useinbandfec=1
// a=rtpmap:63 red/48000/2
// a=fmtp:63 111/111
// a=rtpmap:9 G722/8000
// a=rtpmap:102 ILBC/8000
// a=rtpmap:0 PCMU/8000
// a=rtpmap:8 PCMA/8000
// a=rtpmap:13 CN/8000
// a=rtpmap:110 telephone-event/48000
// a=rtpmap:126 telephone-event/8000
// a=ssrc:267717870 cname:4PfP9kNMcKDO6Vpd
// a=ssrc:267717870 msid:7df20cb1-0140-4448-b70d-94170778b25e dacf0c99-908a-40b5-89ad-2f95ae0ec6cc

// m=video 9 UDP/TLS/RTP/SAVPF 127 103 104 105 96 97 39 40 98 99 106 107 108
// c=IN IP4 0.0.0.0
// a=rtcp:9 IN IP4 0.0.0.0
// a=ice-ufrag:ClwD
// a=ice-pwd:UX6oNMEASmmfPDsFdxPis67H
// a=ice-options:trickle renomination
// a=fingerprint:sha-256 7B:BB:DB:AA:62:63:11:14:C6:C1:BA:DC:59:52:D7:2C:E3:E5:A7:81:E1:91:96:F2:DE:5C:04:43:9A:07:A4:19
// a=setup:actpass
// a=mid:1
// a=extmap:14 urn:ietf:params:rtp-hdrext:toffset
// a=extmap:2 http://www.webrtc.org/experiments/rtp-hdrext/abs-send-time
// a=extmap:13 urn:3gpp:video-orientation
// a=extmap:3 http://www.ietf.org/id/draft-holmer-rmcat-transport-wide-cc-extensions-01
// a=extmap:5 http://www.webrtc.org/experiments/rtp-hdrext/playout-delay
// a=extmap:6 http://www.webrtc.org/experiments/rtp-hdrext/video-content-type
// a=extmap:7 http://www.webrtc.org/experiments/rtp-hdrext/video-timing
// a=extmap:8 http://www.webrtc.org/experiments/rtp-hdrext/color-space
// a=extmap:4 urn:ietf:params:rtp-hdrext:sdes:mid
// a=extmap:10 urn:ietf:params:rtp-hdrext:sdes:rtp-stream-id
// a=extmap:11 urn:ietf:params:rtp-hdrext:sdes:repaired-rtp-stream-id
// a=sendrecv
// a=msid:7df20cb1-0140-4448-b70d-94170778b25e b7718f62-5f8b-452b-a335-768283ca4e53
// a=rtcp-mux
// a=rtcp-rsize
// a=rtpmap:127 H264/90000
// a=rtcp-fb:127 goog-remb
// a=rtcp-fb:127 transport-cc
// a=rtcp-fb:127 ccm fir
// a=rtcp-fb:127 nack
// a=rtcp-fb:127 nack pli
// a=fmtp:127 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f
// a=rtpmap:103 rtx/90000
// a=fmtp:103 apt=127
// a=rtpmap:104 H265/90000
// a=rtcp-fb:104 goog-remb
// a=rtcp-fb:104 transport-cc
// a=rtcp-fb:104 ccm fir
// a=rtcp-fb:104 nack
// a=rtcp-fb:104 nack pli
// a=rtpmap:105 rtx/90000
// a=fmtp:105 apt=104
// a=rtpmap:96 VP8/90000
// a=rtcp-fb:96 goog-remb
// a=rtcp-fb:96 transport-cc
// a=rtcp-fb:96 ccm fir
// a=rtcp-fb:96 nack
// a=rtcp-fb:96 nack pli
// a=rtpmap:97 rtx/90000
// a=fmtp:97 apt=96
// a=rtpmap:39 AV1/90000
// a=rtcp-fb:39 goog-remb
// a=rtcp-fb:39 transport-cc
// a=rtcp-fb:39 ccm fir
// a=rtcp-fb:39 nack
// a=rtcp-fb:39 nack pli
// a=fmtp:39 level-idx=5;profile=0;tier=0
// a=rtpmap:40 rtx/90000
// a=fmtp:40 apt=39
// a=rtpmap:98 VP9/90000
// a=rtcp-fb:98 goog-remb
// a=rtcp-fb:98 transport-cc
// a=rtcp-fb:98 ccm fir
// a=rtcp-fb:98 nack
// a=rtcp-fb:98 nack pli
// a=fmtp:98 profile-id=0
// a=rtpmap:99 rtx/90000
// a=fmtp:99 apt=98
// a=rtpmap:106 red/90000
// a=rtpmap:107 rtx/90000
// a=fmtp:107 apt=106
// a=rtpmap:108 ulpfec/90000
// a=ssrc-group:FID 3418222294 3058890331
// a=ssrc:3418222294 cname:4PfP9kNMcKDO6Vpd
// a=ssrc:3418222294 msid:7df20cb1-0140-4448-b70d-94170778b25e b7718f62-5f8b-452b-a335-768283ca4e53
// a=ssrc:3058890331 cname:4PfP9kNMcKDO6Vpd
// a=ssrc:3058890331 msid:7df20cb1-0140-4448-b70d-94170778b25e b7718f62-5f8b-452b-a335-768283ca4e53

// iphone xs
// v=0
// o=- 1320896438136481616 2 IN IP4 127.0.0.1
// s=-
// t=0 0
// a=group:BUNDLE 0 1
// a=extmap-allow-mixed
// a=msid-semantic: WMS 69F8EBC5-1F6C-43BE-8B5A-0FF484EF8EF0

// m=audio 9 UDP/TLS/RTP/SAVPF 111 63 9 102 0 8 13 110 126
// c=IN IP4 0.0.0.0
// a=rtcp:9 IN IP4 0.0.0.0
// a=ice-ufrag:TgQB
// a=ice-pwd:IzDF9OcdTBYkwzceskR7C826
// a=ice-options:trickle renomination
// a=fingerprint:sha-256 B5:E0:BA:C9:88:23:87:DB:C8:C9:7B:56:25:8D:05:C3:5F:D1:32:F1:2D:F0:95:C1:AC:F8:57:DE:8E:1C:62:C4
// a=setup:actpass
// a=mid:0
// a=extmap:1 urn:ietf:params:rtp-hdrext:ssrc-audio-level
// a=extmap:2 http://www.webrtc.org/experiments/rtp-hdrext/abs-send-time
// a=extmap:3 http://www.ietf.org/id/draft-holmer-rmcat-transport-wide-cc-extensions-01
// a=extmap:4 urn:ietf:params:rtp-hdrext:sdes:mid
// a=sendrecv
// a=msid:69F8EBC5-1F6C-43BE-8B5A-0FF484EF8EF0 20585180-107B-4A5B-94DA-764DB3C012E2
// a=rtcp-mux
// a=rtpmap:111 opus/48000/2
// a=rtcp-fb:111 transport-cc
// a=fmtp:111 minptime=10;useinbandfec=1
// a=rtpmap:63 red/48000/2
// a=fmtp:63 111/111
// a=rtpmap:9 G722/8000
// a=rtpmap:102 ILBC/8000
// a=rtpmap:0 PCMU/8000
// a=rtpmap:8 PCMA/8000
// a=rtpmap:13 CN/8000
// a=rtpmap:110 telephone-event/48000
// a=rtpmap:126 telephone-event/8000
// a=ssrc:1404469274 cname:JRFjO02mxcKWkaF9
// a=ssrc:1404469274 msid:69F8EBC5-1F6C-43BE-8B5A-0FF484EF8EF0 20585180-107B-4A5B-94DA-764DB3C012E2

// m=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99 100 101 127 103 35 36 104 105 106
// c=IN IP4 0.0.0.0
// a=rtcp:9 IN IP4 0.0.0.0
// a=ice-ufrag:TgQB
// a=ice-pwd:IzDF9OcdTBYkwzceskR7C826
// a=ice-options:trickle renomination
// a=fingerprint:sha-256 B5:E0:BA:C9:88:23:87:DB:C8:C9:7B:56:25:8D:05:C3:5F:D1:32:F1:2D:F0:95:C1:AC:F8:57:DE:8E:1C:62:C4
// a=setup:actpass
// a=mid:1
// a=extmap:14 urn:ietf:params:rtp-hdrext:toffset
// a=extmap:2 http://www.webrtc.org/experiments/rtp-hdrext/abs-send-time
// a=extmap:13 urn:3gpp:video-orientation
// a=extmap:3 http://www.ietf.org/id/draft-holmer-rmcat-transport-wide-cc-extensions-01
// a=extmap:5 http://www.webrtc.org/experiments/rtp-hdrext/playout-delay
// a=extmap:6 http://www.webrtc.org/experiments/rtp-hdrext/video-content-type
// a=extmap:7 http://www.webrtc.org/experiments/rtp-hdrext/video-timing
// a=extmap:8 http://www.webrtc.org/experiments/rtp-hdrext/color-space
// a=extmap:4 urn:ietf:params:rtp-hdrext:sdes:mid
// a=extmap:10 urn:ietf:params:rtp-hdrext:sdes:rtp-stream-id
// a=extmap:11 urn:ietf:params:rtp-hdrext:sdes:repaired-rtp-stream-id
// a=sendrecv
// a=msid:69F8EBC5-1F6C-43BE-8B5A-0FF484EF8EF0 756C2FD9-48CB-4B62-B81E-72846683A435
// a=rtcp-mux
// a=rtcp-rsize
// a=rtpmap:96 H264/90000
// a=rtcp-fb:96 goog-remb
// a=rtcp-fb:96 transport-cc
// a=rtcp-fb:96 ccm fir
// a=rtcp-fb:96 nack
// a=rtcp-fb:96 nack pli
// a=fmtp:96 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=640c34
// a=rtpmap:97 rtx/90000
// a=fmtp:97 apt=96
// a=rtpmap:98 H264/90000
// a=rtcp-fb:98 goog-remb
// a=rtcp-fb:98 transport-cc
// a=rtcp-fb:98 ccm fir
// a=rtcp-fb:98 nack
// a=rtcp-fb:98 nack pli
// a=fmtp:98 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e034
// a=rtpmap:99 rtx/90000
// a=fmtp:99 apt=98
// a=rtpmap:100 VP8/90000
// a=rtcp-fb:100 goog-remb
// a=rtcp-fb:100 transport-cc
// a=rtcp-fb:100 ccm fir
// a=rtcp-fb:100 nack
// a=rtcp-fb:100 nack pli
// a=rtpmap:101 rtx/90000
// a=fmtp:101 apt=100
// a=rtpmap:127 VP9/90000
// a=rtcp-fb:127 goog-remb
// a=rtcp-fb:127 transport-cc
// a=rtcp-fb:127 ccm fir
// a=rtcp-fb:127 nack
// a=rtcp-fb:127 nack pli
// a=rtpmap:103 rtx/90000
// a=fmtp:103 apt=127
// a=rtpmap:35 AV1/90000
// a=rtcp-fb:35 goog-remb
// a=rtcp-fb:35 transport-cc
// a=rtcp-fb:35 ccm fir
// a=rtcp-fb:35 nack
// a=rtcp-fb:35 nack pli
// a=rtpmap:36 rtx/90000
// a=fmtp:36 apt=35
// a=rtpmap:104 red/90000
// a=rtpmap:105 rtx/90000
// a=fmtp:105 apt=104
// a=rtpmap:106 ulpfec/90000
// a=ssrc-group:FID 3914854143 3851073852
// a=ssrc:3914854143 cname:JRFjO02mxcKWkaF9
// a=ssrc:3914854143 msid:69F8EBC5-1F6C-43BE-8B5A-0FF484EF8EF0 756C2FD9-48CB-4B62-B81E-72846683A435
// a=ssrc:3851073852 cname:JRFjO02mxcKWkaF9
// a=ssrc:3851073852 msid:69F8EBC5-1F6C-43BE-8B5A-0FF484EF8EF0 756C2FD9-48CB-4B62-B81E-72846683A435
