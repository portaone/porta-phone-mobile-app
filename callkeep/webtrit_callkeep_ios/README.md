# webtrit_callkeep_ios

iOS implementation of [`webtrit_callkeep`](../webtrit_callkeep/README.md). Integrates CallKit and
PushKit to deliver native call UI and background VoIP push handling.

---

## How it works

| App state           | Incoming call UI                                              |
|---------------------|---------------------------------------------------------------|
| Foreground          | System CallKit UI (every call is reported to CallKit)         |
| Background / locked | System CallKit UI                                             |
| Terminated          | PushKit wakes the app; CallKit UI shown after app initializes |

With the incoming queue on (`queueIncomingWhileRinging`, off by default) a call that comes while
another of ours rings stays out of CallKit and the application shows it - see
[Incoming queue](#incoming-queue).

PushKit delivers a VoIP push before the user interacts with anything, giving the app time to
establish signaling and media before CallKit presents the call.

There are no persistent background services on iOS - all background work goes through
CallKit / PushKit.

---

## iOS Simulator

CallKit and PushKit are only available on real devices - this plugin will not work on iOS
simulators. Test on a physical device.

- Incoming calls: the simulator never receives a PushKit VoIP token and cannot receive VoIP
  pushes ([`xcrun simctl push` supports application pushes only](https://www.avanderlee.com/workflow/testing-push-notifications-ios-simulator/)).
- Outgoing calls: depending on the simulator runtime, CallKit either never delivers
  `performStartCallAction` or tears the call down ~2 s after start
  ([Apple Developer Forums 749657](https://developer.apple.com/forums/thread/749657)).
- Audio: `didActivateAudioSession` does not fire on the simulator, so call audio never starts
  ([Apple Developer Forums 711956](https://developer.apple.com/forums/thread/711956)).

---

## Package structure

```text
webtrit_callkeep_ios/
|-- lib/src/
|   |-- webtrit_callkeep_ios.dart        # WebtritCallkeep - registers as platform instance
|   `-- common/
|       |-- call_group_assignment.dart   # the group record (see Call groups)
|       |-- call_group_coordinator.dart  # requests against the record, in order
|       |-- callkeep.pigeon.dart         # Pigeon-generated Dart bindings (DO NOT EDIT)
|       `-- converters.dart              # Pigeon <-> platform_interface type conversions
|-- pigeons/
|   `-- callkeep.messages.dart           # Pigeon input - edit this, then regenerate
`-- ios/webtrit_callkeep_ios/Sources/webtrit_callkeep_ios/
    |-- WebtritCallkeepPlugin.m          # CallKit + PushKit integration
    |-- Converters.m                     # CallKit <-> Pigeon types, provider configuration
    |-- CallWaitingTonePlayer.m          # synthesized call-waiting beep
    |-- NSUUID+v5.m                      # name-based UUID from a callId
    |-- Generated.m                      # Pigeon-generated (DO NOT EDIT)
    `-- include/webtrit_callkeep_ios/    # public headers, incl. Generated.h (DO NOT EDIT)
```

---

## Delegates

| Delegate               | Registration                              | Purpose                                       |
|------------------------|-------------------------------------------|-----------------------------------------------|
| `CallkeepDelegate`     | `Callkeep().setDelegate(...)`             | Call lifecycle events                         |
| `PushRegistryDelegate` | `Callkeep().setPushRegistryDelegate(...)` | PushKit VoIP token updates                    |

`PushRegistryDelegate` receives only the VoIP token: `didUpdatePushTokenForPushTypeVoIP`, with
`null` when iOS invalidates it. An incoming VoIP push never reaches it: the plugin reports the
call to CallKit natively from the payload (`callId`, `handleType`, `handleValue`, `displayName`,
`hasVideo`), and Dart learns of the call from `CallkeepDelegate.didPresentIncomingCall`.

---

## Call groups

`setCallGroup` / `unsetCallGroup` present several calls as one CallKit call group. CallKit keeps
no readable record of who is grouped with whom, so the package keeps it on the Dart side
(`CallGroupAssignment`, a record of membership and nothing else: one group at a time, under
the name the caller gave it; a second name while one is live answers
`maximumCallGroupsReached`) and only ever tells CallKit what to do. `CallGroupCoordinator`
owns that record and runs each request as a sequence of stages against it, one request at a
time in the order they were made, so a release or a second name made while a grouping is in
flight is planned against what that grouping left: members
that left are ungrouped first, then the group that remains is stated in full as one transaction
of `CXSetGroupCallAction`s grouping every member with the first. The record changes only once
CallKit takes a stage, so a refused request leaves the record describing what CallKit still
shows and a retry asks again.

CallKit hands every `CXSetGroupCallAction` back through the provider delegate, the package's own
included. The plugin fulfils the ones it requested itself (remembered by action UUID until the
delegate performs them); only grouping started in the system call UI reaches
`CallkeepDelegate.performSetCallGroup`. `supportsGrouping` / `supportsUngrouping` are raised on
the calls for the request only and lowered when CallKit answers it, so the system UI never offers
merge or split controls the application did not ask for.

A member of a group is never held on its own: `setHeld` answers `callIsGrouped`, and a hold
CallKit itself puts on a member is fulfilled by the plugin without reaching the delegate. The
record follows the calls, and the coordinator is where every end path reports: a call that ends
leaves its group and its lifetime ends (a call reported under the same id afterwards is a new
one, not the one a request in flight was asked for), a provider reset and `tearDown` end the
session and let the next session's requests run ahead of the old session's stranded ones. A
request is about the session and the calls it was made in: the coordinator takes the session
and the lifetime of every named call when the request is made, before it waits its turn, and
checks them when its turn comes and again after every awaited stage - a request of a session
that ended is over, a member that ended or was replaced is left out - so neither a request that
waited in the queue nor a late answer records anything but what is still live, asks an
invalidated provider for anything, or touches the next session's groups.

The members of a group share one hold, and it follows the calls outside the group. CallKit keeps
one active and one held call, and grouping leaves each member on the hold it had as a separate
call - usually one active and one held, since the first call was held for the second to be
placed. The next call that went active then made CallKit end the active member ("Ending current
active call ... because call ... is going to go active"), and a room lost a participant. So the
plugin keeps every member held while a call outside the group is active or going active, and
resumed once none is. The hold changes ride in the same transaction as the request that moves a
call outside - `setCallGroup`, `startCall`, `answerCall`, `setHeld`, `endCall` - and follow a call
that ends on the far side as soon as CallKit reports it. They are the plugin's own and are
fulfilled without reaching the delegate. For this the native side keeps its own copy of the
membership, set by `setCallGroup`, emptied once CallKit has taken an ungrouping (a refused one
leaves the group standing, and its hold with it), and by the end of a member.

---

## Incoming queue

The option `queueIncomingWhileRinging` (off by default) keeps at most one of our incoming calls
ringing in CallKit. The calls that come while it rings wait outside CallKit, in the application,
which shows them; they enter CallKit as ordinary incoming calls as soon as nothing of ours rings
there any more.

Why the queue exists: with two of ours ringing in CallKit, the system's own Accept on one makes
CallKit end the other, and the call the user did not touch is declined. The end comes in a
transaction of its own, a millisecond before the answer, and carries no reason - it cannot be
told from a decline the user made. The queue keeps the state from forming: whichever call the
user takes, the other is kept.

A waiting call the user takes changes places with the one that rings: that one is taken out of
CallKit by the plugin and waits in turn, at the head of the queue, and the taken call enters
CallKit alone and is answered. Several calls wait in the order they came. The VoIP push of a
waiting call is still reported, under the UUID of a call of ours that lives in CallKit, which
CallKit refuses as a duplicate - the obligation is met and nothing enters the registry.

### Calls kept in the application in front

With `keepIncomingInAppInFront` as well (off by default), a call that comes while the application
is in front and one of our calls is in conversation waits in the application too: iOS shows
nothing over the application for it - no banner, no call-waiting screen - and the plugin's
call-waiting tone plays. It enters CallKit as an ordinary incoming call once the application goes
to the background (Home, the app switcher, the screen locked) or no call of ours is in
conversation any more; the Control Center or the Notification Center, which leave the application
in the foreground, let nothing in.

A waiting call taken in the application - during a conversation, or while another call rings,
which is then taken out of CallKit for it - enters CallKit as an outgoing call
(`CXStartCallAction`), whose start the plugin passes to the application as the answer of the
incoming call. An incoming report answered at once brings CallKit's own in-call screen over the
application for about a second (iPhone 12 mini, iOS 27), the application goes to the background
for it, and the call taken out comes back with the system's call-waiting screen; a start the
application makes in front brings up nothing. The call in conversation is held first, in a
transaction of its own, and so is a conference, and the start is asked for once CallKit's call
observer shows them on hold, at most a second later: riding with the start, the hold was still
being performed when the start went active, and iOS 16 ended the call in conversation (the holds
of a conference, every member of the room). A waiting call that ends during the wait gets no
start, and what was held goes off hold again. What this costs: iOS's call history lists the
answered call as outgoing.

With one call of ours held and another active, iOS builds the screen of a third call without
`Hold & Accept`: it offers `End & Accept` and `End Held & Accept`, and both end a call. With
`holdActiveBeforeThirdIncoming` the plugin holds the active call in CallKit before it reports the
third one, and reports it once CallKit's call observer shows the hold, at most a second later: on
iOS 16 the completion of the hold's transaction came before the hold was performed, and the screen
was built without it. The active call goes off hold again as soon as CallKit has the report;
neither change reaches the application. A third call that ends during the wait is still reported,
and ended at once.

---

## Mute after the audio session comes back

When CallKit activates the audio session again - a call that ended on the far side while the
others were held, for one - the session comes back with its input unmuted, and CallKit mirrors
that onto the calls as an unmute nobody asked for (`setUplinkMuted false ... userInitiated 0`,
measured 107 and 164 ms after the activation). Passed on, it unmuted a call the user had muted.
The plugin therefore refuses an unmute it did not request itself, for a call last known muted,
when it arrives within a second of an activation: CallKit keeps the call muted and
`performSetMuted` is not called. A person unmuting from the system UI or a headset cannot do it
that soon after the session comes up; one who somehow did presses again.

---

## Call audio engine

CallKit owns the audio session of a call: it activates the session for the call
(`provider:didActivateAudioSession:`) and deactivates it once the calls are over. A media engine
(WebRTC's audio module, for one) may record and play only in between. An engine started at any
other moment holds the microphone after CallKit has let the session go: the indicator stays on and
nothing stops it.

The plugin decides that moment natively, in the provider delegate, where CallKit's events arrive
in order. `CallkeepDelegate.didActivateAudioSession` / `didDeactivateAudioSession` reach Dart later
through Pigeon and can trail a call that has already ended; they are for information only, and
call audio is never started from them.

The engine may run while both hold:

- CallKit's audio session is active;
- CallKit lists a call of ours that has not ended. A held call counts. A cellular call or another
  application's call does not, although CallKit lists them too.

Holding the current call for the next one is when a media engine rebuilds its audio for the new
call. Closing the engine in that moment and opening it again races the rebuild: a second engine
starts, the close stops only that one, and the first keeps the microphone. WebRTC's
AVAudioEngine-based audio module did exactly that, so a held call keeps the engine open.

The answer is worked out again on every activation and deactivation, every call change the call
observer reports, a provider reset and a tear-down of the plugin. The gate hears only a change of
the answer, on the main queue, and each change is logged as
`[Callkeep] call audio engine open (activate)` or `... shut (<event>)`.

The plugin depends on no media engine. The application registers a gate, an object of
`WTPAudioEngineGate` that opens or shuts its engine, before Flutter's plugins come up:

```swift
import webtrit_callkeep_ios

final class CallAudioEngineGate: NSObject, WTPAudioEngineGate {
  func callkeepSetAudioEngineAvailable(_ available: Bool) {
    // open or shut the engine's audio here, keeping the order of the calls
  }
}

// In application(_:didFinishLaunchingWithOptions:):
// shut the engine first - the plugin tells the gate only when its answer changes,
// and the first answer comes with the first activation
WebtritCallkeepPlugin.setAudioEngineGate(gate)
```

The plugin keeps the gate for the life of the process; one gate serves every plugin instance,
and only the instance whose provider received the activation speaks to it. The phone application
adapts WebRTC this way in `phone/ios/Runner/AppDelegate.swift`, and its engine leaves the audio
session to CallKit.

Starting or answering a call sets the call category (`PlayAndRecord`, `VoiceChat`) only while the
session is not active. A session already active for another call keeps what that call set: the
speaker, the video chat mode.

### A start or an answer iOS refuses

After a cold restart iOS can refuse a call the application restores - its start or its answer -
with `invalidAction`, as if the user had not asked for it, although the application is in front.
The application goes on with such a call outside CallKit, and CallKit never activates the audio
session for it. The plugin therefore does it in CallKit's place: it sets the call category,
activates the session and opens the call audio engine
(`[Callkeep] start or answer refused (invalidAction) - call audio outside CallKit for ...`). The
call leaves this state when it ends (`endCall`, a call the plugin forgets) or when the plugin is
reset or torn down; with the last such call the engine is shut and the session deactivated
(`[Callkeep] audio session for calls outside CallKit released`). A refused answer of a call CallKit
already lists as connected - answered from the system's screen in the meantime - leaves nothing
outside CallKit: that call has its session from CallKit. Dart's `startCall` / `answerCall` still
completes with the refusal.

---

## iOS-only API

```dart
// Returns the current PushKit VoIP token, or null if not yet issued.
final token = await Callkeep().pushTokenForPushTypeVoIP();
```

---

## Required capabilities

In Xcode, enable:

- **Push Notifications**
- **Background Modes -> Voice over IP**

Without these, `reportNewIncomingCall` silently fails when the app is backgrounded.

---

## Code generation

```bash
# From this directory
../tool/pigeon.sh   # runs pigeon and strips the trailing whitespace its Kotlin and Objective-C generators leave
```

Never manually edit `lib/src/common/callkeep.pigeon.dart` or the Pigeon-generated
`Generated.h` and `Generated.m`. Commit the input file and all generated outputs together.

---

## Build & lint

```bash
flutter pub get
flutter analyze lib test
dart format --line-length 120 --set-exit-if-changed $(git ls-files 'lib/*.dart' 'test/*.dart' ':!:*.pigeon.dart')
```

---

## Key invariants

- No persistent background services - all background handling goes through CallKit/PushKit.
- `PushRegistryDelegate` is separate from `CallkeepDelegate`.
- Never block the main thread in CallKit delegate callbacks.
- Call audio runs only through the gate (see [Call audio engine](#call-audio-engine)); Dart never
  starts it from `didActivateAudioSession`.
- Minimum deployment target: iOS 13.0 (`webtrit_callkeep_ios.podspec`, `Package.swift`).

---

## Related packages

| Package                                                                                   | Description            |
|-------------------------------------------------------------------------------------------|------------------------|
| [`webtrit_callkeep`](../webtrit_callkeep/README.md)                                       | Public API aggregator  |
| [`webtrit_callkeep_platform_interface`](../webtrit_callkeep_platform_interface/README.md) | Shared interface       |
| [`webtrit_callkeep_android`](../webtrit_callkeep_android/README.md)                       | Android implementation |
