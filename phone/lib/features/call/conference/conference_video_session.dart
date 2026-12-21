import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:logging/logging.dart';

import 'package:signaling/signaling.dart';

import 'package:webtrit_phone/extensions/rtc_peer_connection_extension.dart';
import 'package:webtrit_phone/features/call/models/conference_request_result.dart';
import 'package:webtrit_phone/features/call/utils/camera_screen_swap.dart';
import 'package:webtrit_phone/features/call/utils/peer_connection_factory.dart';
import 'package:webtrit_phone/features/call/utils/user_media_builder.dart';
import 'package:webtrit_phone/utils/serial_queue.dart';

import 'room_video_codecs.dart';
import 'undecodable_video.dart';

final _logger = Logger('ConferenceVideoSession');

/// Sends one conference video request and says what became of it: the
/// owner's signalling, so that this class never touches the socket.
typedef ConferenceVideoSend = Future<ConferenceRequestResult> Function(Request request);

/// Told whenever the video this client receives changes: a stream arrived or
/// went, or the room said which participant a stream belongs to or who
/// presents. [presenter] is the room's word for whoever shares a screen, the
/// latest of them when several do; `null` while nobody does.
typedef ConferenceVideoFeedsChanged = void Function(List<ConferenceVideoFeed> feeds, int? presenter);

/// One video stream of one participant, as this client receives it.
class ConferenceVideoFeed {
  const ConferenceVideoFeed({required this.feed, required this.kind, required this.stream, required this.trackId});

  /// The participant, as `conference_video_updated` numbers them: the host is
  /// 1, the far end of the host's line N is N + 2.
  final int feed;

  /// A camera or a shared screen.
  final ConferenceVideoKind kind;

  /// The stream the feed arrived in.
  final MediaStream stream;

  /// The feed's own track in [stream]: what a renderer shows. The room may
  /// give every track of the subscription the same stream id.
  final String trackId;
}

/// One participant of the room as `conference_video_updated` lists them, whether
/// they send video or not. An invited client knows the others by nothing else:
/// it has no call with anybody but the host.
@immutable
class RoomVideoParticipant {
  const RoomVideoParticipant({required this.feed, this.name, this.number, this.host = false, this.muted = false});

  /// The participant's feed: the host is 1, the far end of the host's line N
  /// is N + 2.
  final int feed;

  /// The name the room gives; `null` where it gives none.
  final String? name;

  /// The participant's number as the room gives it, to find them among this
  /// client's contacts; `null` where it gives none.
  final String? number;

  /// Whether the participant holds the room.
  final bool host;

  /// Whether the host muted the participant for everyone.
  final bool muted;

  @override
  bool operator ==(Object other) =>
      other is RoomVideoParticipant &&
      other.feed == feed &&
      other.name == name &&
      other.number == number &&
      other.host == host &&
      other.muted == muted;

  @override
  int get hashCode => Object.hash(feed, name, number, host, muted);

  @override
  String toString() => 'RoomVideoParticipant($feed, $name${host ? ', host' : ''}${muted ? ', muted' : ''})';
}

/// What became of one publication of the camera or of the shared screen.
sealed class PublicationOutcome {
  const PublicationOutcome();

  /// Whether Core took it.
  bool get published => false;
}

/// Core took the publication.
final class PublicationMade extends PublicationOutcome {
  const PublicationMade();

  @override
  bool get published => true;
}

/// What was to be published, or the connection for it, could not be opened:
/// no permission, another app holds the camera, the screen did not go on the
/// line, or the connection failed. The publication is given up.
final class PublicationNotOpened extends PublicationOutcome {
  const PublicationNotOpened();
}

/// The room refused the publication for [reason] (protocol section 10).
final class PublicationRefused extends PublicationOutcome {
  const PublicationRefused(this.reason);

  /// The room's reason, as it sent it.
  final String? reason;
}

/// The publication was not made for any other reason: not wanted any more,
/// unanswered, or not sent while the session was down.
final class PublicationNotMade extends PublicationOutcome {
  const PublicationNotMade();
}

/// One participant's video in a conference: the two video-only peer
/// connections next to the mixer's audio one (protocol section 18).
///
/// - The **subscriber** receives everyone else's video. The room offers,
///   through Core; this class answers. Every offer is answered on the same
///   connection, except the first one after a subscribe and one that comes
///   while the connection is spent - Core sends that one unasked after Janus
///   hung the subscriber up, for a new connection.
/// - The **publisher** sends this client's camera, or the screen it shares in
///   the camera's place. This class offers, Core answers; the first publish
///   joins the room, a later one renegotiates the same publication (an ICE
///   restart, the screen put on or taken off). It carries no audio: audio
///   stays in the mixer.
///
/// The screen goes out on the camera's own line while it is shared, named
/// `screen` for Core (protocol `descriptions`): the room then calls this
/// client its presenter, and the SIP phones of the room get the screen. The
/// camera is let go for that time, as in a call, and comes back after it when
/// it is still wanted. The screen's stream belongs to the owner, which
/// captured it; this class only sends it.
///
/// It knows the protocol and nothing of the bloc: requests go out through
/// [send], and the owner hands in the events that concern it. Candidates a
/// connection gathers before Core has acknowledged the request that made it
/// would be refused with `no_peer_connection`, so they wait for the
/// acknowledgement here.
///
/// Every operation runs on one queue, one at a time, as in
/// [ConferencePeerConnection]: opening a connection takes several awaits, and
/// a teardown arriving in between must find it to close it.
class ConferenceVideoSession {
  ConferenceVideoSession({
    required PeerConnectionFactory factory,
    required UserMediaBuilder userMediaBuilder,
    required ConferenceVideoSend send,
    required this.onFeedsChanged,
    this.callsWantCamera,
    this.callsFrontCamera,
    this.onScreenLost,
    // Told the feeds to show as speaking whenever they change: the room's
    // `talking` list as it comes.
    void Function(Set<int> speaking)? onSpeakingChanged,
    this.onPublisherLimit,
    this.retryDelay = const Duration(seconds: 2),
  }) : _factory = factory,
       _userMediaBuilder = userMediaBuilder,
       _send = send,
       _onSpeakingChanged = onSpeakingChanged ?? ((_) {});

