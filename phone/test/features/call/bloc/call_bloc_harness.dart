import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:signaling/signaling.dart';
import 'package:signaling_service_platform_interface/signaling_service_platform_interface.dart';
import 'package:webtrit_callkeep/webtrit_callkeep.dart';
import 'package:webtrit_phone/app/notifications/notifications.dart';
import 'package:webtrit_phone/app/session/signaling_inbound.dart';
import 'package:webtrit_phone/features/call/call.dart';
import 'package:webtrit_phone/models/models.dart';
import 'package:webtrit_phone/repositories/repositories.dart';
import 'package:webtrit_phone/services/services.dart';

import '../../../mocks/fake_app_lifecycle.dart';

/// Runs [body] on fake time, so the waits of the bloc - a reply to an offer
/// it gives up on after seconds, a debounce - pass at once. Build the harness
/// inside [body], so its timers are fake too, and close it there.
///
/// The fake clock moves in steps with a turn of the real event loop between
/// them: what the platform stubs answer arrives there, and the close of the
/// bloc waits for it.
Future<void> onFakeTime(Future<void> Function() body) async {
  final async = FakeAsync();
  var done = false;
  Object? error;
  StackTrace? trace;
  async.run((_) {
    body().then(
      (_) => done = true,
      onError: (Object e, StackTrace s) {
        error = e;
        trace = s;
        done = true;
      },
    );
  });
  // A minute of fake time is more than any wait of the bloc.
  for (var step = 0; !done && step < 600; step++) {
    async.elapse(const Duration(milliseconds: 100));
    await Future<void>.delayed(Duration.zero);
  }
  if (error != null) Error.throwWithStackTrace(error!, trace!);
  if (!done) fail('the test did not end within a minute of fake time');
}

/// A real [CallBloc] with every collaborator that reaches outside the process
/// replaced by a fake the test controls: signaling answers when and how the
/// test says, callkeep and the peer connection record what they were asked,
/// and nothing else is mocked. The production event handlers, the mutation
/// queue and `onChange` run unchanged, so a test drives the bloc through its
/// public surface - the delegate callbacks and [CallBloc.add] - and reads the
/// outcome from [CallBloc.state] and the fakes.
///
/// Seeding goes through the bloc's test seam ([CallBloc.emit]) rather than
/// through a whole incoming-call sequence: a test about hold should not have
/// to negotiate an offer first.
///
/// Usage:
///
/// ```dart
/// late CallBlocHarness h;
/// setUp(() => h = CallBlocHarness());
/// tearDown(() => h.close());
///
/// test('...', () async {
///   h.seedEstablishedCall('a');
///   h.signaling.failure = NotConnectedException();
///   await h.bloc.performSetHeld('a', true);
///   await pumpEventQueue();
///   expect(h.bloc.state.activeCalls.single.held, isFalse);
/// });
/// ```
class CallBlocHarness {
  /// The calls written to the recents, in order.
  final List<NewCall> recents = [];

  /// The calls a missed-call notice was asked for, in order.
  final List<String> missedCalls = [];

  CallBlocHarness({
    bool sendPresenceSettings = false,
    UserMediaBuilder? userMediaBuilder,
    FakeConnections? connections,
    CallCapabilitiesConfig capabilities = const CallCapabilitiesConfig(),
    bool Function()? speakerOnMinimize,
    ValueListenable<bool>? voiceNoiseReductionFailed,
    CallMediaManager Function(Callkeep callkeep)? mediaManager,
    ManualOfferDeadline? offerDeadline,
    Timer Function(Duration, void Function())? renegotiationReplayTimer,
    Timer Function(Duration, void Function())? pullResumeTimer,
    // Released at the next turn of the event loop unless a test drives it:
    // the lock that waits for a pull to settle is not what most tests are
    // about, and a hold of a pulled call would wait for it.
    Timer Function(Duration, void Function())? pullLockTimer,
    Duration? holdNegotiationWait,
    Future<void> Function(Duration)? renegotiationUpdatingDelay,
    Timer Function(Duration, void Function())? roomCodecMoveTimer,
    Set<RTPCodec> conferenceAudioCodecs = EncodingConfig.defaultConferenceAudioCodecs,
    List<Enableble<RTPCodecProfile>>? Function()? conferenceAudioProfiles,
    SDPMunger? sdpMunger,
    FakePeerConnectionFactory? peerConnectionFactory,
    ContactResolver? contactResolver,
    int? lines,
    OutgoingFromNumberResolver? resolveOutgoingFromNumber,
    SignalingReconnect? signalingReconnect,
    bool screenShareSupported = true,
    FakeAppLifecycle? appLifecycle,
    SdpSanitizer? sdpSanitizer,
    Duration declineUpdateReplyWait = const Duration(milliseconds: 50),
  }) : peerFactory = peerConnectionFactory ?? FakePeerConnectionFactory(),
       appLifecycle = appLifecycle ?? FakeAppLifecycle() {
    TestWidgetsFlutterBinding.ensureInitialized();
    screen.isSupported = screenShareSupported;
    installPlatformStubs();
    // The line rotation is process-wide; left as an earlier test set it, the
    // line an outgoing call takes would depend on the order tests run in.
    CallState.lastUsedLine = null;
    peerFactory.order = sideEffectOrder;
    if (connections != null) callkeep.connections = connections;
    final recordingLines = _RecordingLinesStateRepository(linesRepository, sideEffectOrder);
    publishedLines = recordingLines.published;
    bloc = CallBloc(
      callLogsRepository: _FakeCallLogsRepository(recents),
      onMissedCall: (callId, _) => missedCalls.add(callId),
      linesStateRepository: recordingLines,
      presenceInfoRepository: _FakePresenceInfoRepository(),
      dialogInfoRepository: _FakeDialogInfoRepository(),
      presenceSettingsRepository: presenceSettings,
      queuedTerminationRequestsRepository: terminationQueue,
      resolveOutgoingFromNumber: resolveOutgoingFromNumber ?? (from, _) => from,
      onSessionMissedReported: () async {},
      submitNotification: notifications.add,
      callkeep: callkeep,
      userMediaBuilder: userMediaBuilder ?? media,
      contactResolver: contactResolver ?? _FakeContactResolver(),
      callErrorReporter: errors,
      sendPresenceSettings: sendPresenceSettings,
      capabilities: capabilities,
      speakerOnMinimize: speakerOnMinimize,
      voiceNoiseReductionFailed: voiceNoiseReductionFailed,
      mediaManager: mediaManager?.call(callkeep),
      onDiagnosticReportRequested: (_, _) {},
      callSignaling: ModuleCallSignaling(signaling, events: inbound.call),
      signalingReconnect:
          signalingReconnect ??
          (reconnectPolicy = SignalingReconnectController(
            signalingModule: signaling,
            appLifecycle: this.appLifecycle,
            onConnectionFailed: reportSignalingFailure,
          )),
      signalingEvents: inbound.call,
      callPeerConnectionManager: peers,
      connectivityService: _FakeConnectivityService(),
      appLifecycle: this.appLifecycle,
      roomOfferDeadlineTimer: offerDeadline?.createTimer,
      renegotiationReplayTimer: renegotiationReplayTimer,
      pullResumeTimer: pullResumeTimer,
      pullLockTimer: pullLockTimer ?? (_, callback) => Timer(Duration.zero, callback),
      holdNegotiationWait: holdNegotiationWait ?? const Duration(seconds: 10),
      renegotiationUpdatingDelay: renegotiationUpdatingDelay,
      roomCodecMoveTimer: roomCodecMoveTimer,
      conferenceAudioCodecs: conferenceAudioCodecs,
      conferenceAudioProfiles: conferenceAudioProfiles,
      sdpMunger: sdpMunger,
      screenCapturer: screen,
      sdpSanitizer: sdpSanitizer,
      declineUpdateReplyWait: declineUpdateReplyWait,
      onCallEnded: () {
        callsEnded++;
        sideEffectOrder.add('call ended');
      },
    );
    if (lines != null) {
      // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
      bloc.emit(bloc.state.copyWith(linesCount: lines));
    }
  }

