# Signaling Architecture

## Layer Overview

The signaling stack has three layers. Each layer knows only the one below it — never above.

```
┌─────────────────────────────────────────────────────────────┐
│  Consumers  CallBloc · PushNotificationIsolateManager       │
│  What they know: app lifecycle, network, active calls        │
│  What they do:   decide WHEN to reconnect, handle state      │
├─────────────────────────────────────────────────────────────┤
│  SignalingModule                                             │
│  What it knows: WebSocket protocol, disconnect codes        │
│  What it does:  owns client lifecycle, emits typed events,  │
│                 recommends reconnect delay                   │
├─────────────────────────────────────────────────────────────┤
│  WebtritSignalingClient                                      │
│  What it knows: raw WebSocket frames, JSON protocol         │
│  What it does:  connects, sends requests, fires callbacks   │
└─────────────────────────────────────────────────────────────┘
```

---

## WebtritSignalingClient — raw WebSocket adapter

Single-use object. Created via `connect()`, unusable after disconnect.

**Public API:**

```dart
// Create
static Future<WebtritSignalingClient> connect(baseUrl, tenantId, token, force)

// Register callbacks (single-use — throws if called twice)
void listen({
  required onStateHandshake,   // server sent line state snapshot
  required onEvent,            // IncomingCallEvent, HangupEvent, etc.
  required onError,            // socket / protocol error
  required onDisconnect,       // socket closed
})

// Send a request and await server acknowledgement
Future<void> execute(Request request)

// Graceful close
Future<void> disconnect([int? code, String? reason])
```

**Internals:**

- Subscribes to `WebSocketChannel.stream` internally — not exposed outside
- Routes inbound JSON to the appropriate callback
- Keepalive and receive watchdog: how a dead connection is noticed and given up -
  [connection_liveness.md](../../packages/signaling/docs/connection_liveness.md)
- Transaction map: each `execute()` registers a `Completer` keyed by transaction ID; resolved when matching response arrives

```
WebSocket frame → _wscStreamOnData(rawJson)
                    ├── "handshake":"state"      → onStateHandshake()
                    ├── "handshake":"keepalive"  → resolves keepalive transaction
                    ├── "event":...              → onEvent()
                    ├── "response":...           → resolves request transaction
                    └── unknown                 → onError()
```

---

## SignalingModule — protocol event source

Wraps `WebtritSignalingClient` lifecycle and converts the callback API into a
broadcast stream. Knows the WebSocket protocol — nothing about the app.

**What it owns:**

- `WebtritSignalingClient` lifecycle (`connect` / `disconnect` / `dispose`)
- Disconnect code interpretation — protocol knowledge:
  - code 4441 → `Duration.zero` (fast reconnect, server evicted a duplicate session)
  - `protocolError` → `null` (do not reconnect)
  - everything else → `kSignalingClientReconnectDelay`
- Session replay buffer — late subscribers receive all events from the current session

**What it does NOT know:**

- App lifecycle (`AppLifecycleState`)
- Network availability
- Active calls or call state
- Whether reconnect should happen at all — it only provides `recommendedReconnectDelay`

**Public API (`SignalingModuleImpl` from `signaling_service_platform_interface`):**

```dart
SignalingModuleImpl({
  required String coreUrl,
  required String tenantId,
  required String token,
  required TrustedCertificates trustedCertificates,
})

// Per-subscriber stream. Replays buffered lifecycle and handshake events
// from the current session (SignalingProtocolEvent is NOT replayed),
// then continues with live events.
Stream<SignalingModuleEvent> get events;

bool get isConnected;

// Send a request. Returns null when not connected.
Future<void>? execute(Request request);

// Fire-and-forget. Clears the session buffer. Result arrives via events.
void connect();

Future<void> disconnect();
Future<void> dispose();
```

**Event stream:**