  final PeerConnectionFactory _factory;
  final UserMediaBuilder _userMediaBuilder;
  final ConferenceVideoSend _send;
  final ConferenceVideoFeedsChanged onFeedsChanged;

  /// Whether the calls that share the camera track want it on, asked when
  /// the room lets the track go: they may have changed their mind while the
  /// room held it. Without it the track goes back as the room found it.
  final bool Function()? callsWantCamera;

  /// Which camera the calls that share the camera track show - the front one when `true`;
  /// `null` when none says. Asked when the camera opens again after a shared screen: the
  /// room's track was let go then, and a camera opened without a facing is the platform's
  /// default one - the rear camera on an iPhone.
  final bool? Function()? callsFrontCamera;

  /// The room would not take the shared screen, or let it go for good: the
  /// owner's share has nowhere to go. Not said when the owner stopped it or
  /// left the video.
  final void Function()? onScreenLost;

  /// The room has no place for one more publication (`code` 432): it takes
  /// as many publishers as it was made for and no more. [limit] is that
  /// number when the room's reason names it. Said before the publication is
  /// given up, so that the owner can turn the camera off first.
  final void Function(int? limit)? onPublisherLimit;

  /// How long a request the room could not take yet (`attach_failed`) waits
  /// before it is asked again.
  final Duration retryDelay;

  final SerialQueue _operations = SerialQueue();

  final _Side _subscriber = _Side(ConferenceVideoPc.subscriber);
  final _Side _publisher = _Side(ConferenceVideoPc.publisher);

  /// The camera stream the publisher sends; it also holds a reference to the
  /// shared microphone, given back with it.
  MediaStream? _camera;

  /// Whether the shared camera track was on before the room took it, so that
  /// a call that had it off gets it back off.
  bool _cameraWasEnabled = true;

  /// Whether this client means to publish its camera, kept across a failed or
  /// restarted publisher so that it can be put back. Kept while the screen is
  /// shared, too: the camera comes back after it.
  bool _publishing = false;

  /// The screen this client shares in the camera's place; `null` while it
  /// shares none. Owned by whoever captured it, never released here.
  MediaStream? _screen;

  /// The publisher's one video sender, which carries the camera or the screen.
  RTCRtpSender? _sender;

  /// Which camera the owner asked for, kept for a publication made again.
  bool? _frontCamera;

  /// How many times in a row the room let a connection go - refused it,
  /// failed it, or could not take it yet; reset by an answer. One retry each,
  /// then the owner is left without that connection.
  int _publisherFailures = 0;
  int _subscriberFailures = 0;
  static const _retries = 1;

  /// Retries waiting for [retryDelay]; cancelled when the video is left.
  final Set<Timer> _pendingRetries = {};

  /// The session id of the subscriber's remote description (the `o=` line):
  /// a new one is a new subscription, for a new connection - unless its
  /// version goes on from the last ([_subscriberVersion]), as Janus's update does.
  String? _subscriberSession;

  /// The version (`o=` line) of the subscriber's last offer.
  int? _subscriberVersion;

  /// Remote tracks by the `mid` of their m-line on the subscriber connection.
  final Map<String, MediaStream> _streamsByMid = {};

  /// The video track received on each mid, beside its stream.
  final Map<String, String> _tracksByMid = {};

  /// What the room last said each `mid` carries.
  List<ConferenceVideoStream> _roomStreams = const [];

  /// The room's presenter as it last said; see [ConferenceVideoFeedsChanged].
  int? _presenter;

  /// Everyone who publishes as the room last said: of those whose video a
  /// refused subscription carried, who still sends it.
  List<ConferenceVideoPublisher> _publishers = const [];

  /// What the subscriber declined for want of a decoder.
  final UndecodableVideo _undecodable = UndecodableVideo();

  /// The participants whose video this client receives but cannot decode, by
  /// feed, for the screens to say so. Told with every [onFeedsChanged].
  Set<int> get undecodableFeeds => _undecodable.feeds(streams: _roomStreams, publishers: _publishers);

  /// Everyone else in the room as it last listed them, in its order (the host
  /// first); empty before its first list and once the video is left.
  List<RoomVideoParticipant> get participants => _participants;
  List<RoomVideoParticipant> _participants = const [];

  /// This client's own feed in the room as it last said; `null` before its
  /// first list and once the video is left.
  int? get self => _self;
  int? _self;

  final void Function(Set<int> speaking) _onSpeakingChanged;

  /// The feeds last told as speaking; empty while nobody is.
  Set<int> _speaking = const {};

  /// The camera stream being published, for the owner's own tile; `null`
  /// while the screen is shared in its place.
  MediaStream? get camera => _camera;

  /// The camera track being published; the same track a video call of this
  /// client sends, since the camera is opened once and shared.
  MediaStreamTrack? get cameraTrack => _camera?.getVideoTracks().firstOrNull;

  /// Switches the published camera between the front and the rear, on the
  /// same publication. Returns whether the front one is in use now, `null`
  /// when nothing is published. The track is shared with the calls that send
  /// video, so their camera switches with it.
  Future<bool?> switchCamera() {
    return _operations.run(() async {
      final track = cameraTrack;
      if (track == null) return null;
      final front = await Helper.switchCamera(track);
      _frontCamera = front;
      return front;
    });
  }

  /// Whether the camera is published or on its way to it.
  bool get isPublishing => _publishing;

  /// Whether the screen is shared, or on its way to the room.
  bool get isSharingScreen => _screen != null;

  /// Whether anything is published or on its way: the camera or the screen.
  bool get _wantsPublisher => _publishing || _screen != null;

  /// Whether a subscription is up or asked for. Set and cleared as the owner
  /// asks, ahead of the queue, so that what is asked next sees it.
  bool get isSubscribed => _subscriber.requested;

  /// Asks the room for everyone else's video, from scratch: the subscriber
  /// connection there is is closed first, and the next offer gets a new one.
  /// Returns whether Core took the request.
  Future<bool> subscribe() {
    _subscriber.requested = true;
    _subscriberFailures = 0;
    return _operations.run(_subscribe);
  }

