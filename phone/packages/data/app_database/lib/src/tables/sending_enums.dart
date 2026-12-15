/// Where a message the SMS provider carries stands, as the core reports it:
/// waiting for the provider, sent (taken, no receipt), delivered, or failed -
/// not delivered. Of SMS and group messages and of each group recipient.
enum SendingStatusEnum { waiting, sent, failed, delivered }

/// Why the core says a message was not delivered.
enum DeliveryFailureReasonEnum { cannotReceive, optedOut, blocked, senderNotAllowed }
