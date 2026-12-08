# Android Architecture Overview

WebtritCallkeep Android runs across **two OS processes** and consists of several cooperating
services, broadcast-based IPC, and a Pigeon bridge to the Flutter layer.

## Component Index

| Document                                                   | Component                                                                   |
|------------------------------------------------------------|-----------------------------------------------------------------------------|
| [dual-process.md](dual-process.md)                         | Dual-process design, process boundaries, IPC contract                       |
| [plugin.md](plugin.md)                                     | `WebtritCallkeepPlugin` — Flutter plugin entry point                        |
| [callkeep-core.md](callkeep-core.md)                       | `CallkeepCore` / `InProcessCallkeepCore` — main-process state facade        |
| [foreground-service.md](foreground-service.md)             | `ForegroundService` — bound service, Pigeon host, Telecom bridge            |
| [connection-tracker.md](connection-tracker.md)             | `MainProcessConnectionTracker` — shadow call-state registry                 |
| [phone-connection-service.md](phone-connection-service.md) | `PhoneConnectionService` — Telecom `ConnectionService` in `:callkeep_core`  |
| [phone-connection.md](phone-connection.md)                 | `PhoneConnection` — single call object inside Telecom                       |
| [standalone-call-service.md](standalone-call-service.md)   | `StandaloneCallService` — the call backend where Telecom cannot host calls  |
| [call-connection.md](call-connection.md)                   | `CallConnection` / `CallGroup` — shared call state and membership           |
| [foreground-service.md](foreground-service.md)             | Call groups — declared membership, kept with the calls in the core          |
| [connection-manager.md](connection-manager.md)             | `ConnectionManager` — call registry inside `:callkeep_core`                 |
| [ipc-broadcasting.md](ipc-broadcasting.md)                 | `ConnectionServicePerformBroadcaster` — cross-process event bus             |
| [background-services.md](background-services.md)           | `IncomingCallService`, `ActiveCallService` — background foreground services |
| [screen-share-service.md](screen-share-service.md)         | `ScreenShareService` - the `mediaProjection` service of a screen share      |
| [pigeon-apis.md](pigeon-apis.md)                           | All Pigeon host and Flutter API definitions                                 |
| [models.md](models.md)                                     | `CallMetadata`, `CallHandle`, `AudioDevice`, and other data models          |
| [notifications.md](notifications.md)                       | Notification builders and channel management                                |
| [sounds.md](sounds.md)                                     | Ringtone and ringback: `FlutterAssetProvider` serves them from the APK      |
| [call-flows.md](call-flows.md)                             | End-to-end flows: incoming call, outgoing call, teardown                    |

## Shared backend models

[CallConnection and CallGroup](call-connection.md) hold backend-independent call state and
membership rules. Telecom and standalone retain their own platform effects and process ownership.

## High-Level Diagram

```text
┌──────────────────────────────────────────────────────────────────┐
│  main process                                                    │
│                                                                  │
│  Flutter Engine                                                  │
│    └── WebtritCallkeepPlugin                                     │
│          ├── Pigeon host APIs (ForegroundService)                │
│          └── Bootstrap APIs (PushNotification)                   │
│                                                                  │
│  ForegroundService  (bound, PHostApi)                            │
│    ├── MainProcessConnectionTracker  (shadow call state)         │
│    └── CallkeepCore  (facade → :callkeep_core)                   │
│                                                                  │
│  IncomingCallService   (one-shot foreground service)             │
│  ActiveCallService     (active call foreground service)          │
│  ScreenShareService    (mediaProjection, while sharing)          │
│                                                                  │
│  ◄── broadcasts ──────────────────────── broadcasts ──►          │
│  ◄── startService intents ──────────────────────────────►        │
└──────────────────────────────────────────────────────────────────┘
          │ broadcasts / startService            ▲ broadcasts
          ▼                                      │
┌──────────────────────────────────────────────────────────────────┐
│  :callkeep_core process                                          │
│                                                                  │
│  PhoneConnectionService  (Android ConnectionService)            │
│    ├── ConnectionManager  (call registry)                        │
│    ├── PhoneConnection (×N)  (individual Telecom call)           │
│    └── PhoneConnectionServiceDispatcher                          │
└──────────────────────────────────────────────────────────────────┘
          │                                      ▲
          ▼                                      │
┌──────────────────────────────────────────────────────────────────┐
│  Android Telecom / System                                        │
└──────────────────────────────────────────────────────────────────┘
```

## Key Design Constraints

- **Never touch connection state via `ConnectionManager.instance` from the main
  process.** The connections live only in the `:callkeep_core` JVM. Use `CallkeepCore.instance`
  instead. One sanctioned exception: dropping the main-process `pendingCallIds` pre-registration
  in `clearAndMarkEndCallDispatched` (see [connection-tracker.md](connection-tracker.md)).
- **`CallMetadata` must NOT implement `Parcelable`.** The system process (`system_server`) attempts
  to deserialize Parcelables, which causes `ClassNotFoundException`. Use Bundle serialization
  (`toBundle()` / `fromBundle()`) instead.
- **Pigeon files are auto-generated.** Do not edit `Generated.kt` manually. Regenerate with:
  `../tool/pigeon.sh   # runs pigeon and strips the trailing whitespace its Kotlin and Objective-C generators leave`
- **Background isolate entry points** must be annotated with `@pragma('vm:entry-point')` on the
  Dart side.
- **Cross-process broadcasts must be app-scoped** (`.setPackage(packageName)`) to prevent
  interception by third-party apps.