```dart
sealed class SignalingModuleEvent {}

class SignalingConnecting       extends SignalingModuleEvent {}
class SignalingConnected        extends SignalingModuleEvent {}

class SignalingConnectionFailed extends SignalingModuleEvent {
  final Object error;
  final bool isRepeated;            // true if same error as previous attempt
  final Duration recommendedReconnectDelay;
}

class SignalingDisconnecting    extends SignalingModuleEvent {}

class SignalingDisconnected extends SignalingModuleEvent {
  final int? code;
  final String? reason;
  final SignalingDisconnectCode knownCode;
  final Duration? recommendedReconnectDelay;
  // null  → do not reconnect (protocolError)
  // zero  → reconnect immediately (code 4441)
  // 3s    → standard slow reconnect
}

class SignalingHandshakeReceived extends SignalingModuleEvent {
  final StateHandshake handshake;   // full line state snapshot from server
}

class SignalingProtocolEvent extends SignalingModuleEvent {
  final Event event;                // IncomingCallEvent, HangupEvent, etc.
}
```

**Session replay buffer:**

`connect()` clears the buffer. Each `_emit()` delegates to `SignalingEventBuffer.onEvent()`
which adds lifecycle/handshake events to the buffer and broadcasts all events live.
The `events` getter subscribes to the live stream first (so no future events are missed),
then synchronously replays buffered events:

```
connect() called
  → buffer.clear()
  → _connectAsync() fires

events fired: Connecting, Connected, HandshakeReceived → stored in buffer + live broadcast
events fired: SignalingProtocolEvent (ICE, call events) → live broadcast only, NOT buffered

Late subscriber calls module.events
  → subscribes to live stream (no gap)
  → receives replay: Connecting, Connected, HandshakeReceived
  → then receives future live events normally
```

`SignalingProtocolEvent` is intentionally excluded from the buffer — protocol events
are transient and replaying them to a late subscriber produces incorrect behaviour.

This allows `SignalingModule` to be created and connected in `initState()`,
before `CallBloc` is built. `CallBloc` receives the full session history when
it eventually subscribes.

---

## Reconnect — responsibility split

The module emits `recommendedReconnectDelay` as a protocol hint.
The consumer owns the reconnect decision because only it knows the full context.

```
Module knows:                     Consumer knows:
─────────────                     ──────────────
Which disconnect code arrived  →  Whether the app is in the foreground
What it means for the protocol →  Whether a network connection is available
How long to wait (delay hint)  →  Whether there are active calls
                                  Whether the controller is still alive
```

**The session** owns reconnect scheduling and failure reporting: `MainShell` makes the
`SignalingReconnectController` with the module and the app's lifecycle source (`AppLifecycle`),
which the controller follows itself. `CallBloc` has no reconnect logic and no module; it tells the
controller what it sees (network, active calls, a call that needs the connection now) through
`SignalingReconnect`.

**`SignalingForegroundIsolateManager`** manages its own lightweight timer directly:

```dart
case SignalingConnectionFailed(:final error, :final recommendedReconnectDelay):
  _scheduleReconnect(recommendedReconnectDelay);
case SignalingDisconnected(:final recommendedReconnectDelay):
  if (recommendedReconnectDelay != null) _scheduleReconnect(recommendedReconnectDelay);
```

**`PushNotificationIsolateManager`** never reconnects — the isolate is short-lived by design.
On `SignalingConnectionFailed` it calls `_onSignalingError(error)` which releases the call and
completes the run future with an error.

---

## SignalingReconnectController

