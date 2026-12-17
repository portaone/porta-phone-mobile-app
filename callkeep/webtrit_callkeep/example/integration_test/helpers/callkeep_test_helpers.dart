import 'dart:async';

import 'package:webtrit_callkeep/webtrit_callkeep.dart';

// ---------------------------------------------------------------------------
// Shared fixtures
// ---------------------------------------------------------------------------

const kTestOptions = CallkeepOptions(
  ios: CallkeepIOSOptions(
    localizedName: 'Integration Tests',
    maximumCallGroups: 2,
    maximumCallsPerCallGroup: 1,
    supportedHandleTypes: {CallkeepHandleType.number},
  ),
  android: CallkeepAndroidOptions(),
);

const kTestHandle1 = CallkeepHandle.number('380000000000');
const kTestHandle2 = CallkeepHandle.number('380000000001');

/// How long each file's tearDown fixture waits after `Callkeep.tearDown()`, with the delegate
/// already detached, before the next test attaches its own.
///
/// On Android `tearDown()` resolves on the TearDownComplete ack from `:callkeep_core` and the main
/// process then forgets the per-call guards that suppress the HungUp broadcasts of the calls it
/// ended. Those broadcasts travel apart from the ack; one that lands after it becomes a
/// performEndCall and a didDeactivateAudioSession. Inside this window they reach no delegate;
/// after it, the next test's. Nothing observable marks the last of them, so this stays a fixed
/// wait rather than a condition.
const kTearDownSettle = Duration(milliseconds: 300);

var _testIdCounter = 0;
String nextTestId([String prefix = 'test']) => '$prefix-${_testIdCounter++}';

// ---------------------------------------------------------------------------
// Recording delegate
// ---------------------------------------------------------------------------

class RecordingDelegate implements CallkeepDelegate {
  // call-action lists
  final List<String> startCallIds = [];
  final List<String> answerCallIds = [];
  final List<String> endCallIds = [];

  /// Who ended each call in [endCallIds], as the last performEndCall said.
  final Map<String, CallkeepEndedBy> endedByOf = {};

  final List<({String callId, bool onHold})> holdEvents = [];
  final List<({String callId, bool muted})> muteEvents = [];
  final List<({String callId, String key})> dtmfEvents = [];
  final List<({String callId, String? groupWithCallId})> callGroupEvents = [];
  final List<({String callId, CallkeepAudioDevice device})> audioDeviceEvents = [];
  final List<({String callId, List<CallkeepAudioDevice> devices})> audioDevicesUpdateEvents = [];

  // audio session tracking
  int activateAudioSessionCount = 0;
  int deactivateAudioSessionCount = 0;

  // push-incoming tracking
  final List<({String callId, CallkeepIncomingCallError? error})> pushIncomingEvents = [];
  List<({String callId, CallkeepIncomingCallError? error})> get didPushEvents => pushIncomingEvents;

  // per-call-action callbacks
  void Function(String callId)? onPerformStartCall;
  void Function(String callId)? onPerformAnswerCall;
  void Function(String callId)? onPerformEndCall;
  void Function(String callId, bool onHold)? onPerformSetHeld;
  void Function(String callId, bool muted)? onPerformSetMuted;
  void Function(String callId, String key)? onPerformSendDTMF;
  void Function(String callId, CallkeepAudioDevice device)? onPerformAudioDeviceSet;
  void Function(String callId, List<CallkeepAudioDevice> devices)? onPerformAudioDevicesUpdate;

  // audio-session + push callbacks
  void Function()? onDidActivateAudioSession;
  void Function()? onDidDeactivateAudioSession;
  void Function(String callId, CallkeepIncomingCallError? error)? onDidPushIncomingCall;

  // injectable overrides - replace the default Future<bool> implementation
  Future<bool> Function(String callId)? performAnswerCallOverride;
  Future<bool> Function(String callId, CallkeepEndedBy endedBy)? performEndCallOverride;

  @override
  void continueStartCallIntent(CallkeepHandle handle, String? displayName, bool video) {}

  @override
  void didPresentIncomingCall(
    CallkeepHandle handle,
    String? displayName,
    bool video,
    String callId,
    CallkeepIncomingCallError? error,
  ) {
    pushIncomingEvents.add((callId: callId, error: error));
    onDidPushIncomingCall?.call(callId, error);
  }

  @override
  void didActivateAudioSession() {
    activateAudioSessionCount++;
    onDidActivateAudioSession?.call();
  }

  @override
  void didDeactivateAudioSession() {
    deactivateAudioSessionCount++;
    onDidDeactivateAudioSession?.call();
  }

  @override
  void didReset() {}

  @override
  Future<bool> performStartCall(String callId, CallkeepHandle handle, String? displayName, bool video) {
    startCallIds.add(callId);
    onPerformStartCall?.call(callId);
    return Future.value(true);
  }

  @override
  Future<bool> performAnswerCall(String callId) {
    if (performAnswerCallOverride != null) return performAnswerCallOverride!(callId);
    answerCallIds.add(callId);
    onPerformAnswerCall?.call(callId);
    return Future.value(true);
  }

  @override
  Future<bool> performEndCall(String callId, CallkeepEndedBy endedBy) {
    if (performEndCallOverride != null) return performEndCallOverride!(callId, endedBy);
    endCallIds.add(callId);
    endedByOf[callId] = endedBy;
    onPerformEndCall?.call(callId);
    return Future.value(true);
  }

  @override
  Future<bool> performSetHeld(String callId, bool onHold) {
    holdEvents.add((callId: callId, onHold: onHold));
    onPerformSetHeld?.call(callId, onHold);
    return Future.value(true);
  }

