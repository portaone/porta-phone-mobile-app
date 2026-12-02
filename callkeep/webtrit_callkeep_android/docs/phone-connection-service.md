# PhoneConnectionService

**File**: `kotlin/com/webtrit/callkeep/services/services/connection/PhoneConnectionService.kt`

**Extends**: Android `ConnectionService`

**Process**: `:callkeep_core` (declared in `AndroidManifest.xml`)

**Annotation**: `@Keep`

## Responsibility

`PhoneConnectionService` is the Android Telecom `ConnectionService` implementation. It runs in the
`:callkeep_core` OS process and is the only component that interacts with Android Telecom directly.

Its responsibilities:

- Creates and destroys `PhoneConnection` objects on behalf of the Telecom framework.
- Handles per-call lifecycle actions (answer, decline, hang up, establish, update, mute, hold,
  etc.).
- Dispatches call lifecycle and media events to the main process via local broadcasts.
- Receives commands from the main process via explicit `startService` intents.

## AndroidManifest Declaration

```xml

<service android:name=".services.connection.PhoneConnectionService" android:process=":callkeep_core"
    android:exported="false"
    android:permission="android.permission.BIND_TELECOM_CONNECTION_SERVICE">
    <intent-filter>
        <action android:name="android.telecom.ConnectionService" />
    </intent-filter>
</service>
```

## Lifecycle Callbacks (Telecom-driven)

### `onCreate()`

- Initializes `ConnectionManager`, `PhoneConnectionServiceDispatcher`, `TelephonyUtils`.
- Initializes `ActivityWakelockManager` and `ProximitySensorManager`.

### `onCreateIncomingConnection(phoneAccountHandle, request)`

- Extracts the call metadata from the request Bundle.
- Refuses UUIDs cancelled before app presentation, including cancellation delivered before this
  process had a pending slot. Reports `IncomingFailure` explicitly; returning a failed connection
  does not trigger `onCreateIncomingConnectionFailed`.
- Creates and registers the `PhoneConnection`, then reports `IncomingConnectionReported`.
- If a deferred answer exists, posts it after Telecom finishes connection setup instead of
  reporting ringing. The posted callback checks connection identity; `onAnswer` ignores a
  connection already disconnected by cancellation.

### `onCreateOutgoingConnection(phoneAccountHandle, request)`

- Creates a `PhoneConnection` for the outgoing call (starts in STATE_DIALING).
- Calls `performEventHandle(OngoingCall, ...)`.

### `onCreateOutgoingConnectionFailed(phoneAccountHandle, request)`

- Calls `performEventHandle(OutgoingFailure, ...)` with the failure reason.

### `onDestroy()`

- Releases wake lock, unregisters broadcast receiver.

## Command Handling (`onStartCommand`)

Explicit `startService` intents arrive here. The intent action is a `ServiceAction` enum value
encoded as a string extra.

| `ServiceAction`           | Description                                                                                                                                                    |
|---------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `TearDownConnections`     | Call `hungUp()` on every `PhoneConnection`, then broadcast `TearDownComplete`                                                                                  |
| `ReleaseStrayConnections` | Before an outgoing call: `hungUp()` on every connection the app does not hold, then `StrayConnectionsReleased`; or `OngoingCall` when the call is already here |
| `ReserveAnswer`           | Store deferred answer for `callId` (call `ConnectionManager.reserveAnswer()`)                                                                                  |
| `CleanConnections`        | Clear all connections without hanging up                                                                                                                       |
| `ReplayAudioState`        | Re-emit audio state for all active connections (hot-restart recovery)                                                                                          |
| `ReplayConnectionStates`  | Re-fire `AnswerCall` broadcast for all answered connections (hot-restart recovery)                                                                             |
| `AnswerCall`              | Call `PhoneConnection.onAnswer()` for the specified call                                                                                                       |
| `DeclineCall`             | Call `PhoneConnection.onReject()`                                                                                                                              |
| `HungUpCall`              | Call `PhoneConnection.onDisconnect()`                                                                                                                          |
| `EstablishCall`           | Set connection to STATE_ACTIVE                                                                                                                                 |
| `UpdateCall`              | Update `PhoneConnection` metadata                                                                                                                              |
| `Muting`                  | `PhoneConnection.changeMuteState()`                                                                                                                            |
| `Holding`                 | `PhoneConnection.onHold()` / `onUnhold()`                                                                                                                      |
| `Speaker`                 | Route audio to speaker                                                                                                                                         |
| `AudioDeviceSet`          | Select audio device                                                                                                                                            |
| `SendDTMF`                | Send DTMF tone                                                                                                                                                 |
| `SetCallGroup`            | `handleCallGroup()`: declare the listed calls to be the one group                                                                                              |
| `UnsetCallGroup`          | `handleCallGroup()`: take the listed calls out of the group                                                                                                    |

## Final incoming registration cancellation

The main process returns `CALL_REJECTED_BY_SYSTEM` only after deciding that registration is
finished. Dart declines the server call on that result, so a later Telecom callback cannot make
the call valid again. `CancelIncomingCall` records that final decision in this backend, clears
pending and deferred-answer state, and hangs up an existing connection. The record survives
session cleanup; cancellation before `onCreateIncomingConnection` prevents subsequent creation.

This command uses the state-command transport: a refused `startService` is logged with the
call ID and does not synthesize a successful hangup. The main core suppresses late confirmation
and answer events and retries cancellation if such an event proves the backend call still exists.
These safeguards do not make a refused IPC command successful.