  Future<bool> _subscribe() async {
    if (!_subscriber.requested) return false;
    await _closeSide(_subscriber);
    var result = await _send(ConferenceVideoSubscribeRequest(transaction: _transaction()));
    if (result.outcome == ConferenceRequestOutcome.unanswered) {
      // It may have been taken; a subscribe remakes the subscription from
      // scratch (protocol section 18.2), so asking again is safe either way.
      result = await _send(ConferenceVideoSubscribeRequest(transaction: _transaction()));
    }
    switch (result.outcome) {
      case ConferenceRequestOutcome.taken:
        _acknowledge(_subscriber);
        return true;
      case ConferenceRequestOutcome.unanswered:
      case ConferenceRequestOutcome.notSent:
        // Still wanted: an offer that comes is answered, and a reconnect of
        // the session asks again.
        _logger.warning('subscribe: ${result.outcome.name}, kept for the next offer or reconnect');
        return false;
      case ConferenceRequestOutcome.refused:
        _onSubscriberRefused(result.reason);
        return false;
    }
  }

  /// Answers a `conference_video_offer` on the subscriber connection.
  Future<void> handleOffer(Map<String, dynamic> jsep) {
    return _operations.run(() async {
      if (!_subscriber.requested) {
        // An offer nobody asked for since the session was left: answering it
        // would rejoin the room's video behind the owner's back.
        _logger.info('handleOffer: not subscribed, ignored');
        return;
      }
      final sdp = jsep['sdp'] as String?;
      final session = _sdpSession(sdp);
      final version = _sdpVersion(sdp);
      var peerConnection = _subscriber.peerConnection;
      // A new subscription - the one Core offers unasked after Janus hung the
      // subscriber up - comes with a new session id, and its connection state
      // tells only later. Janus gives the update of a subscription (a
      // publisher added to the room) a new session id too, but the next
      // version: that one is answered on the same connection, as a new one
      // starts over.
      final lastVersion = _subscriberVersion;
      final renegotiation = version != null && lastVersion != null && version > lastVersion;
      final newSubscription =
          session != null && _subscriberSession != null && session != _subscriberSession && !renegotiation;
      _logger.info(
        'handleOffer: session $session version $version '
        '(${newSubscription ? 'a new subscription' : 'on the same connection'})',
      );
      // The offer of a restart this client asked for is answered on the same
      // connection even if its ICE has failed: the restart is the remedy.
      final restartOffer =
          _subscriber.restarting &&
          !newSubscription &&
          peerConnection != null &&
          peerConnection.connectionState != RTCPeerConnectionState.RTCPeerConnectionStateClosed;
      _subscriber.restarting = false;
      if (peerConnection == null || newSubscription || !(restartOffer || peerConnection.isUsable)) {
        // Candidates that came with no connection at all are this offer's,
        // ahead of it; those of a spent connection went with it.
        final ahead = peerConnection == null ? List.of(_subscriber.pendingRemote) : const <RTCIceCandidate>[];
        if (peerConnection != null) {
          // The streams of a new subscription are numbered anew; what the
          // room said of the old ones does not name them. Core sends the new
          // list right after its offer.
          _roomStreams = const [];
        }
        await _closeSide(_subscriber);
        _subscriber.pendingRemote.addAll(ahead);
        peerConnection = await _openSubscriber();
      }
      await peerConnection.setRemoteDescription(RTCSessionDescription(sdp, jsep['type'] as String?));
      _subscriber.remoteDescribed = true;
      _subscriberSession = session;
      _subscriberVersion = version;
      await _feedRemoteCandidates(_subscriber);
      final answer = await peerConnection.createAnswer({});
      await peerConnection.setLocalDescription(answer);
      _undecodable.answered(offerSdp: sdp, answerSdp: answer.sdp);
      _reportFeeds();
      final result = await _send(
        ConferenceVideoAnswerRequest(transaction: _transaction(), jsep: answer.toMap(), offerSession: session),
      );
      switch (result.outcome) {
        case ConferenceRequestOutcome.taken:
        case ConferenceRequestOutcome.unanswered:
          // The answer is what makes Core's connection; candidates gathered
          // before it may go now. One that went unanswered may have been
          // taken: the candidates go all the same, refused at worst, rather
          // than wait for an acknowledgement that will not come.
          _acknowledge(_subscriber);
          if (_subscriber.trickleRefused) _resendCandidates(_subscriber);
        case ConferenceRequestOutcome.refused:
          _onSubscriberRefused(result.reason);
        case ConferenceRequestOutcome.notSent:
          _logger.warning('handleOffer: the answer was not sent');
      }
    });
  }

  /// Asks the room for an ICE restart of the subscriber connection; the offer
  /// that follows is answered on the same connection.
  Future<bool> restartSubscriber() {
    return _operations.run(() async {
      if (!_subscriber.requested) return false;
      final result = await _send(ConferenceVideoRestartRequest(transaction: _transaction()));
      if (result.outcome == ConferenceRequestOutcome.refused) _onSubscriberRefused(result.reason);
      if (result.outcome != ConferenceRequestOutcome.taken) return false;
      // The candidates of the new ICE generation wait: the room's for the
      // restart's offer, this client's for its answer to be taken.
      _subscriber.newIceGeneration();
      _subscriber.restarting = true;
      return true;
    });
  }

  /// What a refusal of a subscriber request means (protocol section 10):
  /// `not_subscribed` asks for the subscription again, `attach_failed` asks
  /// again a little later, anything else ends it. Runs on the queue.
  void _onSubscriberRefused(String? reason) {
    _logger.warning('the subscriber request was refused ($reason)');
    if (!_subscriber.requested) return;
    if (_isRetryable(reason) && ++_subscriberFailures <= _retries) {
      if (reason == 'not_subscribed') {
        _inBackground(_subscribe);
      } else {
        _retryLater(_subscribe);
      }
      return;
    }
    _subscriber.requested = false;
    _inBackground(() => _closeSide(_subscriber));
  }

  /// Publishes the camera ([frontCamera] picks which one). Says what became
  /// of the publication - each call its own, whatever else is asked
  /// meanwhile; the answer comes later as [handlePublisherAnswer]. Asked
  /// while already publishing, it renegotiates the same publication
  /// (protocol section 18.3).
  Future<PublicationOutcome> publish({bool? frontCamera}) {
    _publishing = true;
    _publisherFailures = 0;
    if (frontCamera != null) _frontCamera = frontCamera;
    return _operations.run(_publish);
  }