  late final CallBloc bloc;
  final FakeSignalingModule signaling = FakeSignalingModule();

  /// Where the app is, for the bloc and the reconnect policy alike: in front
  /// unless the test gave one that starts elsewhere; a test moves it with
  /// [FakeAppLifecycle.current].
  final FakeAppLifecycle appLifecycle;

  /// The bloc takes [signaling]'s events through the session's routing, as in
  /// the app.
  late final SignalingInbound inbound = SignalingInbound(() => signaling.events);

  /// The session's reconnect policy over [signaling], as the shell makes it;
  /// null when the test gave the bloc a reconnect of its own.
  SignalingReconnectController? reconnectPolicy;
  final FakeCallkeep callkeep = FakeCallkeep();
  final FakePresenceSettingsRepository presenceSettings = FakePresenceSettingsRepository();
  final FakeQueuedTerminationRequestsRepository terminationQueue = FakeQueuedTerminationRequestsRepository();
  final RecordingCallErrorReporter errors = RecordingCallErrorReporter();

  /// Where the bloc publishes the lines of the account: every state change
  /// the bloc made is published here, for the rest of the app.
  final LinesStateRepository linesRepository = LinesStateRepositoryInMemoryImpl();

  /// How often the bloc said a call ended.
  int callsEnded = 0;

  /// What the bloc told the app about the lines, in order.
  late final List<LinesState> publishedLines;

  /// The side effects of the state changes, in the order they ran.
  ///
  /// A change runs several of them, synchronously and outside the queues.
  /// Which of them ran first is part of the behaviour, so the harness
  /// records the order rather than only their outcome.
  final List<String> sideEffectOrder = [];

  /// The factory both the calls and the room's connection are built from. A
  /// test that needs a connection which misbehaves passes its own.
  final FakePeerConnectionFactory peerFactory;
  final FakeUserMediaBuilder media = FakeUserMediaBuilder();

  /// The platform side of a screen share: the consent, the service and the capture.
  final FakeScreenCapturer screen = FakeScreenCapturer();
  late final CallPeerConnectionManager peers = CallPeerConnectionManager(factory: peerFactory);

  /// Everything the bloc asked the user to see, in order.
  final List<Notification> notifications = [];

  /// A reconnect as the real module delivers it: the session comes up, then
  /// its handshake reports every call of the bloc, and its conference room,
  /// as the server still holding them, with nothing new in a call's log.
  ///
  /// The calls that lived through a reconnect are renegotiated from that
  /// handshake, not from the connected event alone.
  void reconnect() {
    signaling.emitLifecycle(SignalingConnected());
    final calls = bloc.state.activeCalls;
    final conference = bloc.state.conference;
    final lineCount = calls.map((call) => (call.line ?? 0) + 1).fold(0, (a, b) => a > b ? a : b);
    signaling.emitHandshake(
      StateHandshake(
        keepaliveInterval: const Duration(seconds: 30),
        timestamp: 1,
        registration: const Registration(status: RegistrationStatus.registered),
        lines: [
          for (var line = 0; line < lineCount; line++)
            switch (calls.where((call) => (call.line ?? 0) == line).firstOrNull) {
              final call? => Line(
                callId: call.callId,
                callLogs: [
                  CallEventLog(
                    timestamp: 1,
                    callEvent: AcceptedEvent(line: line, callId: call.callId),
                  ),
                ],
              ),
              null => null,
            },
        ],
        presenceInfos: const [],
        dialogInfos: const [],
        guestLine: null,
        conference: switch (conference.room) {
          final room? => ConferenceInfo(
            room: room,
            participants: [
              for (final leg in conference.legs.entries) ConferenceParticipant(line: leg.value, callId: leg.key),
            ],
          ),
          null => null,
        },
      ),
    );
  }

  /// Puts an answered call into the state with a peer connection the manager
  /// already holds for it, the way the bloc leaves a call once it is up:
  /// its microphone on the connection's audio sender, the far end's audio
  /// in its remote stream. Returns the fake peer connection so the test can
  /// check what was done to it.
  FakePeerConnection seedEstablishedCall(
    String callId, {
    int line = 0,
    bool held = false,
    bool updating = false,
    CallDirection direction = CallDirection.outgoing,
    String number = '100',
    String? displayName,
    String? offerSdp,
    String? answerSdp,
    String? fromReplaces,
    bool video = false,
  }) {
    // The microphone comes from the one builder, so a seeded call holds the
    // same track object the room and every other call hold - as in production.
    final localStream = media.buildSync();
    final remoteStream = FakeMediaStream(
      'remote-$callId',
      tracks: [FakeMediaStreamTrack(kind: 'audio', id: 'far-$callId')],
    );
    // Described: this stands for a call that is up, and on a real connection
    // that means the remote description has been set and the receiver has its
    // track.
    final peer = FakePeerConnection(
      audioTrack: localStream.getAudioTracks().single,
      remoteDescribed: true,
      offerSdp: offerSdp,
      answerSdp: answerSdp,
    );
    final call = ActiveCall(
      direction: direction,
      line: line,
      callId: callId,
      handle: CallkeepHandle.number(number),
      displayName: displayName,
      createdTime: DateTime(2026),
      video: video,
      held: held,
      updating: updating,
      processingStatus: CallProcessingStatus.connected,
      acceptedTime: DateTime(2026),
      fromReplaces: fromReplaces,
      localStream: localStream,
      remoteStream: remoteStream,
    );
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    bloc.emit(bloc.state.copyWithPushActiveCall(call));
    peers.complete(callId, peer);
    return peer;
  }

