# Crash reporting

What the app records in Crashlytics, and as what: a crash, a non-fatal event, or nothing.
Last reviewed: 2026-11-30.

## Why it is decided in one place

A Dart error that nothing catches does not take the app down. The zone and the framework hand it
to a global handler and the app goes on. If the handler records every such error as fatal, a
phone that was offline for a moment counts as a crashed app, the crash-free numbers of a brand
fall, and the crashes that are real are lost among the rest.

So what an error is recorded as is decided in `CrashlyticsUtils`
(`lib/utils/crashlytics_utils.dart`), not at the place that happened to see it.

## The paths

| Path | Where | Recorded by |
| --- | --- | --- |
| An error a feature caught and wants seen | any `catch` | `CrashlyticsUtils.recordError`, non-fatal unless the caller says otherwise; see below for what it drops |
| An error nothing caught | `runZonedGuarded` in `lib/main.dart` | `CrashlyticsUtils.recordUncaughtError` |
| An error the framework caught: a build, a gesture, an image | `FlutterError.onError` in `lib/main.dart` | `CrashlyticsUtils.recordFlutterError` |
| An error nothing caught in the push isolate | `_recordBackgroundError` in `lib/bootstrap.dart` | `CrashlyticsUtils.recordUncaughtError` |
| A `severe` log line of the call plugin | `_onRootLogRecord` in `lib/main.dart` | `FirebaseCrashlytics` directly, non-fatal |

None of them records anything in a debug build, unless a caller of `recordError` asks for it.

## What a caught error is recorded as

`recordError` records what it is given, with two exceptions that `CrashlyticsUtils.isWorthRecording`
names:

- a network failure (`SocketException`, `TimeoutException`, `TlsException`, `ClientException`),
  unless the caller passes `skipNetwork: false`;
- a `SessionRejection`, always. It is the server ending the session, `MainShell` acts on every
  one, and it lands in the `catch` of whichever request was in flight - which could only report
  it as a failure of its own.

So a `catch` that reports with `recordError` needs no branch of its own for either.

## What an uncaught error is recorded as

`CrashlyticsUtils.uncaughtErrorReport` decides, for the three paths that go through
`recordUncaughtError` and `recordFlutterError`:

| The error | Recorded as | Why |
| --- | --- | --- |
| `SocketException`, `TimeoutException`, `TlsException`, `ClientException` | nothing | The device was offline or the server unreachable; `recordError` skips the same set |
| A `SessionRejection` (`SessionMissingException`, `UnauthorizedException`, `UserNotFoundException`) | nothing | The server ended the session and `MainShell` already acts on it ([core_error_codes.md](core_error_codes.md)) |
| Any other `RequestFailure` | non-fatal | An answer of the server worth seeing; the app went on |
| An image that failed to load: `NetworkImageLoadException` | nothing | The picture is not there, as with a Gravatar asked to answer 404 when there is none |
| Any other error while loading or decoding an image | non-fatal | The source is outside the app |
| Everything else | fatal | A defect of the app: an emit after `close()`, a bad state, a failed cast |

An image failure is told from the same exception thrown elsewhere by the library the framework
names in `FlutterErrorDetails`, `image resource service`. It reaches the global handler even
from a widget that listens for errors: the listener is gone once the widget is disposed, and an
answer that arrives after that has nobody else to go to.

The log keeps every one of these, recorded or not: both handlers write a `severe` line first.

## When you write code that can fail

- A future you do not await needs its own error handler. Without one its failure is an uncaught
  error; a network failure is then dropped and anything else is recorded as a crash. See the
  `connect()` call in `MessagingBloc` for the shape.
- Do not report what follows every drop of the network. A worker that runs again on the next
  connect has nothing to say about a closed socket or a request nobody answered in time:
  `MessagingSocketException.isConnectionLoss` is how the messaging sync workers tell.
- A count is not a crash. An event recorded to see how often something happens is non-fatal, and
  is recorded from a function of its own: the console groups events by their top frames, so that
  is what keeps it one issue.
