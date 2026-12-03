/// The rule for an outbox entry whose send has just failed: send it again on a
/// later pass of the worker, or stop.
///
/// The chat outbox worker applies it to every kind of entry it sends -
/// messages, edits, deletes and read cursors - so the count lives here once
/// instead of in each of them.
class ChatOutboxAttempts {
  const ChatOutboxAttempts({this.limit = 7});

  /// How many sends an entry gets in all.
  final int limit;

  /// Whether the send that has just failed with [error], after [failedBefore]
  /// earlier failures of the same entry, was its last.
  bool isLast(int failedBefore, Object error) => failedBefore + 1 >= limit;
}