  /// Marks the session ready for an outgoing call - connected and
  /// registered - so a call the platform starts goes on to send its offer
  /// rather than wait for signalling.
  void seedSignalingReady() {
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    bloc.emit(
      bloc.state.copyWith(
        callServiceState: const CallServiceState(
          signalingClientStatus: SignalingClientStatus.connect,
          registration: Registration(status: RegistrationStatus.registered),
        ),
      ),
    );
  }

  /// Pumps until [done], or gives up after enough turns for anything the bloc
  /// queues in response to one event.
  Future<void> settle(bool Function() done) async {
    for (var turn = 0; turn < 50 && !done(); turn++) {
      await pumpEventQueue();
    }
  }

  Future<void> close() async {
    // The platform stub is restored when the test ends, which happens before
    // this runs: a handler the bloc still has in flight - the one that stops
    // the ringback, for one - would then reach the placeholder, which throws
    // for every call it does not implement. The stub is put back for the
    // closing, so the work the bloc finishes sees the same platform the work
    // it started saw.
    final stub = _lastInstalledPlatform;
    if (stub != null) WebtritCallkeepPlatform.instance = stub;
    await bloc.close();
    reconnectPolicy?.dispose();
    await signaling.close();
  }

  /// flutter_webrtc and callkeep reach for platform channels the moment the
  /// bloc touches media or the native call UI; in a test there is nobody on
  /// the other side, so the calls are answered with nothing. Installed by
  /// the harness; a test of a part that touches media without the bloc
  /// installs them itself. They last for the current test only: left in place, they would
  /// answer the next file's widgets too (a renderer told `null` instead of a texture id).
  static void installPlatformStubs() {
    final stub = _installPlatformStubs();
    _lastInstalledPlatform = stub;
  }

  /// The stub the last [installPlatformStubs] installed, so a harness that
  /// was built before the test's own teardown can put it back.
  static WebtritCallkeepPlatform? _lastInstalledPlatform;

  static WebtritCallkeepPlatform _installPlatformStubs() {
    final previousCallkeep = WebtritCallkeepPlatform.instance;
    final stub = _FakeCallkeepPlatform();
    WebtritCallkeepPlatform.instance = stub;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channels = ['FlutterWebRTC.Method', 'FlutterWebRTC.Event'];
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(MethodChannel(channel), (_) async => null);
    }
    addTearDown(() {
      WebtritCallkeepPlatform.instance = previousCallkeep;
      for (final channel in channels) {
        messenger.setMockMethodCallHandler(MethodChannel(channel), null);
      }
    });
    return stub;
  }
}

/// The lines the bloc publishes, recorded at the moment the bloc publishes
/// them.
///
/// The repository the bloc writes to tells its listeners through a stream, so
/// a listener of that stream hears about a publication a turn later - and the
/// order the bloc ran its side effects in would be lost. The recording
/// happens in [setState] itself, which is where the bloc publishes, so the
/// order the harness reports is the order the bloc ran the side effects in.
class _RecordingLinesStateRepository implements LinesStateRepository {
  _RecordingLinesStateRepository(this._inner, this._sideEffectOrder) {
    _inner.stateUpdates().listen(published.add);
  }

  final LinesStateRepository _inner;
  final List<String> _sideEffectOrder;

  /// Every state the bloc published, in order.
  final List<LinesState> published = [];

  @override
  LinesState getState() => _inner.getState();

  @override
  Stream<LinesState> stateUpdates() => _inner.stateUpdates();

  @override
  Stream<LinesState> getStateAndListen() => _inner.getStateAndListen();

  @override
  void setState(LinesState state) {
    _sideEffectOrder.add('lines published');
    _inner.setState(state);
  }
}

/// The deadline for the room's offer in the test's hands: whether it runs is
/// read, and it passes when the test says so. No real time is waited for, so
/// a slow machine cannot let it pass early or late.
class ManualOfferDeadline {
  _ManualTimer? _timer;

  /// The timer the bloc's wait is given instead of a clock's.
  Timer createTimer(Duration duration, void Function() onOverdue) => _timer = _ManualTimer(onOverdue);

  /// Whether a deadline is running now.
  bool get isArmed => _timer?.isActive ?? false;

  /// The deadline passes; nothing happens when none is running.
  void pass() => _timer?.fire();
}

class _ManualTimer implements Timer {
  _ManualTimer(this._onOverdue);

  final void Function() _onOverdue;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;

  void fire() {
    if (!_active) return;
    _active = false;
    _onOverdue();
  }
}

/// The signaling module as the test wants it: every request is recorded, and
/// answered with an ack unless [failure] is set, after [gate] releases it when
/// one is set. Events reach the bloc through [emit].
class FakeSignalingModule extends Fake implements SignalingModule {
  final _events = StreamController<SignalingModuleEvent>.broadcast();
  final _session = SignalingEventBuffer();

  /// Every request the bloc executed, in order.
  final List<Request> requests = [];

  /// The requests that have been answered - with an ack or with [failure] - in the order they
  /// were. A request held by [gate] is in [requests] and not here until the gate releases it.
  final List<Request> answered = [];

  /// Thrown by [execute] instead of an ack while set.
  Object? failure;

  /// What [execute] throws for one request, `null` for an ack; asked before
  /// [failure], to refuse some requests and take the rest.
  Object? Function(Request request)? failureFor;

  /// While set, [execute] records the request and then waits for this to
  /// complete before answering - to interleave something with a request in
  /// flight.
  Completer<void>? gate;

