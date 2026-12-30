// ignore_for_file: avoid_positional_boolean_parameters, one_member_abstracts

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/common/callkeep.pigeon.dart',
    kotlinOut: 'android/src/main/kotlin/com/webtrit/callkeep/Generated.kt',
    kotlinOptions: KotlinOptions(package: 'com.webtrit.callkeep'),
  ),
)
class PIOSOptions {
  late String localizedName;
  late String? ringtoneSound;
  late String? ringbackSound;
  late String? iconTemplateImageAssetName;
  late int maximumCallGroups;
  late int maximumCallsPerCallGroup;
  late bool? supportsHandleTypeGeneric;
  late bool? supportsHandleTypePhoneNumber;
  late bool? supportsHandleTypeEmailAddress;
  late bool supportsVideo;
  late bool includesCallsInRecents;
  late bool driveIdleTimerDisabled;
}

class PAndroidOptions {
  late String? ringtoneSound;
  late String? ringbackSound;
  late bool? incomingCallFullScreen;

  /// Timeout in milliseconds before an unanswered incoming call (STATE_RINGING) is
  /// automatically disconnected. When null the native default is used.
  late int? incomingCallTimeoutMs;

  /// Timeout in milliseconds before an unanswered outgoing call (STATE_DIALING) is
  /// automatically disconnected. When null the native default is used.
  late int? outgoingCallTimeoutMs;

  /// Absolute path to a file where native logs will be written directly.
  /// When set, all Log.d/i/w/e calls are appended to this file regardless
  /// of whether the Flutter delegate is registered.
  late String? logFilePath;

  /// What happens to an incoming call reported while another incoming call rings. Null leaves the
  /// value set before (or the default, queue) in place.
  late PIncomingCallWhileRinging? incomingCallWhileRinging;
}

enum PIncomingCallWhileRinging { queue, reject }

class POptions {
  late PIOSOptions ios;
  late PAndroidOptions android;
}

class PAudioDevice {
  late PAudioDeviceType type;
  late String? id;
  late String? name;
}

enum PCallkeepPermission { readPhoneState, readPhoneNumbers }

enum PSpecialPermissionStatusTypeEnum { denied, granted, unknown }

class PPermissionResult {
  late PCallkeepPermission permission;
  late PSpecialPermissionStatusTypeEnum status;
}

enum PCallkeepAndroidBatteryMode { unrestricted, optimized, restricted, unknown }

enum PCallkeepAndroidCallDeliveryMode { telecom, standalone, unknown }

enum PHandleTypeEnum { generic, number, email }

enum PCallInfoConsts { uuid, dtmf, isVideo, number, name }

class PHandle {
  late PHandleTypeEnum type;
  late String value;
}

enum PEndCallReasonEnum {
  failed,
  remoteEnded,
  unanswered,
  answeredElsewhere,
  declinedElsewhere,
  missed,
  missedWhileConnecting,
  declinedByUser,
}

// TODO: See https://github.com/flutter/flutter/issues/87307
class PEndCallReason {
  late PEndCallReasonEnum value;
}

enum PAudioDeviceType { earpiece, speaker, bluetooth, wiredHeadset, streaming, unknown }

enum PIncomingCallErrorEnum {
  unknown,
  unentitled,
  callIdAlreadyExists,
  callIdAlreadyExistsAndAnswered,
  callIdAlreadyTerminated,
  filteredByDoNotDisturb,
  filteredByBlockList,
  internal,

  /// Android only.
  ///
  /// Telecom rejected the incoming call registration via
  /// `onCreateIncomingConnectionFailed` (i.e. without ever calling
  /// `onCreateIncomingConnection`).
  ///
  /// **When this happens**: Android does not allow two self-managed calls to be
  /// simultaneously in RINGING state. If a call is already ringing, Telecom
  /// rejects every subsequent incoming self-managed call. This is standard
  /// AOSP behaviour (observed on stock Pixel devices running Android 11+), not
  /// an OEM-specific restriction. Some vendors (Huawei, certain MediaTek OEMs)
  /// apply the same rejection even when the first call is already ACTIVE.
  ///
  /// **Consequences for the app**:
  /// - The call was never confirmed to Flutter, so `performEndCall` will NOT
  ///   fire for this call ID.
  /// - The app must send the appropriate signaling (e.g. SIP BYE) to the
  ///   server itself upon receiving this error, without waiting for
  ///   `performEndCall`.
  callRejectedBySystem,
}