The standalone backend applies the same contract through its own typed `CancelIncomingCall`
command. Its cancelled IDs survive service recreation and session cleanup in the same process;
a queued incoming setup reports failure and neither shows a call nor reserves an answer.

## Call Groups

Telecom treats two self-managed connections of one application as rivals: it holds one whenever
the other becomes active, and destroys a connection that ignores its hold within about five
seconds. A group of calls is one thing to the user, and `handleCallGroup()` keeps that membership
here - Telecom is never told about it.

An `android.telecom.Conference` would be the sanctioned way to tell it, and it cannot be used
from a self-managed application. `Call.setConnectionProperties` in Telecom masks
`PROPERTY_SELF_MANAGED` off any call whose own `mIsSelfManaged` flag is not set ("ensure the
ConnectionService can't change the state of the self-managed property"), and that flag is set
only for connections - `CallsManager.createConferenceCall` never sets it. A conference therefore
arrives as an ordinary managed call (`prop=[]`, `voip=false`), the default dialer's
`InCallService` is bound to it, and the platform draws the group in its own in-call screen -
with a hang-up button that ends every call in the room. It also shows zero participants there,
because the children are self-managed and invisible to that service.

Nothing about the calls needs the conference. Telecom holds one of them either way; what
membership changes is that the hold is answered and travels no further, which is
`PhoneConnection.isGrouped` (see [phone-connection.md](phone-connection.md)). A room's audio is
mixed away from the device, so a leg carries the room whatever Telecom thinks of its state.

There is one group at a time, and it is read off the connections that carry it, so a membership
naming none of its members still ends it. `SetCallGroup` carries the whole membership: the listed
calls become the group and every other call leaves it. An empty list names no group and changes
nothing. `UnsetCallGroup` takes only the named calls out. One call is not a group, so any
membership that would leave a single call in it leaves nobody in it - the same rule the
standalone backend applies - and that covers both a membership of one and the last member
disconnecting on its own (`PhoneConnection.onStateChanged` -> `TelecomCallGroup.release`).

Membership is all that changes. A call crossing the boundary in either direction is left in the
state Telecom put it in, held or active: a member carries the room whichever state Telecom keeps
it in, so there is nothing to correct, and the application is the one that decides who is held
once the room is over.

This used to be more than a preference. While a connection advertised `CAPABILITY_SUPPORT_HOLD`
without `CAPABILITY_HOLD`, `CallsManager.canHold` was false for it, and taking a held call off
hold while another was active did not swap them - the same-source branch of
`holdActiveCallForNewCall` disconnected this application's held call outright ("Disconnect held
call %s before holding active call %s"). It was measured twice on a Xiaomi through exactly this
code: a leg of a room gone 20 ms after joining it, and a survivor gone 12 ms after the room ended.
The capability is declared now (see [phone-connection.md](phone-connection.md)), so that branch of
the arbitration swaps rather than disconnects; the rule here stands on its own reason.

The disagreement that leaves behind is bookkeeping: Telecom holds a call the application believes
is speaking. Resolving it belongs to the application, which does so once the other call is really
gone.

The pre-dial hang-up of an active connection in `startOutgoingCall()` never takes a group
member: the group is what Telecom holds for the new call.

### The group's hold around a call outside it

The membership and the hold the members share live in `TelecomCallGroup`, one instance per
process, owned by `ConnectionManager` (`connectionManager.callGroup`) and handed to every
`PhoneConnection` through its factory. Neither the connection nor the service reaches the other
for it.

Before a call outside the group goes active - established, answered or taken off hold - its
connection asks the group to hold every active member (`hold()`) and goes active only after
`TelecomCallGroup.FOCUS_SETTLE_MS`, once Telecom's focus has left them
(`activateAfterFocusSettles()`); with no active member of ours left there is nothing for
Telecom's arbitration to end (EMUI 12 disconnected a held member otherwise). When that call is
held or ends, `resumeLater()` makes one member active again after the same wait, unless another
call outside the group is still active or waiting. A hold or an end of the waiting call calls its
activation off (`cancelActivation()`). The members' hold is Telecom's bookkeeping only; the room
keeps its audio and the application is not told.

## Event Dispatch

All events sent to the main process go through `performEventHandle()`, which calls
`ConnectionServicePerformBroadcaster.handle.dispatch(event, extras)`.

See [ipc-broadcasting.md](ipc-broadcasting.md) for the full event catalogue.

## Key Collaborators

| Class                              | Role                                                                            |
|------------------------------------|---------------------------------------------------------------------------------|
| `ConnectionManager`                | Stores `PhoneConnection` instances and pending/terminated state                 |
| `TelecomCallGroup`                 | The call group on those connections and the hold it shares with outside calls   |
| `PhoneConnectionServiceDispatcher` | Routes lifecycle actions to the correct `PhoneConnection`                       |
| `ActivityWakelockManager`          | Acquires/releases wake lock for incoming calls                                  |
| `ProximitySensorManager`           | Manages proximity sensor for in-ear audio routing                               |
| `PhoneConnection`                  | Individual Telecom call object (see [phone-connection.md](phone-connection.md)) |

## Related Components

- [phone-connection.md](phone-connection.md) — individual call object created here
- [connection-manager.md](connection-manager.md) — call registry used here
- [ipc-broadcasting.md](ipc-broadcasting.md) — events dispatched from here
- [dual-process.md](dual-process.md) — explains why this runs in a separate process

## Shared membership rules

Group changes are computed by `CallGroup` before the adapter updates connection membership.
Membership remains internal to the backend; no Android conference is created. See
[Shared call connection and group](call-connection.md).