  void emitLifecycle(SignalingModuleEvent event) => _add(event);
  bool connected = true;

  /// Whether a request can be handed over at all. A real module answers a
  /// request it cannot send with `null` rather than with a future.
  bool sendable = true;

  /// How often the module was asked to open a connection. The reconnect
  /// controller calls it when the session it wants is not up.
  int connects = 0;

  /// How often the module was asked to close its connection.
  int disconnects = 0;

  @override
  void connect() {
    connects++;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
  }

  @override
  Stream<SignalingModuleEvent> get events => _events.stream;

  @override
  bool get isConnected => connected;

  @override
  Future<void>? execute(Request request) {
    if (!sendable) return null;
    return _execute(request);
  }

  Future<void> _execute(Request request) async {
    requests.add(request);
    await gate?.future;
    answered.add(request);
    final error = failureFor?.call(request) ?? failure;
    if (error != null) throw error;
  }

  /// Delivers [event] to the bloc as if the server sent it.
  void emit(Event event) => _add(SignalingProtocolEvent(event: event));

  /// A hangup cancels the call's pending requests; there is no queue here.
  @override
  void cancelRequestsByCallId(String callId) {}

  @override
  void clearTerminatingMark(String callId) {}

  /// Delivers [handshake] to the bloc as if the session had just (re)connected.
  void emitHandshake(StateHandshake handshake) => _add(SignalingHandshakeReceived(handshake: handshake));

  /// While true, a protocol event is folded into the session at once but its
  /// delivery to the bloc waits for [releaseProtocolEvents]: the real module
  /// brings the session up to date ahead of the delivery, and a plan made in
  /// between reads a session the bloc has not heard all of.
  bool holdProtocolEvents = false;
  final _heldProtocolEvents = <SignalingModuleEvent>[];

  /// Delivers the protocol events held since [holdProtocolEvents] was set,
  /// in order, and stops holding.
  void releaseProtocolEvents() {
    holdProtocolEvents = false;
    final held = List.of(_heldProtocolEvents);
    _heldProtocolEvents.clear();
    if (_events.isClosed) return;
    held.forEach(_events.add);
  }

  void _add(SignalingModuleEvent event) {
    _session.onEvent(event);
    // A real module that nobody listens to any more keeps what the server
    // sends and throws nothing. The fake closed its stream when the test
    // closed the harness, and an event that arrives after that would be a
    // fault of the fake, not of the bloc.
    if (_events.isClosed) return;
    if (holdProtocolEvents && event is SignalingProtocolEvent) {
      _heldProtocolEvents.add(event);
    } else {
      _events.add(event);
    }
  }

  /// The session as a real module keeps it: the handshake folded with every
  /// event delivered since.
  @override
  StateHandshake? get sessionHandshake => _session.sessionHandshake;

  Future<void> close() => _events.close();
}

/// Records what the bloc asked the OS to do; requests are accepted by default.
class FakeCallkeep extends Fake implements Callkeep {
  /// What the connection reads return; replaced by a test that stages connections.
  FakeConnections connections = FakeConnections();

  @override
  Future<CallkeepConnection?> getConnection(String callId) => connections.getConnection(callId);

  @override
  Future<List<CallkeepConnection>> getConnections() => connections.getConnections();

  Object? updateError;

  /// When set, the native update report does not return until the test completes it.
  Completer<void>? updateGate;
  CallkeepIncomingCallError? incomingRegistrationError;

  /// Every incoming registration, with when the bloc said the server offered the call.
  final List<(String, DateTime?)> incomingReports = [];

  /// What every answer request returns while set: the platform refusing to answer.
  CallkeepCallRequestError? answerError;

  /// What every answer request throws while set: the request itself failing.
  Object? answerException;

  /// While set, an answer request stays unanswered until the test completes this.
  Completer<CallkeepCallRequestError?>? answerGate;

  /// The calls the bloc asked the platform to answer, in order.
  final List<String> answers = [];

  @override
  Future<CallkeepCallRequestError?> answerCall(String callId) async {
    answers.add(callId);
    if (answerException case final exception?) throw exception;
    if (answerGate case final gate?) return gate.future;
    return answerError;
  }

  @override
  Future<CallkeepIncomingCallError?> reportNewIncomingCall(
    String callId,
    CallkeepHandle handle, {
    String? displayName,
    bool hasVideo = false,
    DateTime? offeredAt,
  }) async {
    incomingReports.add((callId, offeredAt));
    if (incomingRegistrationError == null) endedUnseen.remove(callId);
    return incomingRegistrationError;
  }

  @override
  Future<void> reportUpdateCall(
    String callId, {
    CallkeepHandle? handle,
    String? displayName,
    bool? hasVideo,
    bool? proximityEnabled,
  }) async {
    updateReports.add(callId);
    identityUpdates.add((callId: callId, handle: handle?.value, displayName: displayName));
    if (updateError != null) throw updateError!;
    if (updateGate != null) await updateGate!.future;
    if (proximityEnabled != null) proximityUpdates.add((callId: callId, enabled: proximityEnabled));
  }

  /// The calls whose update the OS was told about, in order.
  final List<String> updateReports = [];

  /// The party of each call the OS was told about with an update, in order.
  final List<({String callId, String? handle, String? displayName})> identityUpdates = [];

  /// What the OS was told about each call's proximity sensor, in order.
  final List<({String callId, bool enabled})> proximityUpdates = [];

  final List<String> ended = [];

  /// The reason of every end report, in order.
  final List<({String callId, CallkeepEndCallReason reason})> endReasons = [];

  /// What the OS was told about each call's microphone, in order.
  final List<({String callId, bool muted})> muted = [];
  final List<String> endCalls = [];

  /// Every end the bloc asked the platform for, with who it said asked, in order.
  final List<({String callId, CallkeepEndedBy endedBy})> endRequests = [];
  final List<({String callId, bool onHold})> held = [];
  final List<({String groupId, List<String> callIds})> groups = [];
  final List<List<String>> ungroups = [];

  CallkeepDelegate? _delegate;

  @override
  void setDelegate(CallkeepDelegate? delegate) => _delegate = delegate;

  /// Ends the bloc reported for calls it never held, as the real Callkeep keeps them: recorded
  /// before the platform hears of the end, forgotten when a registration of the id is accepted.
  final Set<String> endedUnseen = {};

  @override
  bool wasEndedBeforePresented(String callId) => endedUnseen.contains(callId);

