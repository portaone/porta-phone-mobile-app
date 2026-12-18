# Push delivery check

Whether push notifications can reach this phone on the network it is on, found
out by the app and shown where the person chooses how incoming calls arrive.
Android only. Last reviewed: 2026-12-01.

## Problem

In the push incoming call type a closed app learns of a call only from a push.
A network can block pushes while everything else works: registering for pushes
and receiving them use different Google hosts, and an operator that lets only
some services through (a zero balance, a restricted tariff) may allow the first
and drop the second. The phone then has a valid push token, the app shows
"Connection established", and calls are silently missed. Nothing on the device
reports this.

The app does not switch the incoming call type by itself. It finds the problem,
warns, and leads to the check and to the choice of the type; the person decides.

## Code layout

```
lib/features/push_delivery/
  bloc/      PushDeliveryCubit + PushDeliveryState - the check, its triggers and its verdict
  services/  PushDeliveryChannelProbe (the TCP probe), pushDeliveryNetworkNames (how a network is named)
lib/models/push_delivery.dart                 the steps, the verdict, the per-network record
lib/repositories/push_delivery/               PushDeliveryRecordsRepository - records in the preferences
lib/features/settings/features/diagnostic/    the Diagnostic screen, where the check is shown and run:
                                              DiagnosticPushDeliveryItem (the row), DiagnosticPushDeliveryDetails
                                              (the sheet it opens), PushDeliverySummary (what both read the
                                              check into: level, warning, words, colour)
lib/features/settings/features/network/       the Network settings: the list (IncomingCallTypeItem) and the screen
                                              of a type (IncomingCallTypeScreen), which carry the warning
lib/push_notification/app_remote_push.dart    PushTestPush - the invisible test push
```

The cubit is created with the main shell (`lib/app/router/main_shell_blocs.dart`)
and lives as long as the session.

## Steps

Cheapest first. A failed step 1 or 2 ends the run; a failed step 3 ends an
automatic run only as described below, and never a run by hand, which always
goes on to step 4.

| # | Step | Checks that | Needs |
|---|---|---|---|
| 1 | Google Play services | the push service of the device is usable (asked through `PushTokensService.refreshAvailability`) | nothing |
| 2 | Push registration | a push token is held (`PushTokensState.pushToken`) | nothing |
| 3 | Connection to the push server | a TCP connection to `mtalk.google.com` opens, port 5228, then 443 | nothing |
| 4 | Test push | an invisible push asked from Core arrives within 15 s | Core with the endpoint, see "Test push" |

Step 3 is indirect evidence: the connection can open while the traffic on it is
dropped. Step 4 travels the whole way a call push does, so its result outranks
step 3 in both directions. Where Core cannot send a test push the step reads
"Not available" and the verdict rests on steps 1-3.

### Why step 3 is a raw TCP connection

Google Play services hold one long-lived TCP connection to `mtalk.google.com`,
and every push arrives over it. That connection is what a network blocks when
"pushes do not arrive", and nothing else reaches it:

- no API tells an app whether that connection is up: Firebase hands out the
  token and nothing more;
- the port speaks Google's own protocol over TLS, not HTTP, so an HTTP request
  has nothing to ask there;
- ICMP is not available to an app, and a network that blocks the port often
  lets a ping through;
- a test push answers for real but costs: Firebase lowers the priority of an
  app whose pushes end in no visible notification, so it cannot go out on every
  change of network.

So `PushDeliveryChannelProbe` opens a plain TCP connection to the same host and
port, sends nothing and closes it. It costs nothing, which is why it runs on
every trigger and decides whether a test push is worth spending.

## What it reads from the rest of the app

The check owns only steps 3 and 4, the verdict and the per-network records.
Everything else it is told:

- **The registration** (steps 1 and 2) is `PushTokensService`'s
  ([push_tokens.md](../architecture/push_tokens.md)). Its state says
  whether a token is held and what the push service of the device last
  answered (`PushTokensState.availability`, `isServiceUnavailable`,
  `registrationError`); the Diagnostic screen and the session status read the
  same state. Step 1 asks `PushTokensService` to look again, and a service found usable
  again makes it ask for the token it gave up on at sign-in.
- **The network** is the app's one `ConnectivityService`
  (`currentConnectivityResults`, `connectivityResultsStream`); the check only
  names what it reports.
- **Our server answering** is the signaling status of `CallBloc`.

## Triggers

By itself the check runs steps 1-3 only, when all of these hold: Android, the
push incoming call type, our own server reachable (signaling `ready` - that is
what tells a blocked push channel from a dead network), and the network was not
checked in the last 24 hours. It starts on:

- a change of network;
- our server becoming reachable (after a network change the check waits for it);
- a change of the push token (this one ignores the 24 hours);
- the app coming to the front;
- the person switching back to the push type.

One failed probe of step 3 says nothing and is repeated a minute later. Two in a
row on one network are a suspicion; only then is a test push spent (step 4) to
confirm or refute it. Test pushes are kept rare on purpose: Firebase lowers the
priority of an app whose pushes do not end in a visible notification.

By hand, all four steps run from **Check now** in the sheet of the push row of
the Diagnostic screen - at any time, in any mode.