  Future<PublicationOutcome> _publish() async {
    if (!_publishing) return const PublicationNotMade();
    // The screen holds the line: the camera is wanted, and comes back with
    // [stopScreen].
    if (_screen != null) return const PublicationNotMade();
    final existing = _publisher.peerConnection;
    if (existing != null && existing.isUsable) return _offer(existing, iceRestart: false, firstOffer: false);
    if (existing != null) {
      // A spent connection Core still holds a publication for: let go of
      // first, so that the room does not report it as a failure of the next.
      await _send(ConferenceVideoUnpublishRequest(transaction: _transaction()));
    }
    await _closeSide(_publisher);
    final RTCPeerConnection peerConnection;
    try {
      peerConnection = await _openPublisher(frontCamera: _frontCamera);
    } catch (e) {
      _logger.warning('publish: the camera or the connection could not be opened', e);
      _publishing = false;
      return const PublicationNotOpened();
    }
    return _offer(peerConnection, iceRestart: false, firstOffer: true);
  }

  /// Restarts ICE on the publisher connection: a new offer through a new
  /// `conference_video_publish`, the same publication.
  Future<PublicationOutcome> restartPublisher() => _operations.run(_restartPublisher);

  Future<PublicationOutcome> _restartPublisher() async {
    final peerConnection = _publisher.peerConnection;
    if (!_wantsPublisher || peerConnection == null) return const PublicationNotMade();
    return _offer(peerConnection, iceRestart: true, firstOffer: false);
  }

  Future<PublicationOutcome> _offer(
    RTCPeerConnection peerConnection, {
    required bool iceRestart,
    required bool firstOffer,
  }) async {
    // The candidates of a new ICE generation wait: Core's for its answer,
    // this client's for the publish that carries the new credentials.
    if (iceRestart) _publisher.newIceGeneration();
    final RTCSessionDescription offer;
    final List<ConferenceVideoDescription> descriptions;
    try {
      // A restart is asked of the connection itself: flutter_webrtc on Android
      // ignores an `iceRestart` offer constraint, and the offer then kept the
      // old ICE credentials - Janus took it as a plain renegotiation and the
      // publication stayed without media after a network change.
      if (iceRestart) await peerConnection.restartIce();
      final made = await peerConnection.createOffer({});
      // H.264 the room's other phones can take: see room_video_codecs.dart.
      offer = RTCSessionDescription(made.sdp == null ? null : withBaselineH264Only(made.sdp!), made.type);
      await peerConnection.setLocalDescription(offer);
      _publisher.offerPending = true;
      descriptions = await _descriptions(peerConnection);
    } catch (e) {
      _logger.warning('publish: the offer could not be made', e);
      if (firstOffer) {
        _giveUpPublication();
        await _closeSide(_publisher);
      }
      return const PublicationNotMade();
    }
    ConferenceVideoPublishRequest request() =>
        ConferenceVideoPublishRequest(transaction: _transaction(), jsep: offer.toMap(), descriptions: descriptions);
    var result = await _send(request());
    if (result.outcome == ConferenceRequestOutcome.unanswered) {
      // It may have been taken; the same offer again either makes the
      // publication or renegotiates it with nothing changed.
      result = await _send(request());
    }
    switch (result.outcome) {
      case ConferenceRequestOutcome.taken:
        _acknowledge(_publisher);
        return const PublicationMade();
      case ConferenceRequestOutcome.unanswered:
        _logger.warning('publish: unanswered twice');
        if (firstOffer) {
          // Core may hold a publication this client no longer backs: undone
          // first, so that it is not left behind.
          await _send(ConferenceVideoUnpublishRequest(transaction: _transaction()));
          _giveUpPublication();
          await _closeSide(_publisher);
        }
        return const PublicationNotMade();
      case ConferenceRequestOutcome.notSent:
        // The session went: still wanted, made again on reconnect.
        _logger.warning('publish: not sent, kept for the reconnect');
        if (firstOffer) await _closeSide(_publisher);
        return const PublicationNotMade();
      case ConferenceRequestOutcome.refused:
        // The reason decides, for a first publication and for one being
        // renegotiated alike: the room has no place for the connection.
        _logger.warning('publish: refused (${result.reason})');
        await _closeSide(_publisher);
        _onPublisherRefused(result.reason);
        return PublicationRefused(result.reason);
    }
  }

  /// What a refusal of the publication means (protocol section 10):
  /// `attach_failed` publishes again a little later, anything else leaves the
  /// camera unpublished. Runs on the queue, the publisher already closed.
  void _onPublisherRefused(String? reason) {
    if (!_wantsPublisher) return;
    if (_isRetryable(reason) && ++_publisherFailures <= _retries) {
      _retryLater(_publishWanted);
      return;
    }
    _giveUpPublication();
  }

  /// Publishes what is wanted now, from a new connection or on the one there
  /// is: the screen while it is shared, else the camera.
  Future<PublicationOutcome> _publishWanted() => _screen != null ? _shareScreen() : _publish();

  /// The room will not take the publication. A shared screen that is given
  /// up is said to the owner, whose share it was, and the camera stays wanted
  /// as it was: the owner puts it back ([publish]) when the person still wants
  /// it. A camera given up is not wanted any more.
  void _giveUpPublication() {
    if (_screen == null) {
      _publishing = false;
      return;
    }
    _screen = null;
    onScreenLost?.call();
  }

  /// Applies a `conference_video_publisher_answer`.
  Future<void> handlePublisherAnswer(Map<String, dynamic> jsep) {
    return _operations.run(() async {
      final peerConnection = _publisher.peerConnection;
      if (peerConnection == null) {
        _logger.info('handlePublisherAnswer: nothing published, ignored');
        return;
      }
      if (!_publisher.offerPending) {
        // A publish sent twice after going unanswered may be answered twice.
        _logger.info('handlePublisherAnswer: no offer waits for an answer, ignored');
        return;
      }
      _publisher.offerPending = false;
      await peerConnection.setRemoteDescription(RTCSessionDescription(jsep['sdp'] as String?, jsep['type'] as String?));
      _publisher.remoteDescribed = true;
      _publisherFailures = 0;
      await _feedRemoteCandidates(_publisher);
      if (_publisher.trickleRefused) _resendCandidates(_publisher);
    });
  }