  /// While set, every end report is recorded at once but completes only when released - the
  /// platform roundtrip a cold start stretches to seconds.
  Completer<void>? endReportGate;

  /// Thrown by every end report while set: the platform refusing it.
  Object? endReportError;

  @override
  Future<void> reportEndCall(String callId, String displayName, CallkeepEndCallReason reason) async {
    if (reason.keepsEndWithoutAppState) endedUnseen.add(callId);
    ended.add(callId);
    endReasons.add((callId: callId, reason: reason));
    await endReportGate?.future;
    if (endReportError != null) throw endReportError!;
  }

  /// While true the reports are held back instead of being delivered, so a
  /// test can let a command be overtaken by a later one. The command itself
  /// still completes, as it does on the platform, which does not wait for the
  /// report either.
  bool deferMuteReports = false;

  final _heldMuteReports = Queue<({String callId, bool muted})>();

  /// How many reports are still waiting to be delivered.
  int get heldMuteReports => _heldMuteReports.length;

  /// Delivers the held reports in the order they were produced, which is the
  /// order the platform delivers them in.
  Future<void> flushMuteReports({int? count}) async {
    final many = count ?? _heldMuteReports.length;
    for (var i = 0; i < many && _heldMuteReports.isNotEmpty; i++) {
      final report = _heldMuteReports.removeFirst();
      await _delegate?.performSetMuted(report.callId, report.muted);
      await pumpEventQueue();
    }
  }

  /// Records the request and reports the new state back, the way the platform
  /// does: it keeps a mute state per call and publishes every change of it to
  /// the application, including the ones the application asked for.
  @override
  Future<CallkeepCallRequestError?> setMuted(String callId, {required bool muted}) async {
    this.muted.add((callId: callId, muted: muted));
    if (deferMuteReports) {
      _heldMuteReports.add((callId: callId, muted: muted));
    } else {
      unawaited(_delegate?.performSetMuted(callId, muted));
    }
    return null;
  }

  /// Every outgoing call the bloc asked the platform to place, in order, as
  /// it was asked.
  final List<({String callId, CallkeepHandle handle, bool hasVideo, bool proximityEnabled})> starts = [];

  /// The ids of [starts].
  List<String> get startCalls => [for (final start in starts) start.callId];

  /// Returned by every outgoing start while set: the platform refusing to
  /// place the call.
  CallkeepCallRequestError? startError;

  /// Records the request and answers it; the platform's own perform callback
  /// that follows a start is not made - a test that needs it calls
  /// `bloc.performStartCall` itself.
  @override
  Future<CallkeepCallRequestError?> startCall(
    String callId,
    CallkeepHandle handle, {
    String? displayNameOrContactIdentifier,
    bool hasVideo = false,
    bool proximityEnabled = false,
  }) async {
    starts.add((callId: callId, handle: handle, hasVideo: hasVideo, proximityEnabled: proximityEnabled));
    return startError;
  }

  @override
  Future<void> reportConnectingOutgoingCall(String callId) async {}

  @override
  Future<void> reportConnectedOutgoingCall(String callId) async {}

  @override
  Future<CallkeepCallRequestError?> endCall(String callId, {CallkeepEndedBy endedBy = CallkeepEndedBy.app}) async {
    endCalls.add(callId);
    endRequests.add((callId: callId, endedBy: endedBy));
    await endCallGate?.future;
    return endCallAnswer;
  }

  /// While set, a request to end a call waits for this before answering - the
  /// native round trip the close of the bloc can land inside.
  Completer<void>? endCallGate;

  /// What the platform answers a request to end a call with; null is "done".
  CallkeepCallRequestError? endCallAnswer;

  /// While set, a hold waits for this before answering - the native round
  /// trip a handshake can land inside.
  Completer<void>? holdGate;

  /// Whether a hold request is answered the way the platform answers it: the
  /// native side calls the delegate back with the change it applied, and the
  /// bloc learns of it that way.
  ///
  /// Off by default, so a test that reads [held] alone sees the request and
  /// nothing else. A test that drives the whole flow - the person holds, the
  /// platform tells the bloc - turns it on.
  bool relayHeldToDelegate = false;

  @override
  Future<CallkeepCallRequestError?> setHeld(String callId, {required bool onHold}) async {
    held.add((callId: callId, onHold: onHold));
    await holdGate?.future;
    if (relayHeldToDelegate) {
      await _delegate?.performSetHeld(callId, onHold);
    }
    return null;
  }

  @override
  Future<CallkeepCallRequestError?> setCallGroup(String groupId, List<String> callIds) async {
    groups.add((groupId: groupId, callIds: List.of(callIds)));
    return null;
  }

  @override
  Future<CallkeepCallRequestError?> unsetCallGroup(List<String> callIds) async {
    ungroups.add(List.of(callIds));
    return null;
  }

  /// The DTMF the platform was asked to send, in order.
  final List<String> dtmfKeys = [];

  @override
  Future<CallkeepCallRequestError?> sendDTMF(String callId, String key) async {
    dtmfKeys.add(key);
    return null;
  }
}

/// A peer connection that records what it was asked and answers every
/// negotiation step with a placeholder description.
class FakePeerConnection extends Fake implements RTCPeerConnection {
  FakePeerConnection({MediaStreamTrack? audioTrack, bool remoteDescribed = false, String? offerSdp, String? answerSdp})
    : offerSdp = offerSdp ?? _minimalSdp,
      answerSdp = answerSdp ?? _minimalSdp,
      _remoteDescribed = remoteDescribed {
    if (audioTrack != null) {
      final sender = FakeRtpSender(audioTrack);
      _senders.add(sender);
      _kinds[sender] = 'audio';
    }
  }

  /// Whether a remote description has been set. Until it is, a receiver has no
  /// track - as on a real connection, which is why a seeded established call
  /// starts described and a freshly opened one does not.
  bool _remoteDescribed;

  /// The kind each sender was created for, so the audio one is still
  /// recognisable once its track has been taken off.
  final Map<FakeRtpSender, String> _kinds = {};

  /// The Dart-side cache flutter_webrtc keeps, updated only by its native
  /// state events.
  RTCSignalingState signalingStateValue = RTCSignalingState.RTCSignalingStateStable;

  /// What the native side reports when asked directly; null means the cache
  /// is current. Set it to model the cache lagging behind setLocalDescription.
  RTCSignalingState? nativeSignalingStateValue;

