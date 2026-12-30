# Incoming-call lifecycle: one call id, many reports

An incoming call is known by its call id, and the same id reaches the phone more than once: from
the signaling socket, from a push, from a handshake after a reconnect. This
page follows one id from its first report to its end, and shows how the app tells apart the four
things such a report can be:

- **the call itself**, reported for the first time;
- **the same call again**, from another path - joined to the call already ringing;
- **a ghost** - a late copy of a call that is already over, which must not ring;
- **a new attempt** - the server offering the same id again after the earlier attempt ended (a
  blind transfer repeated to the same person), which must ring.

How a call is delivered per app state and mode (push isolate, persistent socket, foreground) is in
[incoming_call_scenarios.md](incoming_call_scenarios.md). The native side is in the callkeep docs
`webtrit_callkeep_android/docs/incoming-call-handling.md` and `connection-tracker.md`.

## Where a report comes from

Every path ends in the same native call, `CallkeepCore.registerIncomingCall` on Android, and every
path says two things about the offer: when the server offered the call (`offeredAt`, a time) and
which offer it is (`offerId`, the server's identity of the offer):

| Path | Code | Offer time | Offer identity |
| --- | --- | --- | --- |
| Live event on the app's socket | `CallBloc`, via `call_signaling_event_mapping.dart` | the moment the event arrived (`clock.now()`), before the bloc's queues | `offered_at` of the event |
| Live event on the persistent socket (Android 14+, foreground service) | `onSignalingBackgroundCallEvent` | the moment the event is handled, in its call's turn | `offered_at` of the event |
| FCM push | `_handleBackgroundMessage` in `bootstrap.dart` | `RemoteMessage.sentTime` | `offeredAt` of the push data |
| Handshake after a (re)connect | `_handleHandshakeReceived` in `CallBloc`, via `handshake_processor.dart` | the server's time of the newest `incoming_call` in the line's call log | `offered_at` of that logged event |

The identity is one value the server takes once per offer and sends on all of its paths: the same
offer has the same identity in its socket event, its push and the handshake, and a new offer of
the same call id has another one. It is a number of milliseconds, but it is never compared with a
clock, only with another identity for equality. A server that does not send it (Core before 1.5.0)
gives every report a null identity, and nothing below that depends on it applies.

The handshake is how the app learns of a call that started while it had no socket and whose push did
not arrive: the server sends no live event to a connection opened after the offer, only its lines
once the connection is up, each with a log of the call's events and the server's time of each.
In the persistent mode the app gets its handshake from the foreground service, which renders it
from the session it holds (`SessionSnapshot`): an event the service heard live is logged at the
moment it arrived, by the phone's clock - the same time a live socket event is given.

## A direct call

A calls C. The server offers C the call on the paths it has to C: the socket while C's app holds
one, a push to wake the app when it does not, and often both.

1. The first report registers the call: callkeep reserves the id, Telecom creates the connection,
   the phone rings.
2. Any further report of the same id while it rings is **the same call again**: callkeep answers
   `callIdAlreadyExists` (or `callIdAlreadyExistsAndAnswered` once it was answered), and the bloc
   joins the report to the call it holds - for example it stores the SDP offer that only the socket
   carries.
3. The call ends. How it ended decides what callkeep remembers about the id:
   - the app held the call (it was in `CallBloc` state): the id is free again, and a transfer
     back to C reuses such an id and rings normally. No time is kept, but callkeep keeps **the
     identity of the offer that ended**: that one offer cannot ring again
     ([below](#a-push-later-than-the-call)).
   - the app never held it - the caller gave up before the app started, the push isolate rang it
     and C declined from the notification, or C did not answer while the app was in the
     background: the end is reported with `missedWhileConnecting` or `declinedByUser`, and callkeep
     keeps **the time of that end** for the id.

   Either way the end also drops callkeep's reservation of the id, whichever process ended it - the
   push session's release included - so the id is not left looking like a call still being
   registered.

That kept end is what stops ghosts. Copies of the call keep arriving after it is over: a push FCM
delivered late, a handshake that still lists the call, a connection-state replay when the app's
Activity attaches. None of them may ring.

## A push later than the call

The server sends the push of an offer even when the app's socket is up: it cannot know that the
socket is not dead. With the app in the background and its socket still connected, the call can
come and go over the socket before its push arrives - C's other device answered at once, or the
caller gave up.

```mermaid
sequenceDiagram
  participant S as Server
  participant C as C's phone (callkeep)
  S->>C: socket: offer of id X, identity 1001
  Note over C: registered as offer 1001, rings
  S->>C: socket: hangup of X (answered elsewhere)
  Note over C: the app held X: end reported,<br/>offer 1001 kept as ended, id X free
  S-->>C: push of id X, identity 1001, late
  Note over C: 1001 is an offer that ended - ghost, refused
  S->>C: transfer back: offer of id X, identity 2002
  Note over C: another offer - registered, rings
```

The app held this call, so no end time is kept for it, and a time would not help much: the push
and the end are a second or two apart, less than two clocks can differ by. The identity needs no
clock. Without it the late push registered X as a new call, and nothing ended that call - the
socket was already connected, so no handshake came to say the server has no such call - until the
ring timeout, 60 seconds later; and each call that arrived meanwhile waited in callkeep's queue,
left it at its own end and was queued again by its own late push, to ring in turn.

The end of an offer is kept when the app reports it (`reportEndCall`, any reason), not when the
connection merely closes: a push session that lost its socket releases its call without knowing
how it ended, and the server may still be offering it, so the same offer reported again rings.
The persistent socket's callback reports the end too when the server hangs a call up, so the rule
holds while only the foreground service is alive. It handles the events of one call in the order
they came, each report given ten seconds: callkeep serves a registration and an end report on
different threads, and the end of a call must not get there before its offer.

Only a report that does not come through the app's foreground bridge is refused by the identity:
a push, and a report of the persistent socket's callback, which reaches callkeep the same way.
The app's own report through the bridge - a socket event or a line of a handshake - is what the
server says now, and it is never a late copy: the server sends an offer's event once, and a
handshake lists only calls it still has. The
app also reports ends it decided alone (its socket dropped while the answer was on its way, its
registration was lost); when the server still lists such an offer after the reconnect, the call
is alive and rings again, as it did before the identity existed.

An attempt goes by the identity its first report gave it. A later report of a call that is still
live only joins it: it may already be the push of the next offer of the id, and the end the app
reports next still belongs to the offer that rang.

## A blind transfer repeated

A talks to B. B blind-transfers A to C. C declines, or does not answer. B transfers A to C again.
PortaSwitch offers C **the same call id** both times.

```mermaid
sequenceDiagram
  participant S as Server
  participant C as C's phone (callkeep)
  S->>C: offer id X (push, sentTime 10:00:00)
  Note over C: rings
  C->>S: declined (or nobody answers)
  Note over C: end of X kept: 10:00:05
  S-->>C: late copy of the push (sentTime 10:00:00)
  Note over C: 10:00:00 is before 10:00:05 - ghost, refused
  S->>C: B transfers again: offer id X (sentTime 10:00:20)
  Note over C: 10:00:20 is after 10:00:05 - new attempt
  Note over C: end of X forgotten, X registered, rings
```

The kept end cannot tell these two apart by the id: both say X. The offer time can. A copy of the
first attempt was offered before that attempt ended; the second attempt was offered after it.

## The rule in callkeep

`InProcessCallkeepCore.registerIncomingCall`:

```mermaid
flowchart TB
  R["report of id X, offered at T,<br/>identity N"] --> O{"not the app's bridge, N known, and<br/>the offer N of X was reported ended?"}
  O -- "yes" --> G
  O -- "no" --> K{"an end of X kept?"}
  K -- "no" --> D{"X rings or is being registered?"}
  K -- "yes, at E" --> N{"T known and T after E?"}
  N -- "yes" --> F["new attempt:<br/>forget the end, register"] --> D
  N -- "no" --> G["ghost:<br/>callIdAlreadyTerminated"]
  D -- "yes" --> J["same call again:<br/>callIdAlreadyExists*"]
  D -- "no" --> REG["register: Telecom rings"]
```

A refused report never rings. A refused push is dropped and logged by the background handler; a
refused socket or handshake report is ended by the bloc, which declines it on the server (603).

The Dart `Callkeep` keeps the same knowledge for the app's own isolate: the ends it reported for
calls the app never held (`wasEndedBeforePresented`, the last 32). It drops a
`didPresentIncomingCall` for such an id until `reportNewIncomingCall` registers the id anew, so a
new attempt that callkeep accepts reopens it here too.

The kept end lives in the memory of the app's process. A process that dies forgets it, and so does
`tearDown`. A late push that starts a fresh process has no kept end to meet: the push isolate's
handshake finds the call gone from the server and ends it.

## Limits

- **Two clocks.** Every time here is milliseconds since the epoch in UTC, so time zones play no
  part. The offer time of a push or a handshake is the network's, the end is this phone's
  clock: a phone clock set by hand a minute or more off the network's can let a late copy through
  or refuse a new attempt. A phone that takes its time from the network is seconds off at most.
- **One ended offer per id.** callkeep keeps the identity of the last offer of an id that
  ended. A push of an earlier offer of the same id, later than the end of a newer one, is not
  told by it and can ring until the ring timeout.
- **iOS** accepts `offeredAt` and `offerId` and ignores both: CallKit keeps no such end, and a
  VoIP push is reported to CallKit by the native code before Dart sees it. The web
  implementation applies the time rule to the ids it keeps as terminated and has no push.

## Where it is checked

- callkeep Android: `ForegroundServiceIncomingRegistrationTest` and `ReportCallEndedTest` (the rule
  for socket and push reports, the boundary, the release a new attempt drops; the late push of an
  offer the app held, a new offer of the id, a call released without a reported end, the app's
  own report of an ended offer),
  `CallQueueTest` (a waiting call is not queued again by its late push),
  `MainProcessConnectionTrackerTest` (the kept end and its time, the offer that ended),
  `IncomingCallServiceReleaseTest` (the reservation the push session's release drops),
  `ForegroundServiceProxyTest` (the offer time and the offer identity through Pigeon).
- callkeep Dart: `offered_at_forwarding_test.dart` (`webtrit_callkeep`),
  `webtrit_callkeep_android_offered_at_test.dart`, `offered_at_test.dart` (iOS ignores both),
  `webtrit_callkeep_web_new_attempt_test.dart`.
- phone: `incoming_offer_time_test.dart`, `handshake_processor_test.dart` and
  `background_signaling_incoming_test.dart`: the offer time and the offer identity each path
  reports; `pending_call_push_test.dart`: the identity read from the push;
  `incoming_call_event_test.dart` (`packages/signaling`): the identity read from the event.