  /// Stops sending the camera: `conference_video_unpublish` first, then the
  /// connection is closed - in that order, so that the room does not report
  /// the closed connection as a failure.
  ///
  /// While the screen is shared the camera is not on the line, and the
  /// publication goes on: only the wish for the camera is dropped, so that it
  /// does not come back after the screen.
  Future<void> unpublish() {
    _publishing = false;
    _publisherFailures = 0;
    return _operations.run(() async {
      if (_publisher.peerConnection == null || _screen != null) return;
      await _send(ConferenceVideoUnpublishRequest(transaction: _transaction()));
      await _closeSide(_publisher);
    });
  }

  /// Shares [screen] in the room in place of the camera: on the publisher's
  /// line, renegotiated, when one is published - the camera let go - or from
  /// a new publication. Says what became of it; a share the room will not
  /// take is also told to [onScreenLost].
  Future<PublicationOutcome> shareScreen(MediaStream screen) {
    _screen = screen;
    _publisherFailures = 0;
    return _operations.run(_shareScreen);
  }

  Future<PublicationOutcome> _shareScreen() async {
    final screen = _screen;
    if (screen == null) return const PublicationNotMade();
    final track = screen.getVideoTracks().firstOrNull;
    if (track == null) {
      _logger.warning('shareScreen: the screen has no video track');
      _giveUpPublication();
      return const PublicationNotOpened();
    }
    final existing = _publisher.peerConnection;
    final sender = _sender;
    if (existing != null && existing.isUsable && sender != null) {
      try {
        await CameraScreenSwap.toScreen(sender, track, letCameraGo: _releaseCamera);
      } catch (e) {
        // The camera is still on the line, published as it was.
        _logger.warning('shareScreen: the screen did not go on the line', e);
        _giveUpPublication();
        return const PublicationNotOpened();
      }
      return _offer(existing, iceRestart: false, firstOffer: false);
    }
    if (existing != null) await _send(ConferenceVideoUnpublishRequest(transaction: _transaction()));
    await _closeSide(_publisher);
    RTCPeerConnection? peerConnection;
    try {
      peerConnection = await _factory.create();
      await _wirePublisher(peerConnection, screen);
    } catch (e) {
      _logger.warning('shareScreen: the connection could not be opened', e);
      _publisher.peerConnection = peerConnection;
      await _closeSide(_publisher);
      _giveUpPublication();
      return const PublicationNotOpened();
    }
    return _offer(peerConnection, iceRestart: false, firstOffer: true);
  }

  /// Takes the shared screen off: the camera comes back on the same line when
  /// it is still wanted, else the publication ends. Says what became of the
  /// camera.
  Future<PublicationOutcome> stopScreen() {
    if (_screen == null) return Future.value(const PublicationNotMade());
    _screen = null;
    _publisherFailures = 0;
    return _operations.run(() async {
      final peerConnection = _publisher.peerConnection;
      if (peerConnection == null) return _publish();
      // The screen never reached the line - a stop asked for before the share
      // ran - and the camera is still on it, published as it was.
      if (_camera != null) return const PublicationMade();
      final sender = _sender;
      if (!_publishing || !peerConnection.isUsable || sender == null) {
        await _send(ConferenceVideoUnpublishRequest(transaction: _transaction()));
        await _closeSide(_publisher);
        return _publish();
      }
      final camera = await CameraScreenSwap.toCamera(
        sender,
        // Facing the way it showed before the screen, the front camera where nothing says.
        openCamera: () async =>
            (await _openCamera(frontCamera: callsFrontCamera?.call() ?? _frontCamera ?? true)).getVideoTracks().first,
      );
      if (camera == null) {
        _logger.warning('stopScreen: the camera could not be opened again');
        _publishing = false;
        await _send(ConferenceVideoUnpublishRequest(transaction: _transaction()));
        await _closeSide(_publisher);
        return const PublicationNotOpened();
      }
      _reportFeeds();
      return _offer(peerConnection, iceRestart: false, firstOffer: false);
    });
  }

  /// Feeds a candidate from the room to the connection [pc] names; `null` is
  /// the end of its gathering. One ahead of its connection's remote
  /// description waits for it.
  Future<void> handleRemoteCandidate(ConferenceVideoPc pc, Map<String, dynamic>? candidate) {
    if (candidate == null) return Future<void>.value();
    final side = _side(pc);
    return _operations.run(() async {
      final rtcCandidate = RTCIceCandidate(
        candidate['candidate'] as String?,
        candidate['sdpMid'] as String?,
        candidate['sdpMLineIndex'] as int?,
      );
      final peerConnection = side.peerConnection;
      if (peerConnection == null || !side.remoteDescribed) {
        side.pendingRemote.add(rtcCandidate);
        return;
      }
      await _addCandidate(side, peerConnection, rtcCandidate);
    });
  }

  /// The room dropped the connection [pc] names (`conference_video_failed`).
  /// Core has let go of that handle, so the connection is closed and made
  /// again once in a row - a room that fails it again leaves that connection
  /// gone. A publisher refused at the publisher limit (`code` 432) is not made
  /// again: the room would refuse it the same way until someone leaves, so
  /// the owner is told ([onPublisherLimit]) and the publication is given up.
  ///
  /// A subscription refused for this client's own answer
  /// ([subscriptionRejectedReason]) is not asked for again: the room would
  /// offer the same streams and get the same answer. It stays wanted, so the
  /// offer Core sends by itself once the room's video changes is answered.
  Future<void> handleFailed(ConferenceVideoPc pc, {int? code, String? reason}) {
    return _operations.run(() async {
      switch (pc) {
        case ConferenceVideoPc.subscriber:
          await _closeSide(_subscriber);
          if (!_subscriber.requested) return;
          if (reason == subscriptionRejectedReason) {
            _logger.warning('handleFailed: the room refused this client\'s answer (code $code), waits for a change');
            // The room listed that subscription's streams with its offer, before the answer it refused.
            _undecodable.rejected({for (final stream in _roomStreams) stream.feed});
            // The list named that subscription's streams; the next one numbers its
            // streams anew, and Core sends its list only after its offer.
            _roomStreams = const [];
            _reportFeeds();
            return;
          }
          if (++_subscriberFailures > _retries) {
            _logger.warning('handleFailed: the room failed the subscriber again (code $code), left unsubscribed');
            _subscriber.requested = false;
            return;
          }
          // Nothing resubscribes until the next feed change otherwise
          // (protocol section 18.2).
          await _subscribe();
        case ConferenceVideoPc.publisher:
          await _closeSide(_publisher);
          if (!_wantsPublisher) return;
          if (code == publisherLimitCode) {
            _logger.warning('handleFailed: the publisher limit is reached ($reason), left unpublished');
            onPublisherLimit?.call(publisherLimit(reason));
            _giveUpPublication();
            return;
          }
          if (++_publisherFailures > _retries) {
            _logger.warning('handleFailed: the room refused the publisher again (code $code), left unpublished');
            _giveUpPublication();
            return;
          }
          await _publishWanted();
      }
    });
  }