  @override
  RTCSignalingState get signalingState => signalingStateValue;
  @override
  Future<RTCSignalingState> getSignalingState() async => nativeSignalingStateValue ?? signalingState;
  @override
  Future<RTCSessionDescription?> getLocalDescription() async =>
      localDescriptions.isEmpty ? null : localDescriptions.last;
  @override
  Future<RTCSessionDescription?> getRemoteDescription() async =>
      remoteDescriptions.isEmpty ? null : remoteDescriptions.last;

  /// How many times ICE was restarted on this connection.
  int iceRestarts = 0;
  @override
  Future<void> restartIce() async => iceRestarts++;
  @override
  Future<RTCSessionDescription> createOffer([Map<String, dynamic>? constraints]) async {
    offerConstraints.add(constraints);
    await offerGate?.future;
    if (offerError case final error?) throw error;
    return RTCSessionDescription(offerSdp, 'offer');
  }

  /// What [createOffer] throws, to model an offer the platform cannot make.
  Object? offerError;

  /// The constraints of every [createOffer], in order.
  final List<Map<String, dynamic>?> offerConstraints = [];

  /// Holds offer creation so a test can end or hold the call while it awaits native SDP.
  Completer<void>? offerGate;

  /// What [createOffer] returns.
  final String offerSdp;

  /// What [createAnswer] returns.
  final String answerSdp;

  static const _minimalSdp = 'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\n';
  int closes = 0;

  /// Where the close is recorded, so that a test can see in which order the
  /// side effects of a state change ran.
  List<String>? order;
  final List<FakeRtpSender> _senders = [];
  final List<MediaStreamTrack> addedTracks = [];
  final List<RTCSessionDescription> remoteDescriptions = [];
  final List<RTCSessionDescription> localDescriptions = [];
  final List<RTCIceCandidate> candidates = [];

  /// The senders as the bloc sees them; the audio one is first when seeded.
  List<FakeRtpSender> get fakeSenders => List.unmodifiable(_senders);

  @override
  Function(RTCIceCandidate candidate)? onIceCandidate;

  @override
  Function(RTCIceGatheringState state)? onIceGatheringState;

  @override
  Function(RTCPeerConnectionState state)? onConnectionState;

  // The call peer connection manager wires every callback a connection has;
  // these are taken and never fired, as the fake raises no media events of
  // its own. A test that needs one of them fires it through the field.
  @override
  Function(RTCSignalingState state)? onSignalingState;

  @override
  Function(RTCIceConnectionState state)? onIceConnectionState;

  @override
  Function(MediaStream stream)? onAddStream;

  @override
  Function(MediaStream stream)? onRemoveStream;

  @override
  Function(MediaStream stream, MediaStreamTrack track)? onAddTrack;

  @override
  Function(MediaStream stream, MediaStreamTrack track)? onRemoveTrack;

  @override
  Function(RTCDataChannel channel)? onDataChannel;

  @override
  Function()? onRenegotiationNeeded;

  @override
  Function(RTCTrackEvent event)? onTrack;

  @override
  RTCPeerConnectionState? connectionState;

  @override
  Future<void> close() async {
    closes++;
    order?.add('peer connection closed');
  }

  @override
  Future<void> dispose() async {}

  @override
  Future<List<RTCRtpSender>> getSenders() async => List.of(_senders);

  /// Kept per sender, not built on demand: a real connection hands out the
  /// same transceiver every time, and so the same receiver track. A fresh one
  /// per call would hide anything done to what is heard.
  final Map<FakeRtpSender, FakeRtpTransceiver> _transceivers = {};

  /// The transceivers as the application sees them, in sender order.
  List<FakeRtpTransceiver> get fakeTransceivers {
    final transceivers = <FakeRtpTransceiver>[];
    for (final sender in _senders) {
      final transceiver = _transceivers[sender] ??= FakeRtpTransceiver(
        sender: sender,
        kind: _kinds[sender] ?? sender.track?.kind ?? 'audio',
      );
      if (_remoteDescribed) transceiver.receiver.describe();
      transceivers.add(transceiver);
    }
    return transceivers;
  }

  @override
  Future<List<RTCRtpTransceiver>> getTransceivers() async => fakeTransceivers;

  @override
  Future<List<RTCRtpSender>> get senders => getSenders();

  @override
  Future<RTCRtpSender> addTrack(MediaStreamTrack track, [MediaStream? stream]) async {
    addedTracks.add(track);
    final sender = FakeRtpSender(track);
    _kinds[sender] = track.kind ?? 'audio';
    _senders.add(sender);
    return sender;
  }

  @override
  Future<void> setRemoteDescription(RTCSessionDescription description) async {
    remoteDescriptions.add(description);
    _remoteDescribed = true;
  }

  @override
  Future<RTCSessionDescription> createAnswer([Map<String, dynamic>? constraints]) async =>
      RTCSessionDescription(answerSdp, 'answer');

  @override
  Future<void> setLocalDescription(RTCSessionDescription description) async {
    localDescriptions.add(description);
    // A rollback takes the connection back to stable, as on a real one.
    if (description.type == 'rollback') {
      nativeSignalingStateValue = null;
      signalingStateValue = RTCSignalingState.RTCSignalingStateStable;
    }
  }

  @override
  Future<void> addCandidate(RTCIceCandidate candidate) async {
    candidates.add(candidate);
  }
}

class FakeRtpTransceiver extends Fake implements RTCRtpTransceiver {
  FakeRtpTransceiver({required this.sender, required String kind}) : receiver = FakeRtpReceiver(kind);

  @override
  final RTCRtpSender sender;

  @override
  final FakeRtpReceiver receiver;

  /// The line's place in the SDP; empty until an offer carried the line.
  @override
  String mid = '0';

  /// An established call sends and receives on every transceiver until the
  /// bloc turns one; [directions] keeps every turn.
  TransceiverDirection direction = TransceiverDirection.SendRecv;
  final List<TransceiverDirection> directions = [];

  /// Whether the transceiver was stopped: it sends and receives nothing any more.
  @override
  bool stoped = false;

  /// How many times the direction was read.
  int directionReads = 0;

  @override
  Future<TransceiverDirection> getDirection() async {
    directionReads++;
    return direction;
  }

  @override
  Future<void> setDirection(TransceiverDirection direction) async {
    this.direction = direction;
    directions.add(direction);
  }

