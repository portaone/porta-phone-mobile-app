import 'package:signaling/signaling.dart';

/// Which participants' video this client cannot show because it cannot decode
/// it, kept by `ConferenceVideoSession` beside its subscriber connection.
///
/// The room never transcodes: each stream goes to the subscribers in the
/// format its publisher sent. A stream in a format this phone cannot decode is
/// declined in the answer (`m=video 0`), and the tile of its participant would
/// stay black with nothing to say why. Two ways tell it:
///
/// - the subscriber's own answer declines some streams: those participants;
/// - the room refused the whole answer (`subscription_rejected`, every stream
///   declined): everyone whose video that subscription carried, while they
///   still publish and until the next offer is answered. Somebody who starts
///   publishing after it is not among them: the room lists him before it
///   offers his video.
class UndecodableVideo {
  /// The `mid`s the last answer declined.
  Set<String> _declined = const {};

  /// The participants of the subscription the room refused as a whole;
  /// `null` while it refused none.
  Set<int>? _rejected;

  /// The subscriber answered [offerSdp] with [answerSdp]: what it declined
  /// replaces what was known, and a refusal of the whole is over.
  void answered({required String? offerSdp, required String? answerSdp}) {
    _declined = offerSdp == null || answerSdp == null ? const {} : declinedMids(offer: offerSdp, answer: answerSdp);
    _rejected = null;
  }

  /// Whether the last answer declined the section [mid]: its stream carries no picture, and a
  /// renderer of it would stay black.
  bool declines(String mid) => _declined.contains(mid);

  /// The room refused the subscriber's answer as a whole; [feeds] are the
  /// participants whose video that subscription carried.
  void rejected(Set<int> feeds) => _rejected = feeds;

  /// The subscription is gone: nothing is known of the next one.
  void clear() {
    _declined = const {};
    _rejected = null;
  }

  /// The feeds whose video cannot be shown, out of the room's last list:
  /// [streams] is what the subscription carries, [publishers] everyone who
  /// sends video.
  Set<int> feeds({required List<ConferenceVideoStream> streams, required List<ConferenceVideoPublisher> publishers}) {
    final rejected = _rejected;
    if (rejected != null) {
      return {
        for (final publisher in publishers)
          if (rejected.contains(publisher.feed)) publisher.feed,
      };
    }
    if (_declined.isEmpty) return const {};
    return {
      for (final stream in streams)
        if (_declined.contains(stream.mid)) stream.feed,
    };
  }

  /// The `mid`s of the video sections [answer] declines (port 0 on its
  /// `m=video` line) that [offer] did offer: a section the room itself took
  /// out - a stream gone from the subscription - is declined on both sides
  /// and says nothing of decoding. A section without a `mid` is named by its
  /// index.
  static Set<String> declinedMids({required String offer, required String answer}) {
    final offered = _videoSections(offer);
    return {
      for (final MapEntry(key: mid, value: refused) in _videoSections(answer).entries)
        if (refused && offered[mid] == false) mid,
    };
  }

  /// Each video section of [sdp] by its `mid`, with whether its port is 0.
  static Map<String, bool> _videoSections(String sdp) {
    final sections = <String, bool>{};
    var index = -1;
    String? mid;
    var video = false;
    var refused = false;
    void close() {
      if (index >= 0 && video) sections[mid ?? '$index'] = refused;
    }

    for (final line in sdp.split(RegExp(r'\r?\n'))) {
      if (line.startsWith('m=')) {
        close();
        index++;
        mid = null;
        final parts = line.substring(2).split(' ');
        video = parts.first == 'video';
        refused = parts.length > 1 && parts[1] == '0';
      } else if (line.startsWith('a=mid:') && index >= 0) {
        mid = line.substring('a=mid:'.length).trim();
      }
    }
    close();
    return sections;
  }
}