// TODO: See https://github.com/flutter/flutter/issues/87307
class PIncomingCallError {
  late PIncomingCallErrorEnum value;
}

enum PCallRequestErrorEnum {
  unknown,
  unentitled,
  unknownCallUuid,
  callUuidAlreadyExists,
  maximumCallGroupsReached,
  internal,
  emergencyNumber,

  /// Android only.
  ///
  /// Triggered when the phone is not registered as a self-managed
  /// [PhoneAccount]. As a result, the `ConnectionService` cannot create
  /// a connection, and the system throws an exception such as
  /// `CALL_PHONE permission required to place calls`, because it attempts
  /// to use the GSM dialer instead of VoIP.
  selfManagedPhoneAccountNotRegistered,

  /// Android only.
  ///
  /// Occurs when the outgoing/incoming call request times out because the
  /// system TelecomManager failed to bind to the ConnectionService or provide
  /// a response within the expected timeframe.
  ///
  /// Typical causes:
  /// - Zombie State: After an app crash or OS kill, TelecomManager might
  ///   retain a stale binder connection to the previous (dead) process.
  /// - Stale Binding: The system assumes the PhoneAccount is active but
  ///   fails to trigger `onCreateOutgoingConnection`.
  /// - Cold Start Latency: On certain vendors (e.g., Itel, Android One),
  ///   the OS may deadlock or time out during service binding after a cold start.
  timeout,

  /// The active call backend cannot group calls at the OS level.
  ///
  /// Grouping is a presentation concern: the calls themselves keep working, the
  /// system simply shows them separately. Callers are expected to log this and
  /// carry on rather than tear the calls down.
  callGroupingNotSupported,

  /// The call is a member of a call group, and a member is never held on its own.
  ///
  /// Hold is refused rather than performed: the calls of a group are one thing
  /// to the OS, and holding one of them would leave the group with a member
  /// nobody can hear. Ungroup first, then hold.
  callIsGrouped,
}

// TODO: See https://github.com/flutter/flutter/issues/87307
class PCallRequestError {
  late PCallRequestErrorEnum value;
}

enum PCallkeepLifecycleEvent { onCreate, onStart, onResume, onPause, onStop, onDestroy, onAny }

class PCallkeepIncomingCallData {
  late String callId;
  late PHandle? handle;
  late String? displayName;
  late bool hasVideo;
}

class PCallkeepServiceStatus {
  late PCallkeepLifecycleEvent lifecycleEvent;
}

enum PCallkeepConnectionState {
  stateInitializing,
  stateNew,
  stateRinging,
  stateDialing,
  stateActive,
  stateHolding,
  stateDisconnected,
  statePullingCall,
}

enum PCallkeepDisconnectCauseType {
  unknown,
  error,
  local,
  remote,
  canceled,
  missed,
  rejected,
  busy,
  restricted,
  other,
  connectionManagerNotSupported,
  answeredElsewhere,
  callPulled,
}

/// Who ended a call: the user on this device (the system call UI, the notification, or an
/// end the app asked for on the user's behalf), the app on its own, or the platform (a ring
/// timeout, a refused connection) - the last one also when the initiator is not known.
enum PEndedByEnum { user, app, system }

class PCallkeepDisconnectCause {
  late PCallkeepDisconnectCauseType type;
  late String? reason;
}

class PCallkeepConnection {
  late String callId;
  late PCallkeepConnectionState state;
  late PCallkeepDisconnectCause disconnectCause;
}