  /// What the last offer and answer settled on; a far end that refused the line leaves it
  /// inactive, and a line no answer has covered yet has none (`null`).
  TransceiverDirection? negotiatedDirection = TransceiverDirection.SendRecv;

  @override
  Future<TransceiverDirection?> getCurrentDirection() async => negotiatedDirection;
}

class FakeRtpReceiver extends Fake implements RTCRtpReceiver {
  FakeRtpReceiver(this._kind);

  final String _kind;

  FakeMediaStreamTrack? _track;

  @override
  FakeMediaStreamTrack? get track => _track;

  /// A remote description has arrived: from now on the receiver has a track,
  /// and always the same one.
  void describe() => _track ??= FakeMediaStreamTrack(kind: _kind, id: 'remote-$_kind');
}

class FakeRtpSender extends Fake implements RTCRtpSender {
  FakeRtpSender(this._track);

  MediaStreamTrack? _track;

  /// Every track put on the sender since it was created, `null` included.
  final List<MediaStreamTrack?> replaced = [];

  /// While set, [replaceTrack] records the request and then waits for this to
  /// complete before taking effect - so a test can read what else has already
  /// happened while the sender is still being changed.
  Completer<void>? gate;

  /// The streams the sender was tied to by [setStreams], last call only.
  List<MediaStream>? streams;

  @override
  Future<void> setStreams(List<MediaStream> streams) async => this.streams = List.of(streams);

  /// What [replaceTrack] throws, to model a track the sender refuses; the track stays as it was.
  Object? replaceError;

  @override
  MediaStreamTrack? get track => _track;

  /// The tones sent on this sender, in order.
  final FakeDtmfSender dtmf = FakeDtmfSender();

  @override
  RTCDTMFSender get dtmfSender => dtmf;

  @override
  Future<void> replaceTrack(MediaStreamTrack? track) async {
    replaced.add(track);
    await gate?.future;
    if (replaceError case final error?) throw error;
    _track = track;
  }
}

class FakeDtmfSender extends Fake implements RTCDTMFSender {
  /// Every tone string passed to [insertDTMF].
  final List<String> tones = [];

  /// When set, the next [insertDTMF] throws it instead of sending, as the
  /// plugin does when its sender cannot send DTMF.
  PlatformException? failNext;

  @override
  Future<void> insertDTMF(String tones, {int duration = 100, int interToneGap = 70}) async {
    final failure = failNext;
    failNext = null;
    if (failure != null) throw failure;
    this.tones.add(tones);
  }
}

class FakeMediaStreamTrack extends Fake implements MediaStreamTrack {
  FakeMediaStreamTrack({required this.kind, required this.id});

  @override
  final String? kind;

  @override
  final String? id;

  @override
  bool enabled = true;

  bool stopped = false;

  @override
  Future<void> stop() async {
    stopped = true;
  }
}

class FakeMediaStream extends Fake implements MediaStream {
  FakeMediaStream(this.id, {required List<MediaStreamTrack> tracks}) : _tracks = tracks;

  @override
  final String id;

  final List<MediaStreamTrack> _tracks;

  @override
  List<MediaStreamTrack> getTracks() => List.of(_tracks);

  @override
  List<MediaStreamTrack> getAudioTracks() => _tracks.where((track) => track.kind == 'audio').toList();

  @override
  List<MediaStreamTrack> getVideoTracks() => _tracks.where((track) => track.kind == 'video').toList();

  @override
  Future<void> addTrack(MediaStreamTrack track, {bool addToNative = true}) async => _tracks.add(track);

  @override
  Future<void> removeTrack(MediaStreamTrack track, {bool removeFromNative = true}) async => _tracks.remove(track);

  @override
  Future<void> dispose() async {}
}

/// Hands out fake streams the way [DefaultUserMediaBuilder] does: every
/// stream is new, but they all carry the SAME microphone track, reference
/// counted, and the last release stops it.
///
/// Modelling this is the point of the fake. The app captures one microphone
/// and lends it to every call and to the conference room, so anything that
/// mutes or stops that track affects all of them at once - a fake handing out
/// a track per call turns an app-wide defect into correct-looking per-call
/// behaviour.
class FakeUserMediaBuilder extends Fake implements UserMediaBuilder {
  final List<FakeMediaStream> built = [];
  final List<MediaStream> released = [];

  /// The one microphone, as the device has one.
  final FakeMediaStreamTrack microphone = FakeMediaStreamTrack(kind: 'audio', id: 'mic');
  int _references = 0;

  /// Whether the microphone is still captured; the last release stops it.
  bool get microphoneLive => !microphone.stopped;

  /// Whether a camera track is handed out turned on; off stands for the
  /// shared camera a call has turned off.
  bool cameraEnabled = true;

  /// Which camera each build asked for, in order.
  final List<bool?> frontCameras = [];

  /// What a build fails with - no permission, a camera in use; `null` builds.
  Object? buildError;

  @override
  Future<MediaStream> build({required bool video, bool? frontCamera, bool allowAudioFallback = false}) async {
    frontCameras.add(frontCamera);
    if (buildError case final error?) throw error;
    return buildSync(video: video);
  }

  /// [build] without the await, for seeding a call.
  FakeMediaStream buildSync({bool video = false}) {
    final stream = FakeMediaStream(
      'media-${built.length}',
      tracks: [
        microphone,
        if (video) FakeMediaStreamTrack(kind: 'video', id: 'cam-${built.length}')..enabled = cameraEnabled,
      ],
    );
    _references++;
    built.add(stream);
    return stream;
  }

  @override
  Future<void> release(MediaStream stream) async {
    released.add(stream);
    if (--_references <= 0) microphone.stopped = true;
  }

  /// Every camera taken off a stream, stopped as the one holder let it go.
  final List<FakeMediaStreamTrack> camerasReleased = [];

  /// Every camera opened for a stream that had none.
  final List<FakeMediaStreamTrack> camerasOpened = [];

  /// Which camera each of those openings asked for, in order ([frontCameras] is the builds').
  final List<bool?> reopenFrontCameras = [];

  /// What opening a camera fails with; `null` opens one.
  Object? cameraError;

  /// Takes the camera off [stream] and stops it unless another stream this builder made still
  /// holds it, as the real builder's pool of shared tracks does.
  @override
  Future<void> releaseVideoTrack(MediaStream stream) async {
    for (final track in stream.getVideoTracks()) {
      await stream.removeTrack(track);
      final heldElsewhere = built.any(
        (other) => !identical(other, stream) && other.getVideoTracks().any((it) => it.id == track.id),
      );
      if (heldElsewhere) continue;
      await track.stop();
      if (track is FakeMediaStreamTrack) camerasReleased.add(track);
    }
  }

