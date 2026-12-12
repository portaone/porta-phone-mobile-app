import 'package:webtrit_callkeep_platform_interface/src/models/models.dart';

/// Common callkeep delegate
/// Used to handle callkeep from the platform side
abstract class CallkeepDelegate {
  /// Confirmation for outgoing call.
  ///
  /// iOS only. The system delivers `INStartAudioCallIntent`, `INStartVideoCallIntent`
  /// or `INStartCallIntent` to CallKit applications through `continueUserActivity`.
  /// Android has no equivalent: self-managed calls are not written to the system
  /// call log by default, and the platform entry points (`ACTION_CALL`, App Actions)
  /// arrive as activity intents, so a redial reaches the application as an ordinary
  /// outgoing call instead of this callback. Never invoked on Android.
  void continueStartCallIntent(CallkeepHandle handle, String? displayName, bool video);

  /// The platform holds and shows an incoming call under [callId] that this
  /// delegate has not been handed yet; the delegate owns it from here.
  ///
  /// iOS: right after CallKit registered the call from a PushKit push, or
  /// with [error] when CallKit refused it. Android: when a delegate attaches
  /// while a Telecom connection presented by an earlier engine (the push
  /// session) still rings - a replay; [error] is always null there.
  ///
  /// Either way the platform believes the call is alive; whether the app
  /// still does is for the app to check against what it heard meanwhile.
  void didPresentIncomingCall(
    CallkeepHandle handle,
    String? displayName,
    bool video,
    String callId,
    CallkeepIncomingCallError? error,
  );

  /// Perform start call
  Future<bool> performStartCall(
    String callId,
    CallkeepHandle handle,
    String? displayNameOrContactIdentifier,
    bool video,
  );

  /// Perform answer call
  Future<bool> performAnswerCall(String callId);

  /// Perform end call. [endedBy] says who ended it: the user on this device (the system call
  /// UI, the notification, or an `endCall` the app made with [CallkeepEndedBy.user]), the app
  /// on its own, or the platform.
  Future<bool> performEndCall(String callId, CallkeepEndedBy endedBy);

  /// Perform reject call
  Future<bool> performSetHeld(String callId, bool onHold);

  /// Perform reject call
  Future<bool> performSetMuted(String callId, bool muted);

  /// Perform reject call
  Future<bool> performSendDTMF(String callId, String key);

  /// Perform audio device changed
  Future<bool> performAudioDeviceSet(String callId, CallkeepAudioDevice device);

  /// Perform audio devices update
  Future<bool> performAudioDevicesUpdate(String callId, List<CallkeepAudioDevice> devices);

  /// Perform grouping requested by the operating system.
  ///
  /// [groupWithCallId] names the call to group [callId] with; `null` means
  /// ungroup. Return `false` to refuse, which leaves the system presentation
  /// unchanged.
  ///
  /// Deliberately not the shape of [WebtritCallkeepPlatform.setCallGroup]. The
  /// application states a whole membership; the operating system reports one
  /// pair at a time, because that is all CallKit's `CXSetGroupCallAction`
  /// carries and all Telecom's conference callbacks say. An implementer that
  /// keeps membership has to fold these events into it.
  ///
  /// Reached only for grouping the operating system started - a merge or split
  /// in the system call UI. A membership the application declared through
  /// [WebtritCallkeepPlatform.setCallGroup] or [WebtritCallkeepPlatform.unsetCallGroup]
  /// is applied by the plugin on its own, on every platform, and is not
  /// confirmed here again.
  Future<bool> performSetCallGroup(String callId, String? groupWithCallId);

  /// The system activated the call audio session.
  ///
  /// For information only. On iOS it arrives after CallKit's own activation and
  /// can trail a call that has already ended, so call audio is never started
  /// from it: the plugin opens the media engine natively, through the gate the
  /// application registers (see the iOS plugin's section "Call audio engine").
  void didActivateAudioSession();

  /// The system deactivated the call audio session.
  ///
  /// For information only; on iOS the plugin shuts the media engine natively.
  void didDeactivateAudioSession();

  /// Reset.
  ///
  /// iOS only. Reported by CallKit when the provider resets and every call it
  /// tracked is gone. Android's Telecom framework has no provider-level reset,
  /// so this callback is never invoked there.
  void didReset();
}
