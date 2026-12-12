# Call - architecture

`CallBloc` (`lib/features/call/bloc/call_bloc.dart`) is the central component of the entire app.
It implements both `Bloc<CallEvent, CallState>` and `CallkeepDelegate`, making it the single point
that bridges signaling, native call UI, WebRTC media, and the Flutter UI layer.
Last reviewed: 2026-12-10.

The product/UX view lives in [`call_ux.md`](call_ux.md); incoming-call background scenarios with
diagrams in [`../architecture/incoming_call_scenarios.md`](../architecture/incoming_call_scenarios.md); merging calls into a
room, and what that does to each of them, in [`call_conference.md`](call_conference.md).
The words used for calls, the room and its video are in
[`../architecture/call_glossary.md`](../architecture/call_glossary.md).

## Where it lives

- `lib/features/call/` - the whole feature: bloc, views, widgets, extensions.
    - `bloc/` - `CallBloc`, `CallState`, `CallEvent` (the brain).
      `call_client_offer.dart` is the part of the bloc that makes, sends and settles an offer of
      the client - a renegotiation of its own and the offer an update without one asks for go
      through the same steps there.
      `call_codec_refusal.dart` is the part that refuses an offer of the far end with no voice
      codec the person enabled.
    - `view/call_active_scaffold.dart` - the active call screen layout.
    - `widgets/` - `CallInfo`, `IncomingCallActions`, `ActiveCallActions`,
      video overlays, keypad.
- `webtrit_callkeep` (sibling plugin) - native call UI (CallKit on iOS,
  ConnectionService on Android).

## Responsibilities

- Manages all active calls (`List<ActiveCall>` in state)
- Owns the `SignalingModule` lifecycle (connect → handshake → events → disconnect → dispose)
- Implements `CallkeepDelegate` — native platform calls directly into the BLoC
- Creates and disposes `RTCPeerConnection` per call via `CallPeerConnectionManager`
- Persists finished calls to `CallLogsRepository`
- Keeps `LinesStateRepository` in sync for the UI

## Event Categories

| Category           | Prefix                                                 | Source                                                     |
|--------------------|--------------------------------------------------------|------------------------------------------------------------|
| Lifecycle          | `CallStarted`, `CallConfigEvent`                       | App bootstrap                                              |
| Signaling client   | `_SignalingClientEvent`                                | Internal                                                   |
| Signaling protocol | `_CallSignalingEvent`, `_HandshakeSignalingEventState` | `WebtritSignalingClient` callbacks                         |
| Push               | `_CallPushEventIncoming`                               | iOS PushKit / Android FCM isolate                          |
| User actions       | `CallControlEvent`                                     | UI widgets                                                 |
| Native perform     | `_CallPerformEvent`                                    | `CallkeepDelegate` callbacks                               |
| WebRTC             | `_PeerConnectionEvent`                                 | `RTCPeerConnection` observer                               |
| UI screen          | `CallScreenEvent`                                      | Call screen widget                                         |
| Global             | `_GlobalEvent`                                         | Internal — presence and dialog-info updates from signaling |

## State Structure

```dart
// CallState (immutable, @freezed)
CallServiceState callServiceState // signaling + registration + network status
List<ActiveCall> activeCalls // all current calls
int linesCount // SIP lines from handshake
bool? minimized // overlay vs full-screen
CallAudioDevice? audioDevice

List<CallAudioDevice> availableAudioDevices

AppLifecycleState? currentAppLifecycleState // last known Flutter lifecycle state
String? selectedCallId // the call the user chose; read through focusedCall
({String callId, String? returnsTo})? placedCallFocus // a placed call holding the focus, and the selection to give back
ConferenceState conference // the room this client hosts, empty when there is none
```

`conference` is the one field a whole feature hangs off: it holds the room, its
legs and the server's participant list, and the rules derived from it - whether
the room must stand aside for a call outside it, and which of the two
conversations the screen acts on - are in
[`call_conference.md`](call_conference.md).

## ActiveCall Processing Status (state machine)

```
incomingFromPush          push arrived, no signaling offer yet
incomingFromOffer         offer received from signaling
incomingSubmittedAnswer   answer submitted to Callkeep, awaiting performAnswerCall
incomingPerformingStarted native answer started
incomingInitializingMedia getting mic/camera
incomingRestoringMedia    call restored after reconnect; re-establishing ICE via renegotiation
incomingAnswering         AcceptRequest sent, waiting for confirmation
─────────────────────────────────────────────────────────────
outgoingCreated           startCall reported to Callkeep
outgoingCreatedFromRefer  outgoing call initiated by a SIP REFER (blind transfer target)
outgoingConnectingToSignaling waiting for signaling session
outgoingInitializingMedia getting mic/camera
outgoingRestoringMedia    call restored after reconnect; re-establishing ICE via renegotiation
outgoingOfferPreparing    creating RTCPeerConnection + offer
outgoingOfferSent         OutgoingCallRequest sent
outgoingRinging           remote side ringing (RingingEvent; the local ringback
                          is governed by OutgoingRingbackController - see below)
─────────────────────────────────────────────────────────────
connected                 media flowing (both directions)
disconnecting             hangup sent, cleanup in progress
```

## Incoming Call Flow

```
Signaling: IncomingCallEvent (JSEP offer)
  → BLoC: reportNewIncomingCall → Callkeep → system UI / Flutter screen
  → User taps Answer
  → CallControlEvent.answered → incomingSubmittedAnswer → _CallPerformEvent.answered
  → get user media → RTCPeerConnection → setRemoteDescription(offer)
  → createAnswer → AcceptRequest to signaling
  → Signaling: AcceptedEvent → setRemoteDescription(answer) → connected
```

iOS push path (app backgrounded/killed):

```
PushKit push → didPresentIncomingCall → _CallPushEventIncoming
  → ActiveCall(status: incomingFromPush)   ← placeholder until offer arrives
  → signaling connects → IncomingCallEvent enriches the existing ActiveCall
```

## Outgoing Call Flow

```
UI: CallController.createCall(number, video)
  → CallControlEvent.started
  → callkeep.startCall → performStartCall callback
  → _CallPerformEvent.started
  → wait signaling ready → get user media → RTCPeerConnection
  → createOffer → OutgoingCallRequest to signaling
  → Signaling: RingingEvent → outgoingRinging (local tone start SCHEDULED, not played)
  → Signaling: ProceedingEvent (SIP code): 180 → no early media coming, tone starts now;
      183 → the switch may follow with its own audio, the short wait stays on
  → Signaling: ProgressEvent (early media) → setRemoteDescription →
      ActiveCall.earlyMedia = true, local tone stays off for the rest of setup
  → Signaling: AcceptedEvent (remote answer) → setRemoteDescription → connected
```