// TODO: drop the transport-bound "PushNotification" from these two host API names — callkeep
// should not encode whether a call arrives via push or signaling. Rename here, regenerate pigeon
// (flutter pub run pigeon --input pigeons/callkeep.messages.dart) and update references:
//   PHostBackgroundPushNotificationIsolateBootstrapApi -> PHostBackgroundIsolateBootstrapApi
//   PHostBackgroundPushNotificationIsolateApi          -> PHostBackgroundIsolateApi
@HostApi()
abstract class PHostBackgroundPushNotificationIsolateBootstrapApi {
  /// Registers the Dart entry points a push session is started with: [callbackDispatcher]
  /// boots the background isolate, [onNotificationSync] is the session callback the plugin
  /// hands the call to and waits on. Both are stored natively, so a push that arrives with
  /// the app dead can start a session; the incoming-call service stays up until that
  /// callback's future completes and stops itself afterwards.
  @async
  void initializePushNotificationCallback({required int callbackDispatcher, required int onNotificationSync});

  /// Presents an incoming call from the push session: the same registration the foreground
  /// bridge makes (`CallkeepCore.registerIncomingCall`), with its outcome. Null when Telecom
  /// presents the call; `callIdAlreadyExists` when another engine already holds it;
  /// `callIdAlreadyTerminated` when the app reported its end before; `callRejectedBySystem`
  /// when Telecom refused it (a second call while one rings) or the registration deadline
  /// passed, in which case the backend is asked to cancel it and the app declines it on the
  /// server.
  ///
  /// [offeredAtMs] is when the server offered the call (FCM `sentTime` of the push, epoch
  /// milliseconds), null if unknown; [offerId] is the server's identity of the offer (`offeredAt`
  /// of the push data, `offered_at` of an event the persistent socket delivered), null if it
  /// sent none: see `CallkeepCore.registerIncomingCall`.
  @async
  PIncomingCallError? reportNewIncomingCall(
    String callId,
    PHandle handle,
    String? displayName,
    bool hasVideo,
    int? offeredAtMs,
    int? offerId,
  );
}

@HostApi()
abstract class PHostBackgroundPushNotificationIsolateApi {
  /// The session reports that [callId] ended: the server hung it up, nobody answered, or it
  /// was gone before the session could see it. Callkeep ends the call in Telecom, keeps the
  /// end so that a replay or a late push cannot present the call again, and does not ask the
  /// session to end it a second time. This ends the call, not the session: the service keeps
  /// running for whatever the session still has to do.
  ///
  /// Served off the platform thread: on a cold start the main looper is busy with the app's
  /// own start for seconds, and this is the one call that must not wait for it - every
  /// second it waits is a second Telecom keeps ringing a call the caller has already hung up.
  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  @async
  void reportEndCall(String callId, PEndCallReason reason);

  /// Ends [callId] in Telecom as a server-side decline and nothing more: the service and the
  /// session keep running, and the end is not remembered as reported, so the release that
  /// follows still reaches the session as `performEndCall`. For a call the server hung up
  /// use [reportEndCall], which also keeps the call from being presented again.
  @async
  void endCall(String callId);

  /// Tears down every connection the session's controller holds, without stopping the
  /// service or ending the session. Legacy: the Dart aggregator deprecates it in favour of
  /// the per-call methods, because it leaves the incoming-call notification on screen.
  @async
  void endAllCalls();

  /// Ends [callId] in Telecom as a server-side decline and stops IncomingCallService when it
  /// shows that call. For a call the session cannot follow any more: a signaling error, or a
  /// call it never saw arrive. A call that ended on the server is reported with
  /// [reportEndCall] instead, and the service stops on its own once the session's callback
  /// future completes.
  @async
  void releaseCall(String callId);

  /// Stops IncomingCallService for [callId] and leaves the PhoneConnection alive, so the
  /// Activity can adopt it through CALL_ID_ALREADY_EXISTS_AND_ANSWERED. Not needed on the
  /// answered path any more: callkeep confirms the handoff itself ([performHandoff]) and
  /// stops the service once the session's callback future completes. Kept for an engine that
  /// ends a session by hand.
  @async
  void handoffCall(String callId);
}

@HostApi()
abstract class PHostPermissionsApi {
  @async
  PSpecialPermissionStatusTypeEnum getFullScreenIntentPermissionStatus();