  /// The host's controller refused a request this client sent as an invited
  /// far end (`conference_video_failed` naming the request, protocol section
  /// 19). Its own controller had taken it, so nothing else will come; the
  /// reason says what to do (protocol section 10): `not_subscribed` asks for
  /// the subscription again, `attach_failed` asks again a little later, and
  /// the rest (`not_in_conference` among them) ends that connection. A
  /// request that belongs to neither connection is ignored.
  Future<void> handleRefused(String request, {required String reason}) {
    final pc = switch (request) {
      'conference_video_subscribe' ||
      'conference_video_answer' ||
      'conference_video_restart' => ConferenceVideoPc.subscriber,
      'conference_video_publish' => ConferenceVideoPc.publisher,
      _ => null,
    };
    if (request == 'conference_video_ice_trickle') {
      // The event does not say whose candidate it was. An invited far end's
      // candidates go on its own controller's word, which may be ahead of
      // the host's making the connection: they are sent once more when the
      // connection is known to be there.
      _logger.warning('handleRefused: a candidate was refused ($reason)');
      return _operations.run(() async {
        for (final side in [_subscriber, _publisher]) {
          if (side.peerConnection == null || side.resent) continue;
          side.trickleRefused = true;
          if (side.remoteDescribed) _resendCandidates(side);
        }
      });
    }
    if (pc == null) {
      _logger.info('handleRefused: $request refused ($reason), nothing to close');
      return Future<void>.value();
    }
    _logger.warning('handleRefused: $request refused ($reason)');
    return _operations.run(() async {
      switch (pc) {
        case ConferenceVideoPc.subscriber:
          _onSubscriberRefused(reason);
        case ConferenceVideoPc.publisher:
          await _closeSide(_publisher);
          _onPublisherRefused(reason);
      }
    });
  }

  /// Takes what the room says each stream carries
  /// (`conference_video_updated`). In turn with the offers, on the session's
  /// queue: Core sends the list of a new subscription right after its offer,
  /// and an offer still being taken when the list arrives would otherwise
  /// drop the names the list has just given.
  Future<void> handleUpdated(ConferenceVideoUpdatedEvent event) => _operations.run(() async {
    _logger.info(
      'handleUpdated: ${event.streams.map((s) => '${s.mid}=${s.feed}/${s.kind.name}').join(' ')}, '
      'presenter ${event.presenter}, talking ${event.talking}',
    );
    _roomStreams = event.streams;
    _publishers = event.publishers;
    _participants = _participantsOf(event);
    _presenter = event.presenter;
    _self = event.self;
    _reportFeeds();
    // The list is shown as it comes: Core keeps a person in it for a moment
    // after they stop, so a pause between sentences does not blink. A Core
    // that does not send it marks nobody: its `speaker` names whoever started
    // talking last and never clears in silence, which is no answer to who
    // talks now.
    _reportSpeaking(event.talking?.toSet() ?? const {});
  });

  void _reportSpeaking(Set<int> speaking) {
    if (setEquals(speaking, _speaking)) return;
    _speaking = Set.unmodifiable(speaking);
    _onSpeakingChanged(_speaking);
  }

  /// Everyone in the room but this client. A room that lists no participants
  /// (an older server) is known by whoever publishes.
  static List<RoomVideoParticipant> _participantsOf(ConferenceVideoUpdatedEvent event) {
    String? named(String? text) => text == null || text.isEmpty ? null : text;
    if (event.participants.isEmpty) {
      return List.unmodifiable([
        for (final publisher in event.publishers)
          if (publisher.feed != event.self)
            RoomVideoParticipant(feed: publisher.feed, name: named(publisher.display), host: publisher.feed == 1),
      ]);
    }
    return List.unmodifiable([
      for (final participant in event.participants)
        if (participant.feed != event.self)
          RoomVideoParticipant(
            feed: participant.feed,
            name: named(participant.display),
            number: named(participant.number),
            host: participant.host,
            muted: participant.muted,
          ),
    ]);
  }

  /// The signalling session came back: events sent while it was down are
  /// lost and the video is not in the handshake, so the subscription is made
  /// again from scratch and the publisher restarts ICE - or is published
  /// again, where the session went before it was.
  Future<void> reconnected() async {
    if (_subscriber.requested) await subscribe();
    if (_wantsPublisher) {
      await _operations.run(() => _publisher.peerConnection == null ? _publishWanted() : _restartPublisher());
    }
  }

  /// Stops publishing and receiving (`conference_video_leave`) and closes both
  /// connections. The participant stays in the audio conference.
  Future<void> leave() {
    final wasActive = _subscriber.requested || _wantsPublisher;
    _stopWanting();
    return _operations.run(() async {
      if (wasActive) await _send(ConferenceVideoLeaveRequest(transaction: _transaction()));
      await _closeAll();
    });
  }

  /// Closes both connections without telling the room: the conference is over
  /// or the session has gone with it.
  Future<void> teardown() {
    _stopWanting();
    return _operations.run(_closeAll);
  }

  /// The owner wants no video any more: said at once, so that what is queued
  /// behind it - a retry, a resubscribe - finds nothing to make again.
  void _stopWanting() {
    _publishing = false;
    _screen = null;
    _subscriber.requested = false;
    for (final timer in _pendingRetries) {
      timer.cancel();
    }
    _pendingRetries.clear();
  }