### Ringback: whose tone the caller hears

All start/stop rules live in `OutgoingRingbackController`
(`features/call/utils/`). The app cannot know upfront whether the network will
play a ringback of its own, so a ringing answer only ARMS a short delayed start
and the following signals decide:

| Signal | Meaning | Effect on the tone |
|--------|---------|--------------------|
| `RingingEvent` | 180 or 183 without a session description | arms the delayed start (repeats keep the first deadline) |
| `ProceedingEvent` 180 | plain alerting, no network audio coming | starts the tone right away |
| `ProceedingEvent` 183 | the switch is still working on it | keeps the wait |
| `ProgressEvent` | early media (a description arrived) | `ActiveCall.earlyMedia = true`, tone silenced for the rest of the setup |
| answer / hangup / failure | the ringing phase is over | tone silenced, pending start dropped |

Whatever fires last, the controller asks
[ActiveCall.shouldPlayLocalRingback] again at the moment it would actually
play, so a call that was answered, ended or picked up network audio in the
meantime stays silent.

Network plays its own ringback (the interesting case - a switch may report
plain ringing AFTER it already started streaming, which used to put both tones
on top of each other):

```
+1.4s  RingingEvent            → start armed (+1s)
+1.4s  ProceedingEvent 183     → wait kept
+2.2s  ProgressEvent           → setRemoteDescription → earlyMedia = true
                                 → tone silenced, armed start dropped
+2.3s  RingingEvent            → start armed again
+2.3s  ProceedingEvent 180     → start now → shouldPlayLocalRingback == false
                                 → suppressed; only the network tone is heard
```

No network ringback (the ordinary call):

```
+1.2s  RingingEvent            → start armed (+1s)
+1.24s ProceedingEvent 180     → start now → the app's own tone plays
+18s   AcceptedEvent           → tone silenced, media flows
```

The ~40 ms gap between the two events is why an ordinary call does not wait out
the full second. A backend that sends no `ProceedingEvent` at all falls back to
the armed deadline - one second of silence, then the tone.

#### Redesign / in progress

Forked calls with mixed answers are not settled yet. When a switch alerts
several branches under one call id, a plain 180 from the first branch starts
the tone even if another branch already answered 183 and is about to send early
media - the tone then plays until that early media arrives and silences it. It
is not the double-tone the rework was about (the two never overlap), but the
tone sounds where it arguably should not. The candidate rule is to let a 183
seen for a call make it cautious for the rest of the setup, so a later 180
keeps waiting instead of starting immediately.

## Which calls Call Pull offers

`CallPullCubit` lists the confirmed, pullable dialogs of the account's main number
and leaves out the calls of this device; `OwnCallIds` keeps which ones they are. A
call is left out while it is on a line of this device, ringing included. After it
leaves the line it is left out for five more minutes - the server's dialog of a
call outlives it - unless it has only rung here (`ActiveCall.isRingingOnly`:
incoming, and no answer started on this device). A forked call keeps its call id on
every device of the account, so the call that rang here and was answered on another
device is offered as soon as the phone lets it go. A call that was ever more than
ringing - placed here, answered here, restored as answered, or with an answer
started here that did not go through - stays this device's own. A call the line
state does not show (a second call without a line) is not left out.

## Resuming media after Call Pull

A pulled call can be connected with sendrecv SDP while PortaSIP still plays
music to the far end. Answering the server's offers does not stop it; one fresh
local offer does. `RenegotiationCoordinator` decides when that resume is due for
calls carrying `fromReplaces`, next to the other renegotiation timers.
`PulledCallResumer` sends it: it reads the call through a narrow view, makes and
installs the offer, sends it and reports the outcome back to the coordinator. The
bloc only queues the `ResumePulledCall` command as a mutation and tells the
coordinator about accepts, answered server offers, holds and ends; the general
renegotiation path is not involved.

This is a client-side workaround. The proper fix belongs in PortaSIP
(SIP-15507), which should stop the music once the pull completes; when it does,
the pull resume can be removed.

- The pull's first accept arms it, before its answer is applied, each answered
  server offer that does not hold the call re-arms it, and it fires once
  negotiations stay quiet for 1500 ms. A server offer that holds the call
  (sendonly or inactive audio: the far end's hold, a transfer) puts a pending
  resume off until one that does not hold it arrives. A recvonly offer is not
  such a hold: PortaSIP sends it to the device that pulled a call the other
  device held, keeps the music on hold playing to the far end and waits for this
  device to send audio again. The resume is that offer of audio, so a call
  pulled while it was held is live about 1.5 s after the server's offers settle,
  as a call pulled live is. From the moment a server offer arrives - in the
  signaling listener, before it waits its turn in the event queue - until it is
  answered or left unanswered, no resume is armed: one sent meanwhile would
  collide with it. Later accepts of the same call - the answer to the resume
  among them - do not arm it again.
- At send time the call must still be connected, outside a conference, not held,
  with live signaling and a stable peer connection; an update in progress or an
  unfinished negotiation defers it by another settling time, about half a
  minute of deferrals at most. A call being moved to the conference codecs is
  left alone. The offer keeps receiving video when the connection already
  does, as a soft-mute pull of a video call. An attempt token,
  checked after every native await, drops work a newer arming replaced.
- A 491 on the resume is sent again after a random 2.1-4 s (RFC 3261 14.1);
  other refusals end it and the call stays up, with the offer rolled back.
  A signaling loss or a missing reply rolls it back too and tries again after
  a settling time; the general replay of kept offers is not used, as it has no
  bound and ends the call on a failure.
- A server offer up to 30 s after the pull may arm another resume, so a late
  offer that brings the music back is answered too; a resume armed before the
  30 s pass still goes out. One pulled call sends at
  most three resume offers, retries included.
- A deliberate hold cancels a resume that is not sent yet. A hold requested
  after it was sent waits for its answer, since a new INVITE must not start
  before the previous one completes, and the gateway drops a hold that crosses
  a re-INVITE without a word. The mutation queue holds it until the server's
  first reply; after the gateway's interim acknowledgement the platform's
  perform waits for the call's `updating` flag to clear before it queues the
  hold. Ending the call - by the user, CallKeep or the server's hangup -
  releases the wait for that answer at once, so the end is not held behind it.
- Until the pull settles the call's controls are locked (`PullSettleLock`,
  `ActiveCall.pullSettling`): from the tap that places the pull - before the
  accept a hold or a video switch would meet a call the gateway is not in yet -
  until the call has been quiet for the settling time with no offer of ours in
  flight and no resume due, at most 8 s after the first accept; later accepts
  of the call, an ICE restart answered say, do not lock it again. The server's
  re-INVITEs after a pull come 0.1 to 0.5 s apart, the first of them up to a
  few seconds after the accept: a control tapped in that time would cross one.