  @async
  void openFullScreenIntentSettings();

  /// Status of the OEM "display pop-up windows while running in background"
  /// capability (MIUI/HyperOS `OP_BACKGROUND_START_ACTIVITY`), which gates
  /// showing the incoming-call Activity over the lock screen. Best-effort:
  /// reports granted on devices where the capability does not apply.
  @async
  PSpecialPermissionStatusTypeEnum getBackgroundActivityStartPermissionStatus();

  /// Opens the OEM permissions screen that hosts the "display pop-up windows
  /// while running in background" toggle, with a fallback to app settings.
  @async
  void openBackgroundActivityStartSettings();

  /// Status of the OEM "display pop-up windows while running in background"
  /// MIUI/HyperOS `OP_SHOW_WHEN_LOCKED` capability, which gates showing the
  /// incoming-call Activity over the lock screen. Best-effort: reports
  /// granted on devices where the capability does not apply.
  @async
  PSpecialPermissionStatusTypeEnum getShowWhenLockedPermissionStatus();

  /// Opens the OEM permissions screen that hosts the "show on lock screen"
  /// toggle, with a fallback to app settings.
  @async
  void openShowWhenLockedSettings();

  @async
  void openSettings();

  @async
  PCallkeepAndroidBatteryMode getBatteryMode();

  /// How incoming calls are delivered: Telecom `ConnectionService` vs the
  /// standalone foreground service, used when Telecom cannot host our calls -
  /// the device does not expose `android.software.telecom`, or it runs below
  /// API 26, where a self-managed `PhoneAccount` cannot be registered.
  @async
  PCallkeepAndroidCallDeliveryMode getCallDeliveryMode();

  @async
  List<PPermissionResult> requestPermissions(List<PCallkeepPermission> permissions);

  @async
  List<PPermissionResult> checkPermissionsStatus(List<PCallkeepPermission> permissions);
}

@HostApi()
abstract class PHostDiagnosticsApi {
  @async
  Map<String, Object?> getDiagnosticReport();
}

@HostApi()
abstract class PHostSoundApi {
  @async
  void playRingbackSound();

  @async
  void stopRingbackSound();
}

/// The texts of the call notifications in the language the app shows. A description carries the
/// caller's name where the marker `{callerName}` stands.
class PNotificationTexts {
  late String incomingCallTitle;
  late String incomingCallDescription;
  late String incomingVideoCallTitle;
  late String incomingVideoCallDescription;
  late String answerButton;
  late String declineButton;
  late String hangUpButton;
  late String unknownCaller;
  late String outgoingCallTitle;
  late String activeCallTitle;
  late String activeCallsTitle;
  late String queuedCallTitle;
  late String queuedCallDescription;
  late String declineRingingButton;
  late String screenShareTitle;
  late String screenShareDescription;
  late String screenShareStopButton;
}

@HostApi()
abstract class PHostNotificationTextsApi {
  /// Stores [texts] for every call notification built from now on, also in a process a push
  /// starts while the app is not running.
  void setNotificationTexts(PNotificationTexts texts);
}

@FlutterApi()
abstract class PDelegateBackgroundRegisterFlutterApi {
  @async
  void onWakeUpBackgroundHandler(
    int userCallbackHandle,
    PCallkeepServiceStatus status,
    PCallkeepIncomingCallData? callData,
  );

  @async
  void onApplicationStatusChanged(int applicationStatusCallbackHandle, PCallkeepServiceStatus status);

  @async
  void onNotificationSync(int pushNotificationSyncStatusHandle, PCallkeepIncomingCallData? callData);
}

@HostApi()
abstract class PHostApi {
  @ObjCSelector('isSetUp')
  bool isSetUp();

  @ObjCSelector('setUp:')
  @async
  void setUp(POptions options);

  @ObjCSelector('tearDown')
  @async
  void tearDown();