  @override
  Future<bool> performSetMuted(String callId, bool muted) {
    muteEvents.add((callId: callId, muted: muted));
    onPerformSetMuted?.call(callId, muted);
    return Future.value(true);
  }

  @override
  Future<bool> performSendDTMF(String callId, String key) {
    dtmfEvents.add((callId: callId, key: key));
    onPerformSendDTMF?.call(callId, key);
    return Future.value(true);
  }

  @override
  Future<bool> performSetCallGroup(String callId, String? groupWithCallId) {
    callGroupEvents.add((callId: callId, groupWithCallId: groupWithCallId));
    return Future.value(true);
  }

  @override
  Future<bool> performAudioDeviceSet(String callId, CallkeepAudioDevice device) {
    audioDeviceEvents.add((callId: callId, device: device));
    onPerformAudioDeviceSet?.call(callId, device);
    return Future.value(true);
  }

  @override
  Future<bool> performAudioDevicesUpdate(String callId, List<CallkeepAudioDevice> devices) {
    audioDevicesUpdateEvents.add((callId: callId, devices: devices));
    onPerformAudioDevicesUpdate?.call(callId, devices);
    return Future.value(true);
  }
}

// ---------------------------------------------------------------------------
// Async helpers
// ---------------------------------------------------------------------------

Future<T> waitFor<T>(
  Future<T> future, {
  String label = 'callback',
  Duration timeout = const Duration(seconds: 10),
}) {
  return future.timeout(
    timeout,
    onTimeout: () => throw TimeoutException('$label did not fire within timeout'),
  );
}

Future<CallkeepConnection?> waitForConnection(
  String callId, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final conn = await Callkeep().getConnection(callId);
    if (conn != null) return conn;
    await Future.delayed(const Duration(milliseconds: 100));
  }
  return null;
}

/// Polls getConnection until it returns [state] or [timeout] expires; null on timeout.
///
/// State transitions in :callkeep_core (e.g. hold) are async, so reading the state right after
/// issuing the command is not reliable.
Future<CallkeepConnection?> waitForConnectionState(
  String callId,
  CallkeepConnectionState state, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final conn = await Callkeep().getConnection(callId);
    if (conn?.state == state) return conn;
    await Future.delayed(const Duration(milliseconds: 100));
  }
  return null;
}

/// Whether a second concurrent incoming call was taken by the device.
///
/// Some devices refuse a second self-managed call (OEM limits, or MAX_RINGING_CALLS while the
/// first still counts as ringing). The refusal usually comes back as the report's error, which
/// answers at once; otherwise the connection either appears or is left disconnected.
Future<bool> secondCallAccepted(String callId, CallkeepIncomingCallError? reportError) async {
  if (reportError != null) return false;
  final conn = await waitForConnection(callId);
  return conn != null && conn.state != CallkeepConnectionState.stateDisconnected;
}

Future<void> waitForConnectionGone(
  String callId, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  // A disconnected connection is left in the native ConnectionManager map until tearDown, so
  // getConnection() never returns null for it - treat stateDisconnected as "gone" too, otherwise
  // this just sleeps the full timeout without observing anything.
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final conn = await Callkeep().getConnection(callId);
    if (conn == null || conn.state == CallkeepConnectionState.stateDisconnected) return;
    await Future.delayed(const Duration(milliseconds: 100));
  }
}

/// How long Telecom may keep a call ringing after the plugin's connection disconnected it.
///
/// Telecom lets an app ring one self-managed call at a time and refuses the next one
/// (CREATE_CONNECTION_FAILED, reported to Dart as callRejectedBySystem) while the last still
/// counts as ringing. On a Samsung SM-G525F (Android 14) Telecom still held an ended call as
/// RINGING about 200 ms after the connection was DISCONNECTED, and a report of the same id in
/// that window was refused. Nothing of Telecom's own list reaches Dart, so this is a wait,
/// not a condition.
const kTelecomRingingRelease = Duration(seconds: 1);

/// Reports a new incoming call under a fresh id and returns that id once Telecom took it.
///
/// A call the previous test left ringing can still count in Telecom after that test's tearDown
/// (on a Samsung SM-G525F, Android 14, a ringing call was dropped 1.4 s after the tearDown), and
/// Telecom then refuses this one as a second ringing call (callRejectedBySystem). Such a refusal
/// is retried under a new id - an id Telecom refused is not reported again - a few times; any
/// other error, or a refusal that lasts, fails the test.
Future<String> reportRingingCall(Callkeep callkeep, {String displayName = 'Call'}) async {
  CallkeepIncomingCallError? err;
  for (var attempt = 0; attempt < 4; attempt++) {
    if (attempt > 0) await Future.delayed(const Duration(milliseconds: 500));
    final id = nextTestId();
    err = await callkeep.reportNewIncomingCall(id, kTestHandle1, displayName: displayName);
    if (err == null) return id;
    if (err != CallkeepIncomingCallError.callRejectedBySystem) break;
  }
  throw StateError('reportNewIncomingCall failed: $err');
}

/// Ends a ringing [callId] and waits until Telecom has let it go, so that a call reported next
/// in the same test is not refused as a second ringing call (see [kTelecomRingingRelease]).
Future<void> endRingingCall(Callkeep callkeep, RecordingDelegate delegate, String callId) async {
  final previous = delegate.onPerformEndCall;
  final latch = Completer<void>();
  delegate.onPerformEndCall = (cid) {
    previous?.call(cid);
    if (cid == callId && !latch.isCompleted) latch.complete();
  };
  await callkeep.endCall(callId);
  await waitFor(latch.future, label: 'performEndCall $callId');
  delegate.onPerformEndCall = previous;
  await waitForConnectionGone(callId);
  await Future.delayed(kTelecomRingingRelease);
}