- A hold or unhold that reaches the bloc through the platform's perform -
  CallKit, Telecom, a headset, and the app's own Hold, which goes through the
  platform - waits while the call is `updating` (unless that flag is taken as
  stale) or `pullSettling`, at most `holdNegotiationWait` (10 s), outside both
  the perform and the mutation queue: the answer that ends the exchange is a
  mutation itself, and a hangup does not wait behind it. Only the state last
  asked for is kept while a call waits (`DeferredHolds`), and nothing is sent
  when the call is already in it, so a hold and an unhold do not go back to
  back. The bloc's own holds and unholds of a room leg or of a call held by its
  offer are queued as mutations directly and do not wait.

The settling time is a heuristic, not a SIP deadline.

## Screen share

An ordinary call can show the phone's screen to the far end in place of the camera (Android, and
iOS in a build with the screen share extension).
Nothing changes in the protocol: the call's own connection keeps its one video line, and the
screen goes out on its video sender (`RTCRtpSender.replaceTrack`). The far end, an app or a SIP
phone behind Janus and PortaSIP, receives video as it would from a camera. A leg of the host's
room, and a call whose far end invited it to a room, share to the room's video instead - the
same consent, service and capture, handed to `RoomVideo.shareScreen`; that part is in
[call_conference.md](call_conference.md), The screen in the room.

There is one share at a time, of a call or of a room, in three parts:

- `ScreenShareCoordinator` (`features/call/bloc/screen_share_coordinator.dart`) decides where a
  share goes (`targetFor`: a `CallScreenShareTarget`, or a `RoomScreenShareTarget` for a leg of the
  host's room and for a call an invitation came through), whether it may start (`canStart`, which
  `CallState.canShareScreen` is) and whether it may go on (`stands`), and builds its destination.
  The bloc asks it from its handlers and runs the steps that touch a connection in the mutation
  queue.
- `ScreenShare` (`features/call/utils/screen_share.dart`) holds the share and its steps - the
  consent, the service, the capture, the destination - and is the one place where a share's
  status is kept: it reports every change (`onChanged`), and the bloc maps it into
  `CallState.screenShare` (target and `starting` / `sharing`) for the screen
  (`_ScreenShareChanged`), also for a change made outside the mutation queue, such as a refused
  consent. The screen reads it through `CallState.screenShareOf` and `roomScreenShare`.
- The destination (`screen_share_destinations.dart`): `CallSenderDestination`, the call's own
  sender, or `RoomScreenDestination`, the room's video. `ScreenShare.stop` has the destination
  take the screen off and put the camera back, then releases the capture. The move of a sender
  between the camera and the screen is `CameraScreenSwap`, shared with the room's video session.

The platform side is `ScreenCapturer`:
`DefaultScreenCapturer` (`screen_capturer.dart`) asks for the consent and captures through
flutter_webrtc, and runs callkeep's `mediaProjection` foreground service in between, which Android
14 demands before a capture and refuses before the consent (`AndroidCallkeepUtils.screenShare`,
[screen-share-service.md](../../../callkeep/webtrit_callkeep_android/docs/screen-share-service.md)).
It is built once by `bootstrap()` and handed to the bloc (`MainShellBlocs`): callkeep reports the
end of a capture to one delegate, and a bloc made again for the same sign-in shares it with the
old one. `ScreenCapturer.isSupported` becomes `CallState.screenShareSupported`, part of
`canShareScreen`, so the screen does not decide the platform itself.