Centralises all reconnect logic and connection-failure decisions for the session's signaling.
Lives in `lib/services/signaling/signaling_reconnect_controller.dart`; `MainShell` creates it in
`initState()`, right after the module (so it is the module's first listener), and disposes it first
when the session goes. `CallBloc` holds it only as `SignalingReconnect` - the four `notify*` calls.
A failure it gives up waiting on goes to `reportSignalingFailure`
(`lib/services/signaling/signaling_failure_report.dart`): log, and Crashlytics for the unexpected
codes. A connect attempt that never got a socket has no code at all and is only logged: it
follows every loss of the network, and a report of it would carry nothing.

**Constructor:**

```dart
SignalingReconnectController({
  required SignalingModule signalingModule,
  required AppLifecycle appLifecycle,                        // the app's one lifecycle source
  void Function(SignalingFailureInfo)? onConnectionFailed,   // the shell: reportSignalingFailure
  void Function(bool isAvailable)? onConnectionPresenceChanged,
  int notifyAfterConsecutiveFailures = 2,  // notify after this many consecutive failures
  bool reconnectEnabled = true,
})
```

**App lifecycle** - from `AppLifecycle.state`: `_appActive` turns false when the app is put
away, `paused` or `detached` (`isAppLifecycleAway`), and true again only when it is `resumed`.
Inactive, hidden and an unknown state change nothing: a web window without focus reports
inactive or hidden and never paused, split screen and the notification shade report inactive,
and a socket dropped then must still be reconnected - the web has no push to fall back on. `_appActive` starts from the state at construction (a controller built
while the app is put away does not reconnect as if it were seen) and follows its changes:

| Change | Effect |
|--------|--------|
| to `resumed`, from any state (the background, the notification shade, a system dialog, a hidden web tab) | `_appActive = true`; without active calls forget the old session (`_wasConnected = false`); reset failures; schedule fast reconnect (`force = true`) |
| to `paused` or `detached` | `_appActive = false`; without active calls forget the session, cancel the timer, reset failures - the connection is kept |

**Call activity / connectivity notification API:**

| Method | Effect |
|--------|--------|
| `notifyForceReconnect()` | schedule fast reconnect with `force = true` |
| `notifyHasActiveCalls({hasActiveCalls})` | update `_hasActiveCalls` (the bloc reports every change); when the last call ends out of front: stop reconnecting as on leaving the front, keep the connection (in the persistent mode it is the foreground service's) |
| `notifyNetworkAvailable()` | `_networkActive = true`, schedule fast reconnect |
| `notifyNetworkUnavailable()` | `_networkActive = false`, disconnect, emit `presence = false` |
| `dispose()` | cancel timer + cancel subscription + stop following the lifecycle |

**Guard chain in `_scheduleReconnect`:**

```dart
void _scheduleReconnect(Duration delay, {bool force = false}) {
  if (!_reconnectEnabled) return;
  _reconnectTimer = Timer(delay, () {
    if (_disposed)                                 return;
    if (!force && !_appActive && !_hasActiveCalls) return; // backgrounded and no active calls
    if (!force && !_networkActive)                 return; // no network
    if (!force && _module.isConnected)             return; // already connected (e.g. wifi→mobile)
    _module.connect();
  });
}
```

**Failure notification logic (`_onEvent`):**

- `SignalingConnected` → reset `_consecutiveFailures`, `_wasConnected = true`, emit `presence = true`
- `SignalingConnectionFailed` when `_wasConnected` was true → notify immediately (established session dropped), schedule reconnect
- `SignalingConnectionFailed` otherwise → increment counter; notify only when counter reaches `_notifyThreshold` (default 2), schedule reconnect
- `SignalingDisconnected` with `recommendedReconnectDelay != null` → notify immediately (unexpected drop), schedule reconnect
- `SignalingDisconnected` with `recommendedReconnectDelay == null` (intentional) → no action

---

## Consumers

### SignalingInbound (main isolate, the session)

`lib/app/session/signaling_inbound.dart`. The one place that splits the session's events between
features: `SignalingInbound.consumerOf(event)` names the single consumer of an event, and each
feature's stream carries only what it owns. The call stream takes the connection, the handshake and
the session and global events; `message_summary_update` goes to voicemail, whose stream says when
to read the box again (that event, and every handshake: the module does not replay protocol events,
so a change said while the session was down is read then). An event of no consumer goes nowhere
(logged) instead of reaching `CallBloc` by default. An error of the module's stream goes to the call
stream only. The streams are made once (`late final`), so a widget handed one again sees the same
stream.

It holds no subscription: each listener of a feature's stream takes a fresh `module.events` when it
listens, so it gets the module's replay and hears events in the order it subscribed (the reconnect
controller, created first, hears an event before `CallBloc`).

### CallBloc (main isolate)

Holds no `SignalingModule`. It is given:

- `signalingEvents` - the routed call stream (`SignalingInbound.call`), mapped to internal BLoC
  events;
- `callSignaling` - `CallSignaling` (`lib/features/call/services/call_signaling.dart`), the call
  feature's port: `execute` (the module's contract), `send` (what became of a request as a value:
  `SignalingSent` / `SignalingNotSent` / `SignalingLost` / `SignalingRefused`; the transfers use it),
  `response` / `responseUntil` (the answer to a request by its transaction, heard on the routed
  call stream; given up at its timeout or when `until` completes), `exchange` (a request sent and
  the server's word on it waited for, listening from before it goes: the refusal of an update
  uses it), `isConnected`,
  `sessionHandshake` and the cancel guards. The port has no stream of events. `ModuleCallSignaling`
  is its adapter over the module, made by the shell;
