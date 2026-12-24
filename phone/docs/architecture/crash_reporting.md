# Crash reporting

What the app records in Crashlytics, and as what: a crash, a non-fatal event, or nothing.
Last reviewed: 2026-12-01.

## Why it is decided in one place

A Dart error that nothing catches does not take the app down. The zone and the framework hand it
to a global handler and the app goes on. If the handler records every such error as fatal, a
phone that was offline for a moment counts as a crashed app, the crash-free numbers of a brand
fall, and the crashes that are real are lost among the rest.

So what an error is recorded as is decided in `CrashlyticsUtils`
(`lib/utils/crashlytics_utils.dart`), not at the place that happened to see it.

## Which builds report

`CrashlyticsUtils.collectsReports` decides, and `_configureCrashReporting` (`lib/bootstrap.dart`)
applies it at every start, in the platform step, as soon as Firebase is up:

| Build | Reports |
| --- | --- |
| Debug | no |
| Release with the version `0.0.0` | no |
| Any other release | yes |

`0.0.0` is the placeholder of `pubspec.yaml`. A build of a brand always replaces it, so a release
build that still carries it was made on a developer's machine and runs against a test backend.
What happens to it there - a crash forced with `adb shell am crash`, a call through a stack that
is half up - used to land in the brand's statistics next to its users'. To get reports from a
local release build, give it a version: `--build-name=0.0.1`.

The setting is written both ways at every start because Crashlytics keeps it for the install: a
build that reports, installed over one that did not, would otherwise stay silent. A build that
does not report also drops what it had queued, so nothing is sent later by the build that
replaces it.

A brand configured with the version `0.0.0` does not report either. Its version is the thing to
change.

## The paths

| Path | Where | Recorded by |
| --- | --- | --- |
| An error a feature caught and wants seen | any `catch` | `CrashlyticsUtils.recordError`, non-fatal unless the caller says otherwise; see below for what it drops |
| An error nothing caught | `runZonedGuarded` in `lib/main.dart` | `CrashlyticsUtils.recordUncaughtError` |
| An error the framework caught: a build, a gesture, an image | `FlutterError.onError` in `lib/main.dart` | `CrashlyticsUtils.recordFlutterError` |
| An error nothing caught in the push isolate | `_recordBackgroundError` in `lib/bootstrap.dart` | `CrashlyticsUtils.recordUncaughtError` |
| An error line of the call plugin's native log | `_onRootLogRecord` in `lib/main.dart` | `CrashlyticsUtils.recordNativeLogError`, non-fatal |
| A diagnostic report: a call the platform would not start, or a report a person sends | `DiagnosticServiceImpl` in `lib/services/diagnostic/` | `CrashlyticsUtils.reportServiceError`; see below |

None of them records anything in a debug build, unless a caller of `recordError` asks for it; and
what a release build records is sent only if the build reports at all, see above.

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

## Which frame an event is filed under

Crashlytics files an event under the frame its trace starts with, and to it every Dart frame is
the app. An error raised inside a library is therefore filed under the library: every `add` after
`close()` under `Bloc.add`, every failed request under the one method of the HTTP client,
whichever feature made the call. One issue then holds unrelated defects, and its title follows
whatever event came last.

So `recordError`, `recordUncaughtError` and `recordFlutterError` put the first frame of the app
itself on top of the trace (`CrashlyticsUtils.blameAppFrame`). The frame is repeated, not moved:
the trace as it was follows whole, so a report reads

```
PushTokensBloc.retrieveAndStoreFcmToken     <- names the issue
_BroadcastStreamController.add              <- the trace as it was, from here down
Bloc.add
PushTokensBloc.retrieveAndStoreFcmToken
PushTokensBloc._onStarted
```

and still says what was being called and in what order. Frames of Dart, Flutter, other packages
and our own packages outside `lib/` do not count as the app. The frames of the reporting code
itself, `lib/utils/crashlytics_*`, are dropped from the top; anywhere below it they count as the
app, because an error with one there was raised by the reporting. The same error from two places
of the app is then two issues, each named after the place that has to change.

A trace is left as it is when it already starts in the app and when it has no frame of the app at
all (a timer inside a package).

Traces that need more than that:

- **A chained trace.** The database client completes a failed request with the trace of its
  isolate chained to the trace of the request, a `package:stack_trace` object that prints in a
  format of its own. The Crashlytics plugin reads no frame from that format, and an event with
  no frames is grouped by its text - the SQL statement and its values included. Such a trace is
  put into the VM's format first, and then treated like any other: the request's own frame in
  the app names the issue.
- **An uncaught error, or one the framework reports, with no trace at all** - one a socket library
  raises from a callback, for one. The plugin then takes the current trace inside itself, so every
  such error shares one issue. It is filed under its type instead: `Uncaught.<Type>`.
- **A caught error recorded with no trace, or an empty one.** For the same reason it is given the
  trace of the place that recorded it. Every `recordError` without a `stack` is filed under its
  caller.
- **An error line of the call plugin's native log.** It has no Dart trace either, and every native
  error shared one issue, each with a text its timestamp made unique. It is filed under the native
  class that logged it, `Callkeep.<Tag>`, without the timestamp.