  /// [offeredAtMs] is when the server offered the call (epoch milliseconds), null if unknown: a
  /// call the app ended before presenting it is refused unless offered after that end.
  /// [offerId] is the server's identity of the offer, null if it sent none. It names the
  /// attempt, so that a push of the same offer after its end is refused as a late copy; the
  /// app's own report is never refused by it.
  @ObjCSelector('reportNewIncomingCall:handle:displayName:hasVideo:offeredAtMs:offerId:')
  @async
  PIncomingCallError? reportNewIncomingCall(
    String callId,
    PHandle handle,
    String? displayName,
    bool hasVideo,
    int? offeredAtMs,
    int? offerId,
  );

  @ObjCSelector('reportConnectingOutgoingCall:')
  @async
  void reportConnectingOutgoingCall(String callId);

  @ObjCSelector('reportConnectedOutgoingCall:')
  @async
  void reportConnectedOutgoingCall(String callId);

  @ObjCSelector('reportUpdateCall:handle:displayName:hasVideo:proximityEnabled:')
  @async
  void reportUpdateCall(String callId, PHandle? handle, String? displayName, bool? hasVideo, bool? proximityEnabled);

  @ObjCSelector('reportEndCall:displayName:reason:')
  @async
  void reportEndCall(String callId, String displayName, PEndCallReason reason);

  @ObjCSelector('startCall:handle:displayNameOrContactIdentifier:video:proximityEnabled:')
  @async
  PCallRequestError? startCall(
    String callId,
    PHandle handle,
    String? displayNameOrContactIdentifier,
    bool video,
    bool proximityEnabled,
  );

  @ObjCSelector('answerCall:')
  @async
  PCallRequestError? answerCall(String callId);

  @ObjCSelector('endCall:endedBy:')
  @async
  PCallRequestError? endCall(String callId, PEndedByEnum endedBy);

  @ObjCSelector('setHeld:onHold:')
  @async
  PCallRequestError? setHeld(String callId, bool onHold);

  @ObjCSelector('setMuted:muted:')
  @async
  PCallRequestError? setMuted(String callId, bool muted);

  @ObjCSelector('setSpeaker:enabled:')
  @async
  PCallRequestError? setSpeaker(String callId, bool enabled);

  @ObjCSelector('setAudioDevice:device:')
  @async
  PCallRequestError? setAudioDevice(String callId, PAudioDevice device);

  @ObjCSelector('sendDTMF:key:')
  @async
  PCallRequestError? sendDTMF(String callId, String key);

  @ObjCSelector('setCallGroup:callIds:')
  @async
  PCallRequestError? setCallGroup(String groupId, List<String> callIds);

  @ObjCSelector('unsetCallGroup:')
  @async
  PCallRequestError? unsetCallGroup(List<String> callIds);

  void onDelegateSet();

  /// The app removed its delegate: nothing on the Flutter side takes a call any more, so a call
  /// that arrives while the app is alive goes to a push session instead of being presented.
  void onDelegateCleared();
}

@HostApi()
abstract class PHostConnectionsApi {
  @ObjCSelector('getConnection:')
  @async
  PCallkeepConnection? getConnection(String callId);

  @async
  List<PCallkeepConnection> getConnections();

  @async
  void cleanConnections();
}

@FlutterApi()
abstract class PDelegateFlutterApi {
  /// A ringing connection this delegate has not been handed yet: sent on delegate attach for a
  /// connection an earlier engine presented (replay). `error` is always null on Android.
  @ObjCSelector('didPresentIncomingCallHandle:displayName:video:id:error:')
  void didPresentIncomingCall(
    PHandle handle,
    String? displayName,
    bool video,
    String callId,
    PIncomingCallError? error,
  );

  @ObjCSelector('performStartCall:handle:displayNameOrContactIdentifier:video:')
  @async
  bool performStartCall(String callId, PHandle handle, String? displayNameOrContactIdentifier, bool video);

  @ObjCSelector('performAnswerCall:')
  @async
  bool performAnswerCall(String callId);

  @ObjCSelector('performEndCall:endedBy:')
  @async
  bool performEndCall(String callId, PEndedByEnum endedBy);

  @ObjCSelector('performSetHeld:onHold:')
  @async
  bool performSetHeld(String callId, bool onHold);

  @ObjCSelector('performSetMuted:muted:')
  @async
  bool performSetMuted(String callId, bool muted);