- `signalingReconnect` - the session's reconnect policy, as above.

`test/architecture/signaling_boundary_test.dart` keeps the seam: in `lib/features` the
`SignalingModule` type is allowed only in the port's adapter and the background isolate.

```dart
// Translates the call feature's signaling events - what the shell's
// SignalingInbound routes to calls - into BLoC state-transition events.
_signalingSubscription = signalingEvents.listen((event) {
  switch (event) {
    case SignalingConnecting():
      add(const _SignalingClientEvent.connecting());
    case SignalingConnected():
      add(const _SignalingClientEvent.connected());
    case SignalingConnectionFailed(:final error):
      add(_SignalingClientEvent.failed(error));
    case SignalingDisconnecting():
      add(const _SignalingClientEvent.disconnecting());
    case SignalingDisconnected(:final code, :final reason):
      add(_SignalingClientEvent.disconnected(code, reason));
    case SignalingHandshakeReceived(:final handshake):
      _handleHandshakeReceived(handshake);
    case SignalingProtocolEvent(:final event):
      _handleSignalingEvent(event);
  }
});
```

CallBloc-side reconnect edges (`onChange` background call-active notify, and the `onError`
catch-all / where call finalization actually happens) are documented with the rest of the
CallBloc internals in
[`features/call_arch.md`](../features/call_arch.md) ->
"Signaling edges (`onChange` / `onError`)".

### IsolateManager (background isolates)

**`PushNotificationIsolateManager`** — never reconnects. Opened once per incoming push
notification, connects to signaling, handles the call, then releases.

Public API: `run(CallkeepIncomingCallMetadata? metadata) → Future<void>` / `close() → Future<void>`.

```dart
_signalingSubscription = _signalingModule.events.listen((event) {
  switch (event) {
    case SignalingConnecting():
      logger.info('Signaling: connecting');
    case SignalingConnected():
      logger.info('Signaling: connected');
    case SignalingHandshakeReceived(:final handshake):
      _onHandshake(handshake);       // populates _lines, _incomingCallEvents
    case SignalingProtocolEvent(:final event):
      _onProtocolEvent(event);       // IncomingCallEvent, HangupEvent, UnregisteredEvent
    case SignalingConnectionFailed(:final error):
      _onSignalingError(error);      // logs and releases call — never reconnects
    case SignalingDisconnected():
      logger.info('Signaling: disconnected');
  }
});
```

**`SignalingForegroundIsolateManager`** (Android background service) — manages its own
lightweight reconnect timer. Reconnects after `SignalingConnectionFailed` and unexpected
`SignalingDisconnected` while `_started == true`.

---

## Dependency diagram

```
bootstrap.dart
  └── WebtritSignalingService.setModuleFactory(createSignalingModule)
  └── WebtritSignalingService.setCallEventHandler(onSignalingBackgroundCallEvent)   // Android only

MainShellState.initState()
  └── SignalingServiceFactory.create(config, mode)   // lib/utils/signaling_service_factory.dart
         │  default: WebtritSignalingService(config, mode, startPendingTimeout)
         │  implements SignalingModule directly
         │  delegates events/execute/connect to platform instance
         │
         │  Stream<SignalingModuleEvent>  (replay buffer → live events)
         │
         ├──► SignalingReconnectController  (lib/services/signaling; made and disposed by MainShell)
         │      fed by: AppLifecycle (lifecycle); CallBloc through SignalingReconnect (network, active calls)
         │      drives: connect() / disconnect(); onConnectionFailed → reportSignalingFailure
         │
         ├──► SignalingInbound          (lib/app/session; a fresh events stream per listener)
         │      └──► call stream ──► CallBloc   (main isolate; holds no module)
         │             commands through CallSignaling (ModuleCallSignaling over the module)
         │
         └──► background isolates
               PushNotificationIsolateManager — direct WebSocket (no FGS), no reconnect, run()/close() API
               SignalingForegroundIsolateManager — FGS (persistent mode only), own timer, reconnects while started


WebtritSignalingClient  ←  owned by SignalingModuleImpl  (1 instance at a time)
  callbacks: onStateHandshake · onEvent · onError · onDisconnect
  commands:  execute(Request) · disconnect()
```

