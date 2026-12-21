/// Where a message the SMS provider carries stands, as the core reports it:
/// waiting for the provider, sent (taken, no receipt), delivered, or failed -
/// not delivered.
enum SendingStatusEnum { waiting, sent, failed, delivered }