A network already known not to deliver is the exception to the 24 hours: its
verdict is a warning on screen, so it is checked again after one hour, on the
same triggers, and that run goes through all four steps - when only the test
push failed, the probe passes, and only a test push can take the verdict back.

A check that ends after the phone moved to another network files its answer
under the network it started on, and the automatic check of the new one starts
then.

## Per-network records

A verdict belongs to a network, not to the phone. Per network the preferences
keep the last verdict, the time it was reached, and the time until which the
warning is closed (`PushDeliveryRecord`, at most 16 networks, key
`push-delivery-records`). The records describe networks, so signing out keeps
them.

A network is named by the kinds of connection in use (`wifi`, `mobile`,
`mobile+vpn`). That tells Wi-Fi from mobile data but not one Wi-Fi or one
operator from another: both need identifiers the app has no permission to read.

## Screens

- **Session status.** A negative verdict is a side issue of the session
  (`SessionIssueId.pushDeliveryUnavailable`, severity warning): the badge on the
  avatar and the caption of the connection row, beside "Connection established".
  It is not a broken session.
  A tap on the connection row opens the Diagnostic screen.
- **Settings > Diagnostic.** The first row is push delivery: what the check
  concluded for the current network, and a mark. A tap opens a sheet with the
  verdict, the four steps, **Check now** and - while it warns - **Don't warn on
  this network**. The check lives only here. Where it is not supported (not
  Android) the row is the former one about the push registration.
- **Settings > Network.** A list of the incoming call types under the group
  title. An item shows the name, "In use" for the current type, and a short
  line; a tap opens the screen of that type and switches nothing. While pushes
  are not delivered the push item carries a warning sign after its name and
  keeps its height.
- **The screen of a type.** The full description and the state. A type that is
  off has one button, **Use this method**. The push type, while pushes are not
  delivered, says so and has the link **Open Diagnostic**.

The warning goes after a check passes on that network, after the person switches
to the persistent connection, or after they close it (seven days, that network).

## Semantics identifiers

| Identifier | Element |
|---|---|
| `settingsIncomingCallTypeRow<Type>` | the item of a type in the Network list; a tap opens its screen |
| `settingsIncomingCallTypeWarning<Type>` | around that item while it shows the warning sign |
| `settingsIncomingCallTypeScreen<Type>` | the screen of a type |
| `settingsIncomingCallTypeStatus<State>` | the state on that screen: `Active` or `Inactive` |
| `settingsIncomingCallTypeOption<Type>` | **Use this method** on that screen; absent for the type in use |
| `settingsIncomingCallTypePushWarning` | on the push type's screen, around the warning; absent while nothing warns |
| `pushDeliveryOpenDiagnosticButton` | **Open Diagnostic** inside that warning |
| `pushDeliveryRow<Verdict>` | the push row of the Diagnostic screen: `Unknown`, `Running`, `Delivered`, `NotDelivered`, `Offline` |
| `pushDeliveryVerdict<Verdict>` | the verdict line of the sheet, the same values |
| `pushDeliveryStep<Step><Status>` | a step row of the sheet: `PushService`, `PushToken`, `DeliveryChannel`, `TestPush` with `Pending`, `Running`, `Passed`, `Failed`, `Skipped` |
| `pushDeliveryCheckButton` | **Check now** |
| `pushDeliveryDismissButton` | **Don't warn on this network**, shown while the warning is |
| `sessionStatusIssue<Issue>` | around the connection row of Settings while it shows a side issue, e.g. `sessionStatusIssuePushDeliveryUnavailable` |

The verdict and the steps carry their state in the identifier, so a UI test
reads the outcome without the words on screen.

`<Type>` is `PushNotification` or `Socket`.

## Configuration

`WEBTRIT_APP_PUSH_DELIVERY_PROBE_HOST` (dart-define, default `mtalk.google.com`)
is the host step 3 probes. A deployment changes it only to test the check: an
address nothing answers on makes the probe fail and the app warn.

## Limits

- A test push that arrives while the app is in the background is not counted;
  the check runs with the app in front.
- Delays of delivery in the background (Doze, battery saving) are a different
  problem and are not detected.
- The watch layouts of the Network and Diagnostic screens keep their own
  arrangement and do not show the check.

## Test push

WebTrit Core sends it on `POST /api/v1/app/push-tokens/test` (`createAppPushTest` of the API
client, `PushTokensRepository.requestTestPush`): the body is `{"nonce": ...}`, the push is data only with the
nonce under `push_test_id`, normal priority, a TTL of 60 s, sent whatever the state of the
signaling session. `204` means FCM accepted it, not that it arrived; the app waits for the push.

The endpoint is optional: a Core without it answers 404 or 501, which the repository turns into
`PushTestUnsupported`, and the step reads "Not available" with the verdict resting on steps
1-3 - the same as a cubit given no way to ask.

A request that fails any other way - FCM refused the push (`502`), pushes are not configured,
Core did not answer - sent no push either, so it also reads "Not available" and blames nothing
on the network. One refusal is a failed step: `422 push_token_not_found`
(`PushTestTokenMissing`), since a Core that holds no push token of the app has nowhere to send a
call's push.

The app recognises the push by its key (`PushTestPush`), never shows it, and matches the nonce
against the request it is waiting for. A test push of another request, or one that arrives after
the 15 seconds, is ignored.