---

## Push-bound handoff mechanism (Android)

When the app is in push-bound mode, two isolates may open a direct WebSocket
for the same incoming call. The plugin uses `IsolateNameServer` (process-scoped
C++ runtime, shared across all Dart VMs in the process) to let the later isolate
signal the earlier one to shut down.

**Role detection — `_handoffCallback != null`:**

The plugin does not know about "Activity" or "push isolate" as concepts.
It detects the role of each isolate purely by whether `setHandoffCallback()` was
called before `_startDirect()`:

| `_handoffCallback` | Role | Behaviour in `_startDirect()` |
|--------------------|------|-------------------------------|
| set | Push isolate | Registers `ReceivePort` under `kPushHandoffPortName` in `IsolateNameServer`; waits for a signal |
| null | Non-push isolate | On `SignalingConnected`, looks up `kPushHandoffPortName`; sends null if found |

In practice the non-push isolate is always the Activity, but the mechanism is
agnostic — any isolate that omits `setHandoffCallback()` will act as the signaller.

**Sequence:**

```
Push isolate
  setHandoffCallback(callback)        ← registers _handoffCallback
  _startDirect()
    isPushIsolate = true
    ReceivePort registered as kPushHandoffPortName in IsolateNameServer
    WebSocket opens, push isolate handles incoming call

Non-push isolate (Activity)
  _startDirect()
    isPushIsolate = false
    WebSocket opens
    SignalingConnected →
      lookupPortByName(kPushHandoffPortName) → found
      port.send(null)                 ← signals push isolate

Push isolate receives signal
  _handoffCallback()                  ← notifyActivityTookOver()
  IsolateManager completes early, push WebSocket closes
```

**Parallel path — code 4441:**

The server also sends `controllerForceAttachClose` (code 4441) to the push
isolate when it detects a duplicate session. This produces
`SignalingDisconnected(recommendedReconnectDelay: Duration.zero)`, which the
`IsolateManager` treats as an early-exit signal. Whichever path fires first
(handoff port or 4441) closes the push session.

---

## Decisions

| Question | Decision |
|---|---|
| `connect()` — Future or fire-and-forget? | **Fire-and-forget.** Returns immediately; result arrives via stream. Two channels for the same fact would be redundant. |
| Error deduplication | **`_lastConnectErrorString` in the module.** Protocol detail — avoids spamming the same error. `isRepeated: bool` added to `SignalingConnectionFailed`; consumer decides what to show. |
| `recommendedReconnectDelay` in `SignalingConnectionFailed` | **Yes.** Consistent with `SignalingDisconnected`. Consumer never hardcodes delays. |
| Replay buffer | **Manual `List` + `connect()` clear.** `rxdart` is in the project but `ReplaySubject` has no `clear()` in v0.28. A manual buffer gives full control with no external dependency. |
| Early connect (before CallBloc) | **`initState()` in `MainShellState`.** Module connects while the widget tree is built. Late subscribers get the full session history via the replay buffer. |
| Reconnect extraction | **`SignalingReconnectController`, owned by the session.** All reconnect scheduling, failure counting, and connection-presence tracking are out of `CallBloc`, in `lib/services/signaling`; `MainShell` makes and disposes the controller, `CallBloc` only notifies it through `SignalingReconnect`. |
| Feature routing | **`SignalingInbound` (`lib/app/session`).** One classifier names the consumer of each event; a feature's stream carries only its own; no subscription of its own, a fresh module stream per listener. `CallBloc` holds no module: events through the routed call stream, requests through the `CallSignaling` port. Guarded by `test/architecture/signaling_boundary_test.dart`. |