  @override
  Future<MediaStreamTrack?> ensureVideoTrack(MediaStream stream, {bool? frontCamera}) async {
    final existing = stream.getVideoTracks().firstOrNull;
    if (existing != null) return existing;
    reopenFrontCameras.add(frontCamera);
    if (cameraError case final error?) throw error;
    final camera = FakeMediaStreamTrack(kind: 'video', id: 'cam-opened-${camerasOpened.length}');
    camerasOpened.add(camera);
    await stream.addTrack(camera);
    return camera;
  }
}

/// Creates [FakePeerConnection]s and keeps them, in order.
class FakePeerConnectionFactory implements PeerConnectionFactory {
  final List<FakePeerConnection> created = [];

  /// The offer every connection made from now on creates; null for the
  /// connection's own minimal one.
  String? offerSdp;

  /// Where the connections record what they were closed for, so that a test
  /// can see in which order the side effects of a state change ran.
  List<String>? order;

  /// What every connection made from now on throws from createOffer.
  Object? offerError;

  /// The answer every connection made from now on creates; null for the
  /// connection's own minimal one.
  String? answerSdp;

  @override
  Future<RTCPeerConnection> create([
    Map<String, dynamic> configuration = const {},
    Map<String, dynamic> constraints = const {},
  ]) async {
    final peerConnection = FakePeerConnection(offerSdp: offerSdp, answerSdp: answerSdp);
    peerConnection.order = order;
    peerConnection.offerError = offerError;
    created.add(peerConnection);
    return peerConnection;
  }
}

class RecordingCallErrorReporter implements CallErrorReporter {
  final List<Object> errors = [];

  @override
  void handle(Object error, StackTrace? stack, String context) => errors.add(error);
}

class _FakeCallkeepPlatform extends WebtritCallkeepPlatform {
  @override
  Future<void> stopRingbackSound() async {}
}

class _FakeCallLogsRepository extends Fake implements CallLogsRepository {
  _FakeCallLogsRepository(this._added);

  final List<NewCall> _added;

  @override
  Future<void> add(NewCall call) async => _added.add(call);
}

class _FakePresenceInfoRepository extends Fake implements PresenceInfoRepository {
  @override
  Future<void> setInitialPresenceInfo(List<PresenceInfo> presenceInfos) async {}
}

class _FakeDialogInfoRepository extends Fake implements DialogInfoRepository {
  @override
  Future<void> setInitialDialogInfo(List<DialogInfo> dialogInfo) async {}
}

/// Counts the requests to send the presence settings again.
class FakePresenceSettingsRepository extends Fake implements PresenceSettingsRepository {
  int resets = 0;

  @override
  void resetLastSettingsSync() => resets++;
}

/// Records the termination requests the bloc queues for a later handshake.
class FakeQueuedTerminationRequestsRepository extends Fake implements QueuedTerminationRequestsRepository {
  final Map<String, QueuedTerminationRequest> requests = {};

  /// Keyed by [QueuedTerminationRequest.key], as the real repository answers; [requests] is
  /// kept by call id for the tests' convenience.
  @override
  Map<String, QueuedTerminationRequest> get getAll =>
      Map.unmodifiable({for (final request in requests.values) request.key: request});

  @override
  void put(QueuedTerminationRequest request) => requests[request.callId] = request;

  @override
  void remove(QueuedTerminationRequest request) => requests.remove(request.callId);
}

/// The native connections [FakeCallkeep] reports. None by default: what the
/// plugin reports on iOS, and on Android while nothing is up; a test overrides
/// the reads to stage the connections it needs.
class FakeConnections {
  Future<CallkeepConnection?> getConnection(String callId) async => null;

  Future<List<CallkeepConnection>> getConnections() async => const [];
}

class _FakeContactResolver extends Fake implements ContactResolver {
  @override
  Future<Contact?> resolve(String? number) async => null;
}

/// The network as the bloc reads it at its start: on Wi-Fi, and never changing.
class _FakeConnectivityService extends Fake implements ConnectivityService {
  @override
  ConnectivityResult get currentConnectivityResult => ConnectivityResult.wifi;

  @override
  Stream<ConnectivityResult> get connectivityResultStream => const Stream.empty();
}

/// The platform side of a screen share, recorded: what was asked of it, in order, and what it
/// answers. The consent can be held open with [consentGate], as the system dialog is.
class FakeScreenCapturer implements ScreenCapturer {
  /// Whether the phone can share at all; off stands for iOS.
  @override
  bool isSupported = true;

  /// What the person answers to the consent.
  bool consent = true;

  /// While set, the consent waits for it, as the dialog waits for the person.
  Completer<void>? consentGate;

  /// What the consent throws, once it is answered.
  Object? consentError;

  /// What starting the service throws: the system refusing it.
  Object? serviceError;

  /// While set, the capture waits for it, as `getDisplayMedia` takes its time.
  Completer<void>? captureGate;

  /// What the capture throws.
  Object? captureError;

  /// Every step asked for, in order.
  final List<String> steps = [];

  /// Whether the service runs.
  bool serviceRunning = false;

  /// The capture last handed out, to check it was released.
  FakeMediaStream? lastCapture;

  int _captures = 0;
  final _ended = StreamController<void>.broadcast();

  /// The capture ends outside the app: the notification's Stop, or the system's.
  void endOutside() => _ended.add(null);

  @override
  Future<bool> requestConsent() async {
    steps.add('consent');
    await consentGate?.future;
    if (consentError case final error?) throw error;
    return consent;
  }

  @override
  Future<void> startService() async {
    steps.add('start service');
    if (serviceError case final error?) throw error;
    serviceRunning = true;
  }

  @override
  Future<void> stopService() async {
    steps.add('stop service');
    serviceRunning = false;
  }

  @override
  Future<MediaStream> capture() async {
    steps.add('capture');
    await captureGate?.future;
    if (captureError case final error?) throw error;
    _captures++;
    return lastCapture = FakeMediaStream(
      'screen-$_captures',
      tracks: [FakeMediaStreamTrack(kind: 'video', id: 'screen-$_captures')],
    );
  }

  @override
  Stream<void> get endedOutside => _ended.stream;
}
