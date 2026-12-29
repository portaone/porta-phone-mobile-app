# Logging

How to write a log line: the level, the content, what stays out. Remote logging sends these lines
from every device to the operator's collector, often at INFO; a line that says nothing new costs
traffic and hides the line an investigation needs.
Last reviewed: 2026-12-11.

How records reach Core, the level Core asks for and the masking:
[remote_logging.md](../features/remote_logging.md).

## The rule

A line shows one of: what the user did, a change of state, a request to the server, an error.
Nothing changed - no line.

## Levels

| Level | For | Examples |
| --- | --- | --- |
| `SEVERE` | a failure on the server or in the transport | a request that got a 5xx or no answer |
| `WARNING` | a rejection or an event the app does not know | a request that got a 4xx, an unknown signaling event |
| `INFO` | a user action, a state change, the response of a request that changes something or failed | placeCall with its id, a call state change, sign-out, the GMS status when it changed |
| `FINE` | the detail of one action whose outcome is at INFO; routine traffic | request lines, successful GET responses and polls, SDP, presence and dialog updates of other numbers |
| `FINER`, `FINEST` | reads and ticks that repeat with nothing new | reads of the stored system info, polling ticks, socket frames |

- An expected event is not a `WARNING`: an empty handshake result or a known call on every connect
  is `FINE`.
- Background polling, keepalive and reconnect timers are never `INFO`.
- Once-per-start configuration (log paths, assets, native logging set-up) is below `INFO`.

## One event, one line

- Log in the handler of the event only: not also in the mapping before it and the store after it.
- Log a state when it changes, not on every emit or rebuild: compare with the last value first.
- Do not pass on an event equal to the last one; a platform that repeats a state (the Telecom
  audio state) is filtered where it enters.
- A value fixed for the process (a typeface, a style) is logged once.

## Line content

- At `INFO`: what happened and the id that finds it (call id, request path). The whole object -
  extras, call metadata, a response body - goes to `FINE`, in a line of its own.
- Request and response bodies: at most `WebtritApiClient.loggedBodyLimit` (2048 characters) and
  the full length (`packages/api/lib/src/api_client.dart`).
- No static config in a line. A remote record keeps only the labels that find the user's device,
  version and session; every other label goes once per appender in the `App details: ...` record
  (`CoreRemoteLoggingService.detailsLabelKeys`).
- No text of a chat message, an SMS, a push or a voicemail at any level: log the ids. The
  `toString()` of a message leaves the text out for the same reason, and an endpoint that answers
  with such a text sets `ResponseOptions.privateBody`, which keeps its body out of the log.
- The address of a web page goes through `urlForLog`, what a page is handed is logged as field names.
- No tokens, passwords or personal data on purpose. `AnonymizingFormatter` masks what it
  recognises; it is a net, not a filter to rely on.
- English, ASCII, no ticket ids.

## The identity field

Every remote record carries `identity`, read for every record from the session store: `{}` when
nobody is signed in, `userId` and `tenantId` otherwise, never the numbers.
Do not write the user or their numbers into a line to find their logs - search by `identity`.

## Checking a change

- A component that passes on or logs a change has a test that the same state twice gives one
  change.
- Run the scenario on master and on the change, on the same phone, and compare its remote
  records: the count, the `INFO` count, the size.