  Future<void> _closeAll() async {
    await _closeSide(_subscriber);
    await _closeSide(_publisher);
    _roomStreams = const [];
    _publishers = const [];
    _participants = const [];
    _presenter = null;
    _self = null;
    _reportSpeaking(const {});
    _publisherFailures = 0;
    _subscriberFailures = 0;
  }

  /// Runs [retry] on the queue after [retryDelay], unless the video is left
  /// first.
  void _retryLater(Future<Object?> Function() retry) {
    late final Timer timer;
    timer = Timer(retryDelay, () {
      _pendingRetries.remove(timer);
      _inBackground(retry);
    });
    _pendingRetries.add(timer);
  }

  /// Queues [operation] with nobody waiting for it: what it throws is
  /// logged here rather than left to the zone.
  void _inBackground(Future<Object?> Function() operation) {
    unawaited(
      _operations.run(operation).then<void>((_) {}).catchError((Object e) {
        _logger.warning('a queued operation failed', e);
      }),
    );
  }

  /// The `code` of a publication the room has no place for: VideoRoom's
  /// "maximum number of publishers reached".
  static const publisherLimitCode = 432;

  /// The `reason` of a subscriber failure Core sends when the room refused
  /// this client's answer: it declined every stream offered, as a client does
  /// with video it cannot decode. Core offers those streams again only once
  /// the room's video changes, or the client subscribes anew.
  static const subscriptionRejectedReason = 'subscription_rejected';

  /// The publisher limit of the room, as its [reason] names it -
  /// VideoRoom says "Maximum number of active publishers (100) already
  /// reached"; `null` when the reason names none.
  static int? publisherLimit(String? reason) {
    if (reason == null) return null;
    final match = RegExp(r'publishers \((\d+)\)').firstMatch(reason);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static bool _isRetryable(String? reason) =>
      reason == 'not_subscribed' || (reason != null && reason.startsWith('attach_failed'));

  Future<RTCPeerConnection> _openSubscriber() async {
    final peerConnection = await _factory.create();
    _wire(_subscriber, peerConnection);
    peerConnection.onTrack = (event) {
      if (!identical(_subscriber.peerConnection, peerConnection)) return;
      final mid = event.transceiver?.mid;
      final stream = event.streams.isEmpty ? null : event.streams.first;
      if (mid == null || stream == null || event.track.kind != 'video') return;
      _logger.info('onTrack: mid $mid, track ${event.track.id}');
      _streamsByMid[mid] = stream;
      _tracksByMid[mid] = event.track.id ?? '';
      _reportFeeds();
    };
    // Connected is what says the subscription works; an acknowledged answer
    // does not, as an invited far end's own controller acknowledges ahead of
    // the host's.
    peerConnection.onConnectionState = (state) {
      if (!identical(_subscriber.peerConnection, peerConnection)) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) _subscriberFailures = 0;
    };
    _subscriber.peerConnection = peerConnection;
    return peerConnection;
  }

  Future<RTCPeerConnection> _openPublisher({bool? frontCamera}) async {
    final peerConnection = await _factory.create();
    try {
      await _wirePublisher(peerConnection, await _openCamera(frontCamera: frontCamera));
      _reportFeeds();
      return peerConnection;
    } catch (e) {
      _publisher.peerConnection = peerConnection;
      await _closeSide(_publisher);
      rethrow;
    }
  }

  /// Opens the camera for the room and holds it as [_camera].
  Future<MediaStream> _openCamera({bool? frontCamera}) async {
    final camera = await _userMediaBuilder.build(video: true, frontCamera: frontCamera);
    _camera = camera;
    final videoTracks = camera.getVideoTracks();
    if (videoTracks.isEmpty) throw StateError('no camera track');
    // The track is shared with the calls that send video; one of them may
    // have it turned off, and the room was asked for the camera. It goes
    // back as it was when the room lets it go.
    _cameraWasEnabled = videoTracks.first.enabled;
    videoTracks.first.enabled = true;
    return camera;
  }

  /// Makes [peerConnection] the publisher, sending the video of [stream]
  /// alone: the microphone in a camera stream belongs to the mixer.
  Future<void> _wirePublisher(RTCPeerConnection peerConnection, MediaStream stream) async {
    _sender = await peerConnection.addTrack(stream.getVideoTracks().first, stream);
    for (final transceiver in await peerConnection.getTransceivers()) {
      await transceiver.setDirection(TransceiverDirection.SendOnly);
    }
    _wire(_publisher, peerConnection);
    _publisher.peerConnection = peerConnection;
  }

  /// The publisher's m-line, named for Core: the screen while it is shared,
  /// else the camera. Read after the local description, when the
  /// transceivers have their `mid`.
  Future<List<ConferenceVideoDescription>> _descriptions(RTCPeerConnection peerConnection) async {
    final kind = _screen != null ? ConferenceVideoKind.screen : ConferenceVideoKind.camera;
    final descriptions = <ConferenceVideoDescription>[];
    for (final transceiver in await peerConnection.getTransceivers()) {
      final mid = transceiver.mid;
      if (mid.isEmpty) continue;
      descriptions.add(ConferenceVideoDescription(mid: mid, kind: kind));
    }
    return descriptions;
  }

  /// Local candidates go out tagged with the connection, after Core has
  /// acknowledged it; earlier ones wait. Guarded by identity: a callback on
  /// its way when the connection was closed must not trickle into the next.
  void _wire(_Side side, RTCPeerConnection peerConnection) {
    peerConnection.onIceCandidate = (candidate) {
      if (identical(side.peerConnection, peerConnection)) _localCandidate(side, candidate);
    };
    peerConnection.onIceGatheringState = (state) {
      if (state != RTCIceGatheringState.RTCIceGatheringStateComplete) return;
      if (identical(side.peerConnection, peerConnection)) _localCandidate(side, null);
    };
  }

  void _localCandidate(_Side side, RTCIceCandidate? candidate) {
    if (!side.acknowledged) {
      side.pendingLocal.add(candidate);
      return;
    }
    unawaited(_trickle(side, candidate));
  }

  /// Core took the request behind [side]: the candidates waiting for it go
  /// out, in the order they were gathered and all at once, so that one
  /// gathered meanwhile - the end of gathering among them - cannot pass them.
  void _acknowledge(_Side side) {
    final pending = List.of(side.pendingLocal);
    side.pendingLocal.clear();
    side.acknowledged = true;
    for (final candidate in pending) {
      unawaited(_trickle(side, candidate));
    }
  }

