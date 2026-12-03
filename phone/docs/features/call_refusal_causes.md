# Call refusal causes

The reason a person hears in the switch's announcement when an outgoing call is refused - no
funds, a number outside the tariff - shown on the screen too. The server names the cause in the
hangup; the app only has a message for each name.
Last reviewed: 2026-12-01.

## Where it lives

```
packages/signaling/lib/src/events/call/hangup_event.dart
  HangupEvent.cause                   the name as the server sent it, or null
lib/features/call/models/call_refusal_cause.dart
  CallRefusalCause                    the names this build has a message for
lib/features/call/utils/call_error_reporter.dart
  DefaultCallErrorReporter    which message a hangup gets (a CallHangup through handle)
lib/features/call/models/notification.dart
  CallPaymentRequiredNotification     bar id notificationCallPaymentRequired
  CallDestinationNotCoveredNotification  bar id notificationCallDestinationNotCovered
  CallUnableToCompleteNotification    bar id notificationCallUnableToComplete
```

## The contract

The hangup event of the signaling protocol may carry an optional `cause` next to `code` and
`reason`:

```json
{"event": "hangup", "line": 0, "call_id": "...", "code": 402, "reason": "Call Rejected", "cause": "payment_required"}
```

| `cause` | Message |
|---|---|
| `payment_required` | "There are not enough funds on your account to make this call." |
| `destination_not_covered` | "Calls to this number are not covered by your tariff plan." |

- The set is open. A name this build does not know, or no `cause` at all, is "no reason given":
  the hangup is then treated by its code alone. A new cause needs a name on the server and a
  message here; an older build keeps showing the neutral message for it.
- The app knows no operator codes. Which response code stands for which cause is decided on
  the server side, from what the operator configured on the switch, and may differ per account.
- The server names a cause without looking at the call. Whether it is shown is decided here:
  only for an outgoing call ended before it is answered.

## Messages of a hangup

`DefaultCallErrorReporter`, given the hangup as a `CallHangup` through `handle`, decides, in this order:

0. The server marks the hangup `service_unreachable`: Janus's own SIP stack failed the INVITE,
   the SIP proxy gave no response at all (408) or could not be reached (503). The phone service
   never took the call, so "Service temporarily unavailable", whatever the code or the cause;
   nothing if the user had hung up the call already. A 408 or 503 the network sent back is not
   marked and goes on to the steps below.
1. The call is outgoing and not answered, and the hangup names a cause the app knows: that
   cause's message.
2. The code is one the app has its own meaning for (busy, declined, invalid number, the neutral
   403, ...): that message, or nothing for an ordinary end of a call.
3. The call is outgoing and not answered, and the code is 400 or above with no meaning in the
   app: the neutral "Unable to complete the call", so a refused call never ends silently. 408
   is one of them when the server does not mark it (step 0): on PortaSIP it is the timeout of an
   INVITE the switch never answered, while an unanswered call ends with 480 or goes to voicemail.

An incoming call, or a call already answered, ending with a named cause gets no reason message:
it was not refused.

## Where the cause comes from

Nothing here depends on it, but it explains when a cause appears. PortaSIP plays an announcement
for every call billing refuses and then answers `403 Auth Failed` with no Reason header. An
operator can make it answer a code per billing reason: the Voice calls service policy of the
account or its product, tab Response codes, "Custom SIP response code mapping". The server side
reads that mapping for the caller's account and turns the code of a refused call into a cause.
Without such a policy the call ends with 403 and the neutral message.

A code the operator chose may also arrive from elsewhere in the call path - a carrier answering
with its own 402, for one. The server cannot tell the two apart by the code, so operators are
advised to map reasons to codes nothing else sends.