  @ObjCSelector('performSendDTMF:key:')
  @async
  bool performSendDTMF(String callId, String key);

  @ObjCSelector('audioDeviceSet:device:')
  @async
  bool performAudioDeviceSet(String callId, PAudioDevice device);

  @ObjCSelector('performAudioDevicesUpdate:devices:')
  @async
  bool performAudioDevicesUpdate(String callId, List<PAudioDevice> devices);

  @ObjCSelector('performSetCallGroup:groupWithCallId:')
  @async
  bool performSetCallGroup(String callId, String? groupWithCallId);

  @ObjCSelector('didActivateAudioSession')
  void didActivateAudioSession();

  @ObjCSelector('didDeactivateAudioSession')
  void didDeactivateAudioSession();
}

@FlutterApi()
abstract class PDelegateBackgroundServiceFlutterApi {
  /// The user answered [callId] from the push notification, or Telecom reported the answer.
  /// The session remembers the answer and leaves the live connection to the Activity, which
  /// adopts it; callkeep confirms the handoff with [performHandoff] once the app's delegate
  /// has the call.
  @async
  void performAnswerCall(String callId);

  /// The ringing phase of [callId] ended with an end nobody reported yet (IC_RELEASE_ENDED:
  /// the user declined from the notification, or Telecom ended the call). The session
  /// declines it on the server, records it and finishes; the service stops on its future.
  /// Not sent for an end the app reported itself - that arrives as [performHandoff].
  /// [endedBy] is the user for the notification's Decline or the system call UI, the system
  /// for a ring timeout or a connection Telecom refused.
  @async
  void performEndCall(String callId, PEndedByEnum endedBy);

  /// Callkeep no longer needs this session for [callId]: the app holds the call
  /// now, or it ended through another handler. The session finishes the work it
  /// started and returns from its callback; nothing is sent to the server.
  @async
  void performHandoff(String callId);
}

@HostApi()
abstract class PPushRegistryHostApi {
  @ObjCSelector('pushTokenForPushTypeVoIP')
  String? pushTokenForPushTypeVoIP();
}

@FlutterApi()
abstract class PPushRegistryDelegateFlutterApi {
  @ObjCSelector('didUpdatePushTokenForPushTypeVoIP:')
  void didUpdatePushTokenForPushTypeVoIP(String? token);
}

// ------------------------------------------------------------------------------------------------
// Android Activity Control section
// ------------------------------------------------------------------------------------------------

@HostApi()
abstract class PHostActivityControlApi {
  /// Allows the app's activity to be shown over the device lock screen.
  ///
  /// This is an Android-only feature.
  @async
  void showOverLockscreen(bool enable);

  /// Turns the screen on when the app's window is shown.
  ///
  /// Typically used in conjunction with [showOverLockscreen].
  /// This is an Android-only feature.
  @async
  void wakeScreenOnShow(bool enable);

  /// Moves the entire task (app) to the background.
  ///
  /// This is an Android-only feature.
  /// Returns `true` if successful.
  @async
  bool sendToBackground();

  /// Checks if the device screen is currently locked (keyguard is active).
  ///
  /// Returns `false` on non-Android platforms.
  @async
  bool isDeviceLocked();
}

// ------------------------------------------------------------------------------------------------
// Android Screen Share section
// ------------------------------------------------------------------------------------------------

@HostApi()
abstract class PHostScreenShareApi {
  /// Puts the screen share service in the foreground with the `mediaProjection` type.
  ///
  /// Android 14 lets an app capture the screen only while such a service runs, and starts one
  /// only after the person has granted the capture: call it between the consent and the capture.
  /// Completes once the service is in the foreground; fails when the system refused it.
  @async
  void startScreenShareService();

  /// Takes the screen share service out of the foreground and stops it. Nothing when it does not run.
  @async
  void stopScreenShareService();
}

@FlutterApi()
abstract class PDelegateScreenShareFlutterApi {
  /// The screen share ended outside the app: the Stop action of its notification, or the system
  /// ending the capture. The service has stopped already.
  void didEndScreenShare();
}
