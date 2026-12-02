# Dual-Process Architecture

## Overview

The Android implementation intentionally runs in two OS processes to satisfy Android's requirement
that `ConnectionService` (which handles phone calls) can be alive and responsive even when the
application process is killed.

| Property            | `main` process                                    | `:callkeep_core` process            |
|---------------------|---------------------------------------------------|-------------------------------------|
| **Host class**      | `ForegroundService`, `IncomingCallService`, etc.  | `PhoneConnectionService`            |
| **Flutter engine**  | Yes (foreground, push isolates)                   | No                                  |
| **Android Telecom** | Indirect (via IPC)                                | Direct (owns `Connection` objects)  |
| **Lifetime**        | Tied to app / foreground service                  | Tied to Telecom connection lifetime |

The process split is declared in `AndroidManifest.xml`:

```xml

<service android:name=".services.connection.PhoneConnectionService" android:process=":callkeep_core"
    android:exported="false"
    android:permission="android.permission.BIND_TELECOM_CONNECTION_SERVICE">
    <intent-filter>
        <action android:name="android.telecom.ConnectionService" />
    </intent-filter>
</service>
```

All other services omit `android:process` and therefore run in the default main process.

## IPC Mechanisms

Two mechanisms carry data between processes:

### 1. App-Scoped Broadcasts

Used for **event notifications** that the receiver handles asynchronously.

- Sender calls `context.sendBroadcast(intent.setPackage(packageName))`.
- Receiver registers with `registerReceiverCompat`.
- Events flow one way, `:callkeep_core` -> main: call lifecycle events (`AnswerCall`, `HungUp`,
  `IncomingConnectionReported`, media events, etc.) and the `TearDownComplete` ack.

See [ipc-broadcasting.md](ipc-broadcasting.md) for the full event catalogue.

### 2. Explicit `startService` Intents

Used for **commands** where delivery must be guaranteed (broadcasts can be dropped if the receiver
is not yet registered).

- main → `:callkeep_core` commands: `TearDownConnections`, `ReserveAnswer`, `CancelIncomingCall`,
  `CleanConnections`, `ReplayAudioState`, `ReplayConnectionStates`, `ReleaseStrayConnections`, and per-call commands
  (`AnswerCall`, `DeclineCall`, `HungUpCall`, `EstablishCall`, `UpdateCall`, `Muting`,
  `Holding`, `Speaker`, `AudioDeviceSet`, `SendDTMF`).

`PhoneConnectionService.onStartCommand()` routes each intent by `ServiceAction` enum.

**What an undelivered command means.** An app-side `startService` here never starts the
incoming-call flow - Telecom does that, binding `:callkeep_core` itself (`BIND_AUTO_CREATE`)
when a call is reported to it, and the manifest entry on `PhoneConnectionService` says so. It is
an ordinary service start otherwise: it brings the process up when it is not running (a device
log shows `ReplayConnectionStates` doing exactly that on delegate attach). So a command goes
undelivered only when the system refuses the start - background-start restrictions on API 26+,
an OEM throttle - and a refused command is lost, not a no-op. The two command families pay for
that differently:

- The **state commands** (`TearDown`, `TearDownConnections`, `CleanConnections`, `ReserveAnswer`,
  `CancelIncomingCall`, `ReplayAudioState`, `ReplayConnectionStates`, `ReleaseStrayConnections`,
  `SetCallGroup`, `UnsetCallGroup`) go through `PhoneConnectionService.command()`. A loss is
  logged at WARN with what the command carried.
  `ReleaseStrayConnections` acks itself the same way as the tear-down below, so an outgoing
  call does not wait for a reply that cannot come.
  `TearDownConnections` additionally acks itself with a synthesised `TearDownComplete`, so
  `ForegroundService.tearDown()` does not wait out `TEAR_DOWN_ACK_TIMEOUT_MS` - the same as the
  standalone sender. A lost `ReserveAnswer` is a lost Answer tap; the log line is the evidence.
  A lost `CancelIncomingCall` is sent again by the core when a late lifecycle event for that
  call arrives, since the event proves the backend is reachable.
- The **per-call commands** go through `communicate()` and act on a call that exists by the time
  they are sent. An undelivered one leaves that call hanging, so the sender ends it (`HungUp`)
  rather than letting it sit.

## State Synchronization

Because the two processes have independent JVM heaps, call state must be explicitly synchronized:

- The main process maintains `MainProcessConnectionTracker` (see
  [connection-tracker.md](connection-tracker.md)) — a shadow copy of Telecom connection state.
- `:callkeep_core` maintains `ConnectionManager` (
  see [connection-manager.md](connection-manager.md))
  — the authoritative registry of live `PhoneConnection` objects.
- On app hot-restart, `ForegroundService.onDelegateSet()` sends `ReplayAudioState` and
  `ReplayConnectionStates` commands so `:callkeep_core` re-fires its current state to a freshly
  attached Flutter engine.

A main process that died and came back starts with an empty tracker, while `:callkeep_core` -
and Telecom - may still hold its calls. The replay above re-seeds a call the app is going to
take over; a connection the app never asks for again is one only `:callkeep_core` knows of.
`ForegroundService.startCall` therefore asks `:callkeep_core` to hang such connections up before
it places an outgoing call, see "Outgoing Call" in [call-flows.md](call-flows.md).

## Critical Rules

1. **Never read connection state from `ConnectionManager.instance` in the main
   process.** Its connections exist only in the `:callkeep_core` JVM; in the main process the
   object holds no connections. All main-process call operations go through `CallkeepCore`.
   The one sanctioned main-process touch is dropping the `pendingCallIds` pre-registration
   (populated in the main-process heap by `checkAndReservePending`) via
   `clearAndMarkEndCallDispatched` -- see
   [connection-tracker.md](connection-tracker.md).
2. **Never send global broadcasts.** Always call `.setPackage(context.packageName)` to scope
   broadcasts to the app.
3. **Prefer explicit intents for commands**, broadcasts for events.