  Future<void> _trickle(_Side side, RTCIceCandidate? candidate, {bool again = false}) async {
    if (!again) side.sentLocal.add(candidate);
    await _send(
      ConferenceVideoIceTrickleRequest(transaction: _transaction(), pc: side.pc, candidate: candidate?.toMap()),
    );
  }

  /// Sends the candidates of [side] once more, once per connection: some of
  /// them were refused for a connection that was not there yet.
  void _resendCandidates(_Side side) {
    side.trickleRefused = false;
    side.resent = true;
    for (final candidate in List.of(side.sentLocal)) {
      unawaited(_trickle(side, candidate, again: true));
    }
  }

  Future<void> _feedRemoteCandidates(_Side side) async {
    final peerConnection = side.peerConnection;
    if (peerConnection == null) return;
    final pending = List.of(side.pendingRemote);
    side.pendingRemote.clear();
    for (final candidate in pending) {
      await _addCandidate(side, peerConnection, candidate);
    }
  }

  /// A candidate the connection does not take - one of an earlier ICE
  /// generation - is let go rather than thrown at the caller.
  Future<void> _addCandidate(_Side side, RTCPeerConnection peerConnection, RTCIceCandidate candidate) async {
    try {
      await peerConnection.addCandidate(candidate);
    } catch (e) {
      _logger.warning('a ${side.pc.value} candidate was not taken', e);
    }
  }

  Future<void> _closeSide(_Side side) async {
    final peerConnection = side.peerConnection;
    side.reset();
    if (side.pc == ConferenceVideoPc.subscriber) {
      _subscriberSession = null;
      _subscriberVersion = null;
      final hadStreams = _streamsByMid.isNotEmpty || undecodableFeeds.isNotEmpty;
      _streamsByMid.clear();
      _tracksByMid.clear();
      _undecodable.clear();
      if (hadStreams) _reportFeeds();
    }
    if (peerConnection != null) {
      peerConnection.onIceCandidate = null;
      peerConnection.onIceGatheringState = null;
      peerConnection.onConnectionState = null;
      peerConnection.onTrack = null;
      try {
        await peerConnection.close();
        await peerConnection.dispose();
      } catch (e) {
        _logger.warning('closing the ${side.pc.value} connection failed', e);
      }
    }
    if (side.pc == ConferenceVideoPc.publisher) {
      _sender = null;
      await _releaseCamera();
    }
  }

  /// Lets the room's camera go: the shared track goes back as the calls want
  /// it now, or as the room found it where nobody says.
  Future<void> _releaseCamera() async {
    final camera = _camera;
    _camera = null;
    if (camera == null) return;
    final enabled = callsWantCamera?.call() ?? _cameraWasEnabled;
    if (!enabled) camera.getVideoTracks().firstOrNull?.enabled = false;
    _cameraWasEnabled = true;
    _reportFeeds();
    try {
      await _userMediaBuilder.release(camera);
    } catch (e) {
      _logger.warning('releasing the camera failed', e);
    }
  }

  /// The streams received so far, named by the participant the room says each
  /// carries. A stream the room has not named yet, or one it no longer lists,
  /// is left out, and so is one the answer declined: the platform still gives
  /// it a track, which never carries a picture ([undecodableFeeds] says why).
  void _reportFeeds() {
    final feeds = <ConferenceVideoFeed>[];
    for (final roomStream in _roomStreams) {
      final stream = _streamsByMid[roomStream.mid];
      if (stream == null || _undecodable.declines(roomStream.mid)) continue;
      feeds.add(
        ConferenceVideoFeed(
          feed: roomStream.feed,
          kind: roomStream.kind,
          stream: stream,
          trackId: _tracksByMid[roomStream.mid] ?? '',
        ),
      );
    }
    onFeedsChanged(List.unmodifiable(feeds), _presenter);
  }

  _Side _side(ConferenceVideoPc pc) => switch (pc) {
    ConferenceVideoPc.subscriber => _subscriber,
    ConferenceVideoPc.publisher => _publisher,
  };

  static String _transaction() => WebtritSignalingClient.generateTransactionId();

  /// The session version of an SDP's `o=` line, `null` without one.
  static int? _sdpVersion(String? sdp) {
    if (sdp == null) return null;
    final match = RegExp(r'^o=\S+ \S+ (\d+) ', multiLine: true).firstMatch(sdp);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// The session id of an SDP's `o=` line, `null` without one.
  static String? _sdpSession(String? sdp) {
    if (sdp == null) return null;
    final match = RegExp(r'^o=\S+ (\S+) ', multiLine: true).firstMatch(sdp);
    return match?.group(1);
  }
}

/// What one of the two connections holds besides itself.
class _Side {
  _Side(this.pc);

  final ConferenceVideoPc pc;
  RTCPeerConnection? peerConnection;

  /// Whether Core took the request behind this connection, so its candidates
  /// may go.
  bool acknowledged = false;

  /// For the subscriber: whether this client wants the room's video at all.
  /// Outlives the connection: an unasked offer for a new one still belongs to
  /// the subscription.
  bool requested = false;

  bool remoteDescribed = false;

  /// For the subscriber: an ICE restart was asked for and its offer is due.
  bool restarting = false;

  /// For the publisher: an offer of this client waits for its answer.
  bool offerPending = false;

  final List<RTCIceCandidate?> pendingLocal = [];
  final List<RTCIceCandidate> pendingRemote = [];

  /// The local candidates sent for this connection's ICE generation, kept to
  /// send once more if some were refused ([trickleRefused]); [resent] once
  /// that was done.
  final List<RTCIceCandidate?> sentLocal = [];
  bool trickleRefused = false;
  bool resent = false;

  /// An ICE restart: the candidates of both ends start over and wait again,
  /// the remote ones for the description, the local ones for the request
  /// that carries the new credentials to be taken.
  void newIceGeneration() {
    acknowledged = false;
    remoteDescribed = false;
    sentLocal.clear();
    trickleRefused = false;
    resent = false;
  }

  void reset() {
    peerConnection = null;
    restarting = false;
    offerPending = false;
    pendingLocal.clear();
    pendingRemote.clear();
    newIceGeneration();
  }
}
