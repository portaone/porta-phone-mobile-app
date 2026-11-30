# Call reject codes

The reason a person hears in the switch's announcement when an outgoing call is refused - no
funds, a number outside the tariff - shown on the screen too, from a SIP code the operator agreed
to send for it.
Last reviewed: 2026-11-30.

## Where it lives

```
packages/theme_schema/lib/models/features_config/app_config.dart
  AppConfigCallRejectCodes            callConfig.rejectCodes of the app config document
lib/models/feature_access/call_reject_codes_config.dart
  CallRejectCodesConfig               the same, as the call bloc gets it (CallMapper)
lib/features/call/utils/refused_call_notice.dart
  RefusedCallNotice                   which message a refused outgoing call gets
lib/features/call/models/notification.dart
  CallPaymentRequiredNotification     bar id notificationCallPaymentRequired
  CallDestinationNotCoveredNotification  bar id notificationCallDestinationNotCovered
  CallUnableToCompleteNotification    bar id notificationCallUnableToComplete
```

## The agreement

PortaSIP plays an announcement for every call billing refuses and then answers `403 Auth Failed`,
with no Reason header: the app cannot tell why. The operator can make the switch answer a code
per billing reason instead: the voice service policy of the caller's account (or product) with
the attribute `sip.response_code_overrides`, one rule per reason,
`{"id": "<billing reason>", "sip_response_code": <400-699>}`. In the PortaBilling admin (MR134) it
is the tab Response codes of a Voice calls service policy: turn on "Custom SIP response code
mapping" and type the code next to each call rejection reason. The policy is then chosen in the
Service policy field of Voice calls > General, on the product or on one account. The code reaches
the app unchanged through Janus and Core, in the hangup event.

The app reads which code stands for which reason from `callConfig.rejectCodes`:

| Key | Default | Message | Billing reasons the operator maps to it |
|---|---|---|---|
| `paymentRequired` | 402 | "There are not enough funds on your account to make this call." | `zero_balance`, `insufficient_balance`, `credit_limit`, `funds_locked`, `spend_limit_exceeded` |
| `destinationNotCovered` | 499 | "Calls to this number are not covered by your tariff plan." | `cld_blocked` (the tariff has no rate for the number) |

- The defaults are the codes this app and PortaSIP are set up with together; an operator that
  chooses others sets the same codes in both places. `0` turns a reason off; `null` does not (it
  reads as the default, like a missing key).
- Map to `destinationNotCovered` only the reasons its message is true for. A barred or blocked
  destination (`cld_barred`) is not "outside the tariff": leave it at 403, which gets the neutral
  message.
- Choose codes nothing else in the path sends: 499 is no standard SIP code, 402 is unused by SIP
  elements. A code a callee or a carrier sends on its own (404, 486, 603) would make the app say
  the operator's reason for an unrelated refusal.

On the switch the code is chosen in `CallController._processAuthRejectionResponse` and
`Porta/VoiceResponses.py` (`resolveRejectCode`) of the b2bua; the defaults are the
`Voice_Responses` table of PortaBilling, which answers 403 for nearly every reason.

## Messages of a refused call

`RefusedCallNotice` decides for an outgoing call the server ends before it is answered:

1. The code is one of the agreed codes: the reason's message.
2. Otherwise the call bloc's own mapping of the known codes (busy, declined, invalid number, 403
   neutral, ...).
3. A code the app has no meaning for, 400 or above: the neutral "Unable to complete the call",
   so a call never ends silently on an unknown refusal.

An incoming call, or a call already answered, ending with one of these codes gets no reason
message: it was not refused.

## Verified

On a local PortaSIP (MR134) with a voice service policy mapping `cld_blocked` to 499 and the funds
reasons to 402: a call to a number with no rate and a call from an account with no balance each
showed its reason's bar, after the announcement; the build before this change showed no bar for
either. Without the policy both calls end with 403 and the neutral bar.