On iOS an app can record only itself, so the whole screen goes out through the broadcast upload
extension `ios/ScreenShare`, optional per brand
([optional_features.md](../reference/optional_features.md#screen-share)); `bootstrap()` asks
whether this build carries it (`ScreenBroadcast.ofThisBuild`: no app group in
`EnvironmentConfig.IOS_SCREEN_SHARE_APP_GROUP` means no, otherwise the native side says), and
without it `isSupported` is false. With it:

- `requestConsent` is true and the service steps do nothing: the system's broadcast picker is the
  consent, and iOS has no foreground service to run.
- `capture` calls `getDisplayMedia` with the device `broadcast`: flutter_webrtc binds a unix
  socket in the App Group's container (`rtc_SSFD`) and shows the picker. The extension
  (`SampleHandler`) connects to that socket, sends every screen frame as a JPEG framed with
  `Content-Length`, `Buffer-Width`, `Buffer-Height` and `Buffer-Orientation` headers (at most 15
  frames a second, half the screen's resolution, a frame dropped while the one before is being
  written - the extension may use about 50 MB), and posts the Darwin notification
  `<app group>.screenShare.started`. `ScreenBroadcastChannel` in the app relays it over
  `com.webtrit.phone/screen_broadcast/events`, and only then does the capture return. A picker
  dismissed sends nothing: the capture fails after 30 seconds, releasing the capture.
- The app stopping the share stops the track, which closes the socket; the extension sees it
  closed and finishes the broadcast. The extension posts `<app group>.screenShare.stopped`
  whoever ended the broadcast; after the app's own stop (`stopService`) it is ignored, otherwise
  it is `endedOutside` - the person stopped the broadcast from the status bar or Control
  Center. flutter_webrtc itself reports neither the start nor the end of a broadcast.

- **Start** (`CallControlEvent.screenShareStarted`): only while `CallState.canShareScreen` holds -
  a phone that can share; answered, connected, not held, not on its way out, no transfer under way
  (`Transfer.isUnderWay`: the picker being open is not one) and no room being put together; for a
  leg, the room up with video and not parked - and one share at a time: while one runs no other
  call offers to start one. The share's destination is fixed when it begins: the room for a leg
  (one share of the room, whichever leg asked) and for an invited call, else the call's own
  sender. The consent, the service and the capture run outside the
  queues, since the consent is a system dialog a hangup must not wait behind; only putting the
  screen on the connection is a mutation (`screenShareAttach`), which checks the call again.
- **Video sender.** A call with a video sender (the camera on or soft-muted) gets the screen on it.
  The call's camera is let go meanwhile (`UserMediaBuilder.releaseVideoTrack`): kept open it would
  capture for nobody, its indicator on, behind the tile standing in for its preview; the camera
  stops unless another call or the room still holds it. A track on the sender that is not the
  call's own camera is kept as it is. A call without a video sender - an audio call - gets one
  added for the screen, which renegotiates the call through `onRenegotiationNeeded`, the way a
  camera turned on in an audio call does; `ActiveCall.video` (the camera intent) stays as it was.
- **The far end's answer.** `screenShareVerify` runs on each answer while the share waits for one,
  and reads the negotiated direction of the line the share added (`ScreenShare.videoAnswer`): a
  line refused or inactive stops the share and the person is told
  (`ScreenShareVideoRefusedNotification`). An answer to an offer made before the line - one already
  out when the share added its sender - leaves the line with no negotiated direction and decides
  nothing; the share waits for the answer to its own offer. A declined offer stops the share only
  when it carried the line (`videoOffered`: the line has a `mid` and no direction yet).
- **media_state.** The far end app hides a picture the call says is off, so the share announces
  `video: true` and its stop announces the camera's own state again.
- **Camera control.** Disabled while the screen is on the call's own sender
  (`CallScreenParams.screenShareHoldsCamera`), and `cameraEnabled` is ignored then: the camera would
  fight the screen for the one sender. A share to a room leaves the room's camera control as it is
  (call_conference.md, The screen in the room).
- **Stop** (`screenShareStop`), whatever asks for it, once (`markStopping`): the person (the menu,
  the tile's Stop), the capture ending outside the app (the notification's Stop, the system's),
  and the call no longer able to share - held, a room being put together, ending or gone, or its
  video gone somewhere else (a leg, an invitation; for a room share the room or the invitation
  over) - read from the state in `onChange` (`_followScreenShare`), which every one of those paths
  passes through. A merge or an add into the room stops the share inside its own mutation, before the
  room touches the connection (`_onConferenceMutation`), whoever asked for it - the person or the
  room retrying one. The sender gets back what it carried: the call's camera, opened again as it
  was (on or soft-muted), or nothing; a camera that does not open again turns the call's video off
  and is told (`CallUserMediaErrorNotification`). A call going away gets no camera back. A call
  that became a video call for the share stays one, with its camera off and its video sender
  empty; `videoSender()` finds that empty sender again for the camera and for the far end's
  re-INVITE with video (`PeerConnectionPolicyApplier`), so no second video line is added. The
  capture is released and the service stopped. A refused consent changes nothing and says
  nothing; a service or capture that failed is told (`ScreenShareFailedNotification`), unless the
  share was stopped meanwhile - its stop takes the service away, and the capture under way fails
  for it. The service is stopped after a failed start too: the start may have timed out on the
  app's side with the service still coming up, and callkeep then stops it once it is up.

What the unit tests cannot show: the consent dialog, the system's refusal of the service, the
system stopping the projection, the capture itself, and how a far end renders the screen.

## Codecs of a call

libwebrtc takes the codecs it **sends** from the remote description and sends the first voice codec
of it; the local description only sets what it **receives**. A codec removed only from this side's
answer is therefore still sent, and an answer in another order than the offer makes each direction
run a different codec.

- **An incoming offer** goes through `RemoteSdpSanitizer` before `setRemoteDescription`: the codecs
  the app does not know are removed (every remote description), and so are the codecs the person
  disabled in Media settings (offers only, audio and video). The caller's order is kept, as the Web
  Dialer does. A section turned off (port 0, the media server's inactive video stub) is not touched;
  one the settings would leave with no codec of its own is left as received, since an m= line with
  nothing to carry cannot be set.
- **This side's answer** keeps the order of the offer it answers (`ModifyWithEncodingSettings` does
  not reorder an answer, only removes the disabled codecs), so both directions run the caller's first
  codec. This side's own offers go in the person's order.
- **An incoming call whose offer has no voice codec** the person enabled (or the app knows) is
  declined at once with 488 (`_refuseOfferWithoutVoice` in `bloc/call_codec_refusal.dart`,
  `RemoteSdpSanitizer.offersVoice`, `DeclineRequest.code`), before the phone rings; answered, it
  would carry comfort noise and DTMF alone. A call that came by push
  already rings when the offer arrives; it is ended as failed right after the decline. The code reaches
  the caller only when Core passes `code` on to the media server (Janus sends 603 otherwise).
- **An update (re-INVITE) whose offer has no voice codec** the person enabled is refused with
  `DeclineUpdateRequest` (`decline_update`, 488; `_refuseUpdateWithoutVoice` in
  `bloc/call_codec_refusal.dart`) before the offer is set; the call keeps its codec.
  The offer is judged before the room's codecs narrow it. A taken refusal counts as the update's
  answer (`CallUpdateAnswer.declined`): it is not handed over again, and a restored call still makes
  its own offer. The request goes only to a Core that names it (`core.decline_update` of the system
  info, `CallCapabilitiesConfig.isUpdateDeclineEnabled`): a Core without it closes the signaling on a
  request it does not know and the call would be lost, so there the update is answered as before. So
  is one whose refusal Core rejects or the media server answers with an error within
  `declineUpdateReplyWait` (`CallSignaling.exchange`); a refusal lost with the signaling leaves the update owed, as a lost answer
  does.

## Isolates

Two background isolate managers handle calls when the app is not in the foreground.
Both implement `CallkeepBackgroundServiceDelegate` and must be annotated
`@pragma('vm:entry-point')` to survive tree-shaking.

| Manager                             | Entry point                      | Trigger                    | Reconnect |
|-------------------------------------|----------------------------------|----------------------------|-----------|
| `PushNotificationIsolateManager`    | `onPushNotificationSyncCallback` | Android FCM push           | No        |
| `SignalingForegroundIsolateManager` | `onSignalingSyncCallback`        | Android background service | Yes       |

Each isolate initialises its own dependency graph (storage, DB, logger, repositories) because
Flutter isolates share no memory. The isolate receives `CallkeepServiceStatus` and
`CallkeepIncomingCallMetadata` from the native side.

## Key Patterns

**Bookkeeping lives outside the bloc** - state the BLoC has to carry between events (which
attempt is current, a deadline, a per-call debounce, retry counters, an offer waiting to be sent
again) goes into a class of its own that knows nothing of signaling or of `CallState`: the
BLoC tells it what happened and is told what to do or when a deadline passed. Such a class has its
own unit tests, and a test can drive its timing (a timer factory in the constructor, or
`fakeAsync`), so its rules are checked without building a call. `RoomOfferWait`
(`lib/features/call/conference/room_offer_wait.dart`) is the model; `DebounceMap`
(`lib/utils/debounce_map.dart`) follows the same idea. Loose maps, timers and counters on
`CallBloc` itself are not tested anywhere but through a whole call, and every handler that
touches them has to keep them consistent by hand. When a change would add such state to a flow
that is already spread over the BLoC, the flow is extracted first, in a commit that changes no
behaviour, and the change goes on top.

**Perform-event futures** — `CallkeepDelegate` callbacks (`performStartCall`,
`performAnswerCall`, `performEndCall`) are `async` and return `Future<bool>`. The BLoC completes
these futures only after the actual operation finishes, so the native side waits for the result.

**Push enrichment** — an incoming call can arrive via push before signaling is ready. The BLoC
creates a placeholder `ActiveCall(status: incomingFromPush)` and later merges the signaling
offer into it when `IncomingCallEvent` arrives, instead of creating a duplicate entry. The one
placeholder it refuses is a call it already heard the server hang up while it held no entry for
it: that hangup is reported to callkeep as `missedWhileConnecting` (`declinedByUser` when the user
declined the call first - `performEndCall` carried `CallkeepEndedBy.user`, which the queued decline
keeps as `QueuedTerminationRequest.declinedByUser`; kept the same way for now), callkeep keeps the fact
(`Callkeep.wasEndedBeforePresented`) and drops the presentation itself when it is still on its
way; a presentation already received and waiting on contact resolution is checked against it
after the wait. The bloc holds no such list of its own. A report offered after that end is a new
attempt of the id and rings; see
[incoming_call_lifecycle.md](../architecture/incoming_call_lifecycle.md).

**ICE servers** — a peer connection's STUN/TURN servers come from `DefaultPeerConnectionFactory`,
which resolves them per connection through `IceServersRepository` rather than holding a fixed list,
so a deployment's bundled coturn and its short-lived TURN credentials are picked up without
rebuilding the BLoC. The renewal rule and the public-STUN fallback:
[`../architecture/ice_servers.md`](../architecture/ice_servers.md).

**Disposal barrier** — `CallPeerConnectionManager` tracks pending disposal futures. Creating a new
`RTCPeerConnection` for a call ID waits until the previous one is fully disposed, preventing
resource races on rapid call sequences.

**Connectivity-aware reconnection** - the session's reconnect policy
(`SignalingReconnectController`) follows the app lifecycle from `AppLifecycle`, the app's one
source of it; the BLoC follows the same source for `CallState.currentAppLifecycleState` and the
room's video, and feeds the policy network connectivity and call activity. The signaling socket
is kept alive when the app is backgrounded so incoming calls can arrive via WebSocket without
relying on push. Reconnect is triggered when the app comes to the front (`resumed`; in case the
OS dropped the connection) and on network restore.
A forced fast reconnect (0 s delay, force=true) is also triggered inside
`__onCallPerformEventAnswered` when the user answers from a push notification and signaling is
not yet connected, reducing the risk of timing out while waiting for the SDP offer.
Disconnect is only initiated on connectivity loss (`ConnectivityResult.none`).

**Call restoration** — when the signaling session reconnects mid-call, the BLoC restores active
calls from the server's accepted-call list (`_RestoreAcceptedCall`). Restored calls skip the
normal answer/start flow and enter `incomingRestoringMedia` or `outgoingRestoringMedia` directly.
Media is re-established via ICE restart (renegotiationNeeded → `UpdateRequest`), not by
replaying the original offer/answer exchange.
Only one restored call stays live, as CallKit keeps one: the handshake plan (`HandshakeProcessor`)
reads from each line's hold and resume events whether the call is held on the server, restores the
held calls first and marks every restore but the last held. A held restore is offered with its
microphone transceiver `inactive` and without `OfferToReceiveAudio` (asked to receive, libwebrtc
adds a second, `recvonly` audio line), so its `update` keeps it on hold on the server - a `sendrecv`
offer would take it off hold there while the gateway still counts it held and answers a later hold
without sending one. How a call is held by its offer is one extension, `RTCPeerConnectionOfferHold`
(`lib/extensions/rtc_peer_connection_extension.dart`); what a hold or resume of such a call does is
`OfferHolds` (`lib/features/call/utils/offer_holds.dart`), which `__onMutationPerformSetHeld` asks.
CallKit is told of the hold, and a hold sends nothing while `heldByOffer()`. A resume gives the
microphone back first (`resumeFromOfferHold()`, which renegotiates the call) and sends the unhold
only once that offer is answered (`OfferHolds.takeUnhold`): the gateway refuses an update during the
re-INVITE of an unhold, and the app would retry it seconds later.
On iOS a restore CallKit refuses to take back (`invalidAction` on the start or the answer, now and
then after a cold restart) is ended: outside CallKit the call would get no audio session. It is
marked answered first, as the server holds it, so its end goes as a hangup. On Android such a call
goes on without the system's call UI.

**ICE restart over a lost signaling connection** — `RenegotiationCoordinator`
(`features/call/utils/renegotiation_coordinator.dart`) owns the per-call restart and retry
bookkeeping. `__onMutationRenegotiate` asks it to classify a failed `update`: a loss of signaling
(`NotConnectedException`, `SignalingDisconnectedException`,
`SignalingTransactionTimeoutException`,
`SignalingTransactionTerminateByDisconnectException`, or a `TimeoutException` while waiting
for the final reply) is transient; any other error - a failed SDP or peer connection step, a
rejection by the server - still ends the call. The other requests sent in the middle of a call judge
the request itself the same way, each catching only around the request with `isSignalingLoss`,
so a timeout of something local around it - waiting for the peer connection, say - is still the fault it is. A trickled candidate or
the end of candidates (`__onMutationTrickleIce`, `__onMutationIceGatheringComplete`) lost on a call
that is up leaves it up: the ICE restart after the reconnect gathers a fresh set. A call still being
set up is not renegotiated on reconnect, so there only a request that was never sent or whose reply
timed out is let through, as before. A hold or unhold lost with the signaling
(`__onMutationPerformSetHeld`) is treated as one that did not happen; it may have reached the
server, so the two can differ until the next hold or unhold. A lost answer to the far end's update
(`__onMutationSignalingCallUpdating`) still ends the call: Core turns Janus's auto-accept of
re-INVITEs off, so Janus waits for that answer with no timer of its own and buffers any offer of
this side until the re-INVITE completes - an ICE restart would get no answer and the call would hang
without audio. The loss these meet most is the client's own: when its keepalive gets no reply it gives the
connection up and the requests still waiting fail with their timeout at once
([connection_liveness.md](../../packages/signaling/docs/connection_liveness.md)). After a transient failure of an ICE
offer that has already been installed, the call stays active and the coordinator keeps that exact
local offer. It is sent in a new
transaction after signaling reconnects, or by a retry while signaling remains connected: two
quick ones at the failure's own delay, then a delay that doubles up to 30 s for as long as the
call lives (a reconnect gives the quick ones back). Ending the call there would end a call the
server still holds, and stopping would leave it silent with nothing to recover it. A successful
update or any path that removes the call clears the pending offer and its timers; the removal
clears them before the teardown, so a teardown that throws leaves nothing armed.
An interim `updating` reply does not clear it: the answer comes later as a non-initial `accepted`,
and if signaling drops before that the offer is replayed on reconnect (the call's `updating` flag
from the lost session is reset first). Only an applied answer or a remote offer clears it; an
`accepted` without an answer leaves it kept. A call error on the update (a 491 collision, say)
leaves the offer installed, so the same offer is sent again after a random 2-9 s delay, within the
same schedule of retries. A renegotiation that finds the call `updating` (a hold, a transfer or
a remote update in progress) waits a second and tries again; after ten such waits in a row the
flag is taken as stale - the reply that would clear it is lost - and is cleared, so the ICE
restart goes out instead of being deferred for the rest of the call. While an offer is kept,
both the renegotiation guard and the answer guard of `accepted` ask the native peer connection
for its signaling state instead of the Dart-side cache, which lags behind `setLocalDescription`.

**An update missed while the socket was down** — a re-INVITE that reaches the server while the
app has no connection is not sent again: the server keeps it in the call's log and waits for the
answer. The handshake of the next connection carries the log, and the plan made from it
(`HandshakeProcessor`) gives a call the BLoC already runs a `DeliverUpdateAction` when the newest
update in its log has no answer of the client after it. The BLoC feeds that update to the handler a
live `UpdatingCallEvent` takes.

**An update that asks for an offer** - a re-INVITE that carries no SDP is not a change of media but
a request for one: the far end asks the client to offer. Answering it means offering, not answering
(`_answerUpdateWithOwnOffer`, `bloc/call_client_offer.dart`): the offer goes out as an `update`
request like any other offer of the client, the gateway puts it into the 200 OK of the re-INVITE,
and the far end's answer comes back as an `accepted` event with an answer, which the handler of that
event applies to the offer it belongs to. Answering nothing leaves the re-INVITE unanswered until the
far end gives it up, and the call is dropped. The offer is made, sent and settled by the same steps
as a renegotiation of the client (`_draftClientOffer`, `_installClientOffer`,
`_settleClientOfferReply`), the conference codecs included: a kept offer is sent again rather than a
second one made, and no offer goes over one whose answer is still awaited. Only an offer lost with
the signaling differs: it stays kept and the update owed, for the next session to hand over.
The client owes an answer to such an update as to any other: the log of the call shows it
answered once the client's own offer is in it, and a handshake that finds it there hands it over no
more.

One rule decides what happens to the far end's updates: `RemoteUpdateNegotiation` in
`features/call/utils/`. It does no I/O; the BLoC tells it what happened and does the step it
returns. The BLoC talks to it from four places only: an update heard live (`heardLive`), an update
a handshake shows unanswered (`foundUnanswered`), a call restored with one (`restoredWith`), and the
end of an attempt to answer one (`ended`, from `CallBloc._endUpdateAttempt`), plus `putOffOffer`
before any offer of its own. What it holds per call:

- **An update is named by its call and its number among the call's updates** (`CallUpdateHistory`).
  The protocol gives an update no id, but the server's log of a call only grows until the call ends,
  so "the third update of this call" is the same update in every handshake, however the entry is
  parsed and whatever it offers. The count is the log's: a handshake sets each call to the updates
  its log shows (`handshakeShows`) - synchronously, before the handshake handler awaits anything -
  and every update heard live adds one. A count lower than the one kept (an entry that did not
  parse) never lowers it, so a number in use is not given to a new update; a call the handshake no
  longer shows is forgotten.
- **An update is answered once.** Each one taken in gets a `CallUpdateAttempt`, which travels with
  the events of both stages of the handler; the stage that ends it says how (`CallUpdateAnswer`). An
  update being answered, or whose answer the server acknowledged, gets no second attempt: a log
  cannot say what the client has done since the socket connected, and a second answer to one offer
  is refused by the media server. An attempt that ended without an acknowledged answer - the update
  was dropped, the socket was down, the native report threw - leaves the update free, so the next
  handshake that still shows it hands it over again. A handshake that shows it while its attempt is
  still open (an answer waiting for its reply on the session that is gone) is kept with the attempt,
  and the attempt's end hands the update back (`AnswerUpdate`): no later handshake would.
- **No offer of the client's own while an update is open.** The media server holds every offer of
  the client back behind an unanswered update, and nothing answers it. `putOffOffer` keeps a wanted
  offer until the call has no open update and then returns it (`OfferOwn`) - not when the server
  refused the answer: that refusal's randomized retry renegotiates the call; and not when the answer
  was lost with its session before the next handshake came (`CallUpdateAnswer.lost`): that
  handshake shows the update again, or the reconnect's own offer goes and settles it. Whatever ends
  the attempt without an answer taken also clears the call's `updating` flag first, so the offer it
  releases is not held back by it.

The reconnect renegotiation keeps that order too. A reconnect owes every call that lived through it
a renegotiation, since an ICE restart made while the socket was down was dropped; the
`RenegotiationCoordinator` gives it from the handshake (`handshakeReceived`), not from the connected
event, so the handshake's missed updates are already open and the offer waits behind them.

What this rests on: the server appends to a call's log and never trims it while the call is up,
and sends an event and logs it in one step, so an update is either in the handshake's log or
delivered after the handshake, never both and never neither.

A call restored after an app restart (`RestoreCallAction`) carries the unanswered update of its log
(`pendingUpdate`): the restored call answers it on its new peer connection instead of making an
offer of its own, which the media server would hold behind the update. For an answer from a new
connection the media server makes a new DTLS stack and restarts its own ICE checks, so the client
does not restart ICE. The call's own offer goes only if the update is left without an answer
(`restoredWith` puts it off for that case); nothing else would negotiate the new connection then.

The log a restore reads must show the client's answers too. The session snapshot every replay
boundary keeps (`SessionSnapshot`) folds an `update` request carrying an answer into its call's log
as the server logs it (`applyRequest`), and the FGS hub's codec carries the client's requests in
the logs it relays. Without that, a screen made again while the service kept the socket would take
an update answered earlier for one still owed and answer it a second time.

**Blind transfer** — `CallControlEvent.blindTransferInitiated` creates a new outgoing
`ActiveCall` with status `outgoingCreatedFromRefer`, linked to the original call via `fromReferId`.
The transfer target follows the normal outgoing flow from that status onward. Picking that target
sends the user to the contacts, recents, favourites and keypad lists; what those lists do while a
choice is being made, and how another feature can ask for one, is
[`../architecture/destination_picking.md`](../architecture/destination_picking.md).

The bloc takes no part in that mechanism and holds no state for it. `Transfer.blindTransferInitiated`
on `ActiveCall` stays the only truth about a transfer looking for a target, and
`features/call/widgets/blind_transfer_picking.dart` reflects that one slice into the picking request,
in one direction. Every path that clears `transfer` - a signalling failure, the call ending, an
attended-transfer branch - therefore takes the banner off the lists with it, without any of them
knowing there is a banner.

**Attended transfer** — `CallControlEvent.linkedCallPickingStarted` steps the screen aside
after the screen has asked the lists for somebody to consult (`AttendedTransferPurpose`, the
same mechanism as the blind transfer's target). The choice places the second call through
`CallControlEvent.attendedTransferCallPlaced`, which puts it in `CallState.linkedCall`
(`LinkedCall`, `lib/features/call/models/linked_call.dart`): the call placed, the call it was
placed for, and whether that one was live. Placing it holds the first call. The link is what the
hand-over is made of - the transfer menu then offers one target, the call the transfer was
started for, and the submit replaces the linked call - rather than a guess from which call
happens to be live, which a third call answered meanwhile used to break.

Two calls with nothing linking them - the second dialled from the keypad or answered the
ordinary way - can be connected too, the way most phones transfer. Each entry of the transfer
menu is a call the person picks, connected with the focused one: with a live call on screen the
held calls are listed and the one picked is handed over to it; with a held call on screen every
other call is listed, live or held, and the held call on screen is handed over to the one picked.
A held call is the referrer either way, as in an attended transfer. Every entry carries its pair (`HandOverEntry`),
so the menu shows and the submit sends the same transfer. The menu reads
`CallState.handOverFor`, and the bloc checks `CallState.canHandOver` again on the submit with
the calls as they are then: both calls answered, on a line, in no transfer, not on their way
out and not legs of the room - video calls included, unlike a call a consultation is placed
for - so a second tap or a call that ended while the menu was open sends nothing. A link of another purpose, or one whose
second call still rings, offers no hand-over at all.

Every way the second call can fail before it is answered - the platform refusing to place it,
the signalling wait timing out, media, a hangup with any code, the person ending it - ends with
it leaving `activeCalls`, and that is the one place the give-back hangs on (`_followLinkedCall`
in `onChange`): the first call is taken off hold strictly after the second has ended on the
platform, and only a hold the link put on is taken off - never while another call is live,
which the first call would cut into. A decline and an unanswered call are
announced (`LinkedCallFailedNotification`); busy is already said by the hangup. If the first
call ends while the second still rings, the second stays as an ordinary call.
The same link, with the purpose `join`, calls somebody into a call or a room - see
[`call_conference.md`](call_conference.md), "Calling somebody in".
`features/call/widgets/linked_call_picking.dart` takes the request back from the lists when
the first call ends or the person returns to the call screen without choosing.

**Leaving the call screen** — `CallScreenEvent.didPop` and the start of a transfer set
`minimized: true`: the call is drawn as an overlay and the proximity sensor is not touched.
Coming back (`didPush`, a submitted blind transfer) sets `minimized: false`.

Whether the audio device changes with it is one rule in one class, `SpeakerOnMinimize`
(`features/call/utils/speaker_on_minimize.dart`), asked from exactly two places - the `didPop` and
`didPush` handlers, which every way of leaving and returning passes through. With the option on, an
audio call on the earpiece moves to the loudspeaker when its screen is left and back when the
screen returns; a headset, a speaker the person turned on and a video call are left alone, and a
device chosen while the screen was away is kept. With it off the audio device is never touched.
The rule answers with a device and the bloc asks for it through the ordinary
`CallControlEvent.audioDeviceSet`, so it reaches the platform the same way a tap on the speaker
button does.

**Which audio device the call screen shows** - `CallState.audioDevice` is the route in use as the
platform last reported it: on Android the route Telecom moved to (`performAudioDeviceSet`), on iOS
the route `CallMediaManager.readRoute` reads from the audio session after a device-change event of
the WebRTC plugin. The screen, the minimize rule and the camera-off rule read
`CallState.shownAudioDevice` instead: the device the person asked for while the platform is still
moving the audio, the route in use otherwise.

A request (`CallControlEvent.audioDeviceSet`) is kept in `CallState.audioDeviceRequest` only where a
report follows every request, also a refused one (`CallMediaManager.reportsRouteAfterEveryRequest`,
iOS). There the button answers the press while the system is still moving the audio, about 0.4 s on
an iPhone 12 mini. The request outlives every report that arrives while its platform calls are
running - a route read then is a route on the way - and gives way to the first report after they
are over, which the bloc asks for itself. On Android a refused request leaves no report, so nothing
is kept and the button follows Telecom.

The option is `callConfig.audio.speakerOnMinimize` in the app config (on by default), read every
time the screen is left. Where the deployment sets `speakerOnMinimizeConfigurable`, media settings
shows a switch and the device's choice wins (`CallAudioSettingsRepository`); see
[`../reference/application_config.md`](../reference/application_config.md).

`CallState.shouldListenToProximity` is therefore `isActive && isAudioCall`, with no part for
`minimized`. It used to be turned off for a minimized call, which on iOS is done by the
`VideoChat` session mode and so moved a private audio call to the loudspeaker the moment the user
pressed back (WT-1833). The cost of keeping it on is the same on both platforms: with a minimized
audio call the screen goes dark when the sensor is covered.

`didPush` still reports `proximityEnabled` to callkeep. That is not a reaction to the screen: an
incoming call is reported without the flag, Android keeps the sensor off for a call that has
none, and the call screen opening is the first moment every call passes through. It reports only
`true`: on iOS `false` is the `VideoChat` session mode, whose route is the loudspeaker, and the
earpiece of a video call lives on `VoiceChat` (`CallMediaManager.setDevice`), so a `false` sent on
every return took a video call off the earpiece the user had chosen. Android ignores the flag for a
video call. The report made when the far end updates the call (a re-INVITE) carries the flag the
same way, only `true`, for the same reason.

**iOS call audio** — CallKit owns the audio session and callkeep decides, natively, when the
WebRTC audio engine may run: while CallKit's session is active and a call of ours has not ended,
held or not (`webtrit_callkeep_ios` README, "Call audio engine"). `ios/Runner/WebRTCAudioEngineGate.swift`,
installed from `AppDelegate` at launch, shuts the engine before the first call and registers the
gate that passes callkeep's answer to `FlutterWebRTCPlugin.setEngineAvailable`; from then on WebRTC
leaves the session's category and activation to CallKit. The bloc's `didActivateAudioSession` / `didDeactivateAudioSession` do nothing: they reach
Dart after CallKit's own events and can trail a call that has already ended, and audio started from
them kept the microphone on after the call. `CallMediaManager` sets only the route, the input and the
session mode (`VoiceChat`, `VideoChat`).

## Signaling edges (`onChange` / `onError`)

How `CallBloc` reacts to signaling/reconnect edges. The signaling layer itself is documented
in [`../architecture/signaling_architecture_target.md`](../architecture/signaling_architecture_target.md); this section
covers only the CallBloc-side behaviour.

### Call-active edge (`onChange`)

`CallBloc.onChange` tells the session's reconnect policy (`SignalingReconnect`, the
`SignalingReconnectController` the shell made) every flip of `CallState.isActive`, whether the
app is in front or not. The policy follows the app lifecycle itself (`AppLifecycle`), so the bloc
says nothing about the lifecycle; but the policy has to know whether a call is active at the
moment the app leaves the front - a call started in front and then backgrounded keeps signaling
reconnecting - and when the last call ends out of front.

| Transition                                    | Call into controller        | Why                                                                                                    |
|-----------------------------------------------|-----------------------------|--------------------------------------------------------------------------------------------------------|
| active-call presence changed (in front or not) | `notifyHasActiveCalls(...)` | refresh the active-call guard; out of front, a call keeps reconnects on; the end of the last call stops them and keeps the connection |
| call became active out of front or inactive, socket down | `notifyForceReconnect()` | reconnect now so signaling can carry the call, instead of waiting for the backoff timer or the next lifecycle/network event |

"Out of front" here is the app put away - `paused` or `detached`, read from `AppLifecycle`
(`isAppLifecycleAway`); an app only out of focus (inactive, hidden) still reconnects. The forced
reconnect for a call that becomes active also covers inactive: a call answered on the system's
call screen (CallKit on iOS) over the app is answered while the app is inactive. A bloc
started while the app is put away (a call push, or Android starting the activity under the
lock screen) asks the policy nothing; the policy, built from the same source, already knows.

A call that ends in the background leaves signaling as an app put in the background without a
call leaves it: open, not reconnected. The next incoming call can arrive over that connection
before its push; Core sends the push whether or not a connection is open, so a connection the
system closed silently loses no call.

The reconnect/notification policy itself stays in `SignalingReconnectController`, owned by the
session (`MainShell`, `lib/services/signaling`); `onChange` only feeds it call-activity edges.

### Call finalization on signaling loss (`onError`)

`CallBloc.onError` is the BLoC catch-all for uncaught exceptions thrown inside event handlers
(nothing in the call feature calls `addError`). It only logs. It deliberately does **not**
finalize the active call, even though a stale placeholder once suggested it should: `onError`
carries no call context (only `error` + `stackTrace`), so it cannot tell which `ActiveCall` an
exception belongs to, and a live call must survive a transient signaling/network drop rather
than be torn down on the first error.

Finalization of a call whose signaling drops is instead handled by five narrower paths that do
have call context:

| Path                         | Where                                                                                                                                                                   | Behaviour                                                                                                                                        |
|------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------|
| Survive-and-recover          | `_renegotiateAfterReconnect` from the handshake (`safeRenegotiate`), `_onConnectivityResultChanged` / `__onMutationIceConnectionFailed` (`restartIce`), the silent disconnect codes | keep the call in `activeCalls` across the outage and recover it on reconnect instead of finalizing it                                            |
| Signaling lost mid-call      | `isSignalingLoss` in renegotiate and around trickle, end of candidates and hold                                                                             | a loss of signaling keeps the call (and an installed offer, replayed on reconnect or by retry); any other error ends the call                    |
| Remote hangup                | `__onCallSignalingEventHangup` -> `__onMutationSignalingHangup` -> `callkeep.reportEndCall`                                                                             | when signaling reconnects and the server tore the leg down, its hangup ends the call authoritatively                                             |
| `requestCallIdError` cleanup | `__onSignalingClientEventDisconnected`                                                                                                                                  | for calls already marked `wasHungUp`, completes them once the disconnect confirms the call id is gone                                            |
| Visible ICE issue            | `__onPeerConnectionEventIceConnectionStateChanged`                                                                                                                      | a persistent ICE failure surfaces `iceConnectionIssue` on the call so the user can end it manually instead of it sitting as an invisible phantom |

So `onError` stays a pure logger by design; the "finalize the affected call" responsibility
lives in the disconnect / hangup / ICE paths above, not in the catch-all.

What the visible ICE issue is, and whether it is reported, is decided by `IceFailureDiagnosis`
(`lib/features/call/utils/ice_failure_diagnosis.dart`) from the candidates the call gathered, the
device connectivity and the ICE servers the call's peer connection was created with:

| Gathered                        | TURN the call was offered | Shown to the person                  | Reported (non-fatal)                     |
|---------------------------------|---------------------------|--------------------------------------|------------------------------------------|
| a reflexive or relay candidate  | any                       | `iceFail`                            | nothing                                  |
| host candidates only            | none, or over UDP alone   | `iceFailNoIcePath` (`...ViaVpn`)     | `ICE failed, WANNA TURN TCP/TLS`         |
| host candidates only            | over TCP or TLS           | `iceFailNoIcePath` (`...ViaVpn`)     | `ICE failed, GOT TURN TCP/TLS, NO RELAY` |

Host candidates alone mean the call learned no reflexive address: the STUN server did not answer
in time. The usual reason is outgoing UDP closed by a firewall, and since the media server takes
media over UDP only, such a call needed a relay over TCP or TLS. That is the likely cause, not
the only one:

- the STUN server alone is blocked or does not resolve, while UDP to the media server is open;
- a VPN or an IPv6-only network keeps the STUN server out of reach;
- the failure came before gathering finished;
- a candidate filter set on the device dropped the other candidates.

So the report is about the calls that probably needed such a relay, and carries the candidate
list to tell the cases apart. It does not cover every call a relay would have saved either: a
call that learned a reflexive address and still failed - a restrictive or double NAT, closed
media ports - is shown as `iceFail` and not reported.

It is not a crash: it is recorded as non-fatal, and carries the candidates, the connectivity and
the transports TURN was offered over (`turn:none`, `turn:udp,tls`, or `turn:unknown` when the
connection was gone before its configuration could be read) - never the servers themselves,
whose entries hold credentials.

It is not a count either. The same report from one place is recorded once an hour, and a
non-fatal one can be dropped before it is sent
([crash_reporting.md](../architecture/crash_reporting.md)). Every such failure is therefore also
counted as an analytics event, through the `onIceFailureFound` callback of `CallBloc`:

| Reported as                              | Counted as                      |
|------------------------------------------|---------------------------------|
| `ICE failed, WANNA TURN TCP/TLS`         | `ice_failed_wanna_turn_tcp_tls` |
| `ICE failed, GOT TURN TCP/TLS, NO RELAY` | `ice_failed_got_turn_no_relay`  |

The event carries two parameters: `turn`, the transports as above, and `network`, the networks
the device was on (`wifi`, `mobile,vpn`).