All of this reads the trace as text, so it works in a build with symbols. The builds of the
brands are such builds. In an obfuscated build (`--obfuscate --split-debug-info`) a trace holds
addresses, which say nothing about packages on the device: it is handed over as it is, Crashlytics
groups it as before, and the type in `Uncaught.<Type>` is an obfuscated name that changes with
every build.

To get the issues you want:

- **One library error raised from several places of the app** - nothing to do: each place is the
  first frame of its own trace, and so an issue of its own.
- **One place of the app that reports several kinds of event** - record each kind from a function
  of its own, with `StackTrace.current` taken inside it, so that the function is the first
  frame.
- **An event with no place in the code that means anything** - give it a synthetic trace of one
  frame, as `CrashlyticsUtils.reportServiceError` does.
- **Events that belong in one issue** - record them from one function.

When a trace has frames, the text of the error and the `reason` do not decide the issue; the
first frame does. A trace with no frames at all leaves only the text to group by. A custom key
only filters inside an issue.

## The diagnostic report

When the platform refuses to start a call, `CallBloc` asks `DiagnosticService` for a report: the
state of the phone account, the permissions, the power mode, the calls that failed last. It is not
an error of the code and has no trace; it is filed under a name made of who sent it, what it is
about and the error the platform answered with.

| The platform's answer | What the person sees | Sent | Recorded as | Filed under |
| --- | --- | --- | --- | --- |
| `timeout`: no answer in time | "restart the phone" | without asking | non-fatal | `AutoReport.AndroidCallKeep.timeout` |
| Any other error | a dialog offering to send a report | if they agree | fatal | `UserReport.AndroidCallKeep.<error>` |

The text of the event is `Call start failed: <error>`.

The report the app sends on its own counts how often calls fail to start. It is not a crash, and
recorded as one it lowered the crash-free figures of a brand by every such failure. The report a
person chose to send stays fatal for a different reason: a fatal event is sent at once, and a
non-fatal one waits for the next start in a queue of eight that newer events push it out of.

## Repeats are held back

One defect can raise the same error many times a minute: a database connection that stays closed
fails every write, a timer retries a request that keeps failing. Crashlytics keeps only the
latest eight non-fatal events that are not sent yet, so a burst of one error pushes out the rare
events a report is needed for.

So an error from one place is recorded once an hour (`CrashlyticsRepeatGuard`,
`lib/utils/crashlytics_repeat_guard.dart`). "The same error from the same place" is the type of
the error and the frame the event is filed under; the text does not count, since it differs
from one occurrence of a defect to the next. The report that goes through after the hour says
how many were held back before it:

```
held back since the last report of this error from this place: 12
```

This holds for `recordError`, `recordUncaughtError`, `recordFlutterError` and
`recordNativeLogError`, fatal or not, and for each isolate on its own. The diagnostic report is
not held back.

It follows that an event in Crashlytics is not a count of how often something happens. What has
to be counted is counted as an analytics event, see below.

## What goes into the log

A report carries the last 64 kB of the log the app hands to Crashlytics. Only records of the
level `INFO` and above go there (`CrashlyticsUtils.logsToCrashlytics`). With every record in it,
the fine ones of a call filled those 64 kB in a second or two and the report showed nothing of
what led to the event. The app's own log file keeps every level.

So what a report has to show of the minutes before the event is logged at `INFO` or above.

## What is taken out of the text

Crashlytics records the text of an error as it is, so `recordError`, `recordUncaughtError` and
`recordFlutterError` hand it over cleaned by `AnonymizingFormatter.sanitize`, as the lines of the
log are: without credentials, personal data and the values of an SQL statement.

A database error prints the statement that failed together with the values bound to it, and
those are a row of the user's data: a contact's name and number, the text of a message
(`withoutSqlValues`):

```
... StatementMethod.insert: INSERT INTO "call_logs" (...) VALUES (?, ?, ?) with [<removed>] ...
SqliteException(1299): ... Causing statement: INSERT INTO ... VALUES (?, ?), parameters: <removed>
```

The statement stays: it says what failed. The text is what is cleaned, not the error, because
the same words arrive as a `SqliteException`, as the error of the database isolate wrapped by the
client, and as a `StateError` of the client itself.

Only these two forms are known. A value written into the statement itself is not found, and
neither is one a feature puts into a message of its own: do not interpolate a row into the text
of an exception, a `reason` or a log line. The custom keys are written as they are.

## When you write code that can fail

- A future you do not await needs its own error handler. Without one its failure is an uncaught
  error; a network failure is then dropped and anything else is recorded as a crash. See the
  `connect()` call in `MessagingBloc` for the shape.
- Do not report what follows every drop of the network. A worker that runs again on the next
  connect has nothing to say about a closed socket or a request nobody answered in time:
  `MessagingSocketException.isConnectionLoss` is how the messaging sync workers tell.
- A count is not a crash, and a crash report is not a count: the same report from one place is
  recorded once an hour, and a non-fatal one can be dropped before it is sent. To see how often
  something happens, count it with `AppAnalyticsRepository.logEvent`, as the ICE failures are
  (`IceFailureFinding.eventName`); record a non-fatal event next to it when the detail of an
  occurrence is worth having, from a function of its own - the console groups events by their
  top frames, so that is what keeps it one issue.
